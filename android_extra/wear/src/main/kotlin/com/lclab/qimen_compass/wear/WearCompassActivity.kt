package com.lclab.qimen_compass.wear

import android.app.Activity
import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.MotionEvent
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.WindowManager
import com.google.android.gms.wearable.DataClient
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.Wearable
import org.json.JSONObject

/**
 * 手錶羅盤（HANDOFF §12 1.3.0）：只有羅盤、沒有地圖。資料由手機 App 經 Data Layer（/qm/slots）送來 36 個時辰，
 * 這裡依時間挑出此刻的八宮門與吉凶，八門盤隨手錶方位旋轉；轉到吉方（開休生等判為吉的方位）震動一下。
 * 出行訣（資料 v2）：點一下切到出行訣頁。上方點一下換事類、中間點一下回羅盤、下方點一下開始／停止 15 分鐘計時
 * （手機送來 timer=true 才能計時）。此刻不是吉時就顯示下一個吉時；轉到吉方震動，計時結束長震。
 * 計時只在 App 開著時進行（螢幕常亮）；離開 App 再回來會依結束時間補算。
 */
class WearCompassActivity : Activity(), SensorEventListener, DataClient.OnDataChangedListener {
    private lateinit var view: CompassView
    private lateinit var sensors: SensorManager
    private var rotation: Sensor? = null
    private var data: WearData? = null
    private var smoothed = Float.NaN
    private var lastBuzzSector = -1
    private val handler = Handler(Looper.getMainLooper())
    private val tick = object : Runnable {
        override fun run() {
            checkTimer()
            view.invalidate()
            if (view.timerEnd > 0) handler.postDelayed(this, 1000)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        view = CompassView(this)
        setContentView(view)
        sensors = getSystemService(Context.SENSOR_SERVICE) as SensorManager
        rotation = sensors.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val prefs = getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        view.event = prefs.getInt("event", 0)
        view.timerEnd = prefs.getLong("timer_end", 0L)
        view.setOnTouchListener { v, e ->
            if (e.action == MotionEvent.ACTION_UP) onTap(e.y / v.height.coerceAtLeast(1))
            true
        }
    }

    override fun onResume() {
        super.onResume()
        rotation?.let { sensors.registerListener(this, it, SensorManager.SENSOR_DELAY_UI) }
        if (view.timerEnd > 0) handler.post(tick)
        try {
            val client = Wearable.getDataClient(this)
            client.addListener(this)
            client.dataItems.addOnSuccessListener { items ->
                for (item in items) if (item.uri.path == PATH) apply(DataMapItem.fromDataItem(item).dataMap.getString("data"))
                items.release()
            }
        } catch (e: Exception) {
            // 沒有 Play 服務：顯示「打開手機同步」
        }
        refresh()
    }

    override fun onPause() {
        super.onPause()
        sensors.unregisterListener(this)
        handler.removeCallbacks(tick)
        try {
            Wearable.getDataClient(this).removeListener(this)
        } catch (e: Exception) {
        }
    }

    override fun onDataChanged(events: DataEventBuffer) {
        for (e in events) if (e.dataItem.uri.path == PATH) apply(DataMapItem.fromDataItem(e.dataItem).dataMap.getString("data"))
    }

    private fun apply(json: String?) {
        if (json.isNullOrEmpty()) return
        data = try {
            WearData(JSONObject(json))
        } catch (e: Exception) {
            null
        }
        refresh()
    }

    private fun refresh() {
        view.data = data
        view.slot = data?.slotAt(System.currentTimeMillis())
        view.invalidate()
    }

    override fun onSensorChanged(event: SensorEvent) {
        val r = FloatArray(9)
        val o = FloatArray(3)
        SensorManager.getRotationMatrixFromVector(r, event.values)
        SensorManager.getOrientation(r, o)
        val deg = ((Math.toDegrees(o[0].toDouble()) + 360) % 360).toFloat()
        smoothed = if (smoothed.isNaN()) deg else {
            var d = deg - smoothed
            if (d > 180) d -= 360
            if (d < -180) d += 360
            (smoothed + d * 0.2f + 360) % 360
        }
        // 每分鐘左右換一次時辰檢查（便宜：只比對時間）
        val slot = data?.slotAt(System.currentTimeMillis())
        if (slot !== view.slot) view.slot = slot
        view.heading = smoothed
        val sector = (((smoothed + 22.5f) % 360) / 45f).toInt()
        val good = if (view.travel) {
            val t = slot?.pick(view.event)
            t != null && t.good && t.dir == sector
        } else slot != null && slot.tones[sector] > 0
        if (good && sector != lastBuzzSector) buzz()
        lastBuzzSector = if (good) sector else -1
        view.invalidate()
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {
        view.lowAccuracy = accuracy == SensorManager.SENSOR_STATUS_UNRELIABLE
    }

    /** 點一下：羅盤頁→出行訣頁；出行訣頁上方換事類、下方計時、中間回羅盤。 */
    private fun onTap(y: Float) {
        val d = data ?: return
        if (d.locked || view.slot == null) return
        if (view.timerDone) {
            view.timerDone = false
        } else if (!view.travel) {
            view.travel = d.hasTravel
        } else if (y < 0.33f) {
            view.event = (view.event + 1) % d.events.size.coerceAtLeast(1)
            getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putInt("event", view.event).apply()
        } else if (y > 0.67f) {
            if (d.timer) setTimer(if (view.timerEnd > 0) 0L else System.currentTimeMillis() + TIMER_MS)
        } else {
            view.travel = false
        }
        lastBuzzSector = -1
        view.invalidate()
    }

    private fun setTimer(end: Long) {
        view.timerEnd = end
        getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putLong("timer_end", end).apply()
        handler.removeCallbacks(tick)
        if (end > 0) handler.post(tick)
    }

    private fun checkTimer() {
        if (view.timerEnd > 0 && System.currentTimeMillis() >= view.timerEnd) {
            setTimer(0L)
            view.timerDone = true
            view.travel = true
            buzz(longArrayOf(0, 400, 200, 400, 200, 400))
        }
    }

    @Suppress("DEPRECATION")
    private fun buzz(pattern: LongArray? = null) {
        try {
            val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            v.vibrate(if (pattern != null) VibrationEffect.createWaveform(pattern, -1) else VibrationEffect.createOneShot(70, VibrationEffect.DEFAULT_AMPLITUDE))
        } catch (e: Exception) {
        }
    }

    companion object {
        const val PATH = "/qm/slots"
        const val PREFS = "qm_wear"
        const val TIMER_MS = 15 * 60 * 1000L
    }
}

/** 手機送來的資料（格式見 lib/features/wear/wear_sync.dart）。八宮順序：北、東北、東、東南、南、西南、西、西北。 */
class WearData(json: JSONObject) {
    val locked = json.optBoolean("locked", false)
    private val str = json.optJSONObject("str") ?: JSONObject()
    fun s(key: String) = str.optString(key, "")
    val doors: List<String> = json.optJSONArray("doors")?.let { a -> List(a.length()) { a.getString(it) } } ?: emptyList()
    val dirs: List<String> = json.optJSONArray("dirs")?.let { a -> List(a.length()) { a.getString(it) } } ?: emptyList()
    val events: List<String> = json.optJSONArray("events")?.let { a -> List(a.length()) { a.getString(it) } } ?: emptyList()
    val levels: List<String> = json.optJSONArray("levels")?.let { a -> List(a.length()) { a.getString(it) } } ?: emptyList()
    val timer = json.optBoolean("timer", false)
    val slots: List<Slot> = json.optJSONArray("slots")?.let { a ->
        List(a.length()) { i ->
            val o = a.getJSONObject(i)
            val p = o.getJSONArray("p")
            Slot(
                start = o.getLong("s"),
                end = o.getLong("e"),
                doorIdx = IntArray(8) { p.getJSONArray(it).getInt(0) },
                tones = IntArray(8) { p.getJSONArray(it).getInt(1) },
                best = o.optInt("b", -1),
                range = o.optString("r", ""),
                travel = o.optJSONArray("x")?.let { x ->
                    List(x.length()) { k -> x.getJSONArray(k).let { t -> Travel(t.getInt(0), t.getInt(1), t.getInt(2)) } }
                } ?: emptyList(),
            )
        }
    } ?: emptyList()

    fun slotAt(now: Long): Slot? = slots.firstOrNull { now >= it.start && now < it.end }

    /** 舊版手機 App（v1）沒有出行訣資料。 */
    val hasTravel get() = events.isNotEmpty() && slots.any { it.travel.isNotEmpty() }

    /** 事類 [event] 從 [from] 起的第一個吉時（含此刻）。 */
    fun nextGood(from: Slot, event: Int): Slot? = slots.firstOrNull { it.start >= from.start && it.pick(event)?.good == true }

    class Slot(val start: Long, val end: Long, val doorIdx: IntArray, val tones: IntArray, val best: Int, val range: String, val travel: List<Travel>) {
        fun pick(event: Int): Travel? = travel.getOrNull(event)?.takeIf { it.dir in 0..7 }
    }

    /** 出行訣某事類在某時辰：吉方（八宮順序索引）、等級（0 大吉…4，0–1 為吉以上）、門。 */
    class Travel(val dir: Int, val level: Int, val door: Int) {
        val good get() = level <= 1
    }
}
