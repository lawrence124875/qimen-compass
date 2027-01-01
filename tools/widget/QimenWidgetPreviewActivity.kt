package com.lclab.qimen_compass

import android.app.Activity
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.FrameLayout
import org.json.JSONObject

/** 只在 widget_preview.yml 的建置加入：用指定大小畫出大尺寸小工具，供截圖檢查版面，不進正式版。 */
class QimenWidgetPreviewActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val d = resources.displayMetrics.density
        val w = (intent.getIntExtra("w", 330) * d).toInt()
        val h = (intent.getIntExtra("h", 380) * d).toInt()
        val demo = JSONObject(assets.open("demo/${intent.getStringExtra("lang") ?: "zh"}.json").bufferedReader().readText())
        val p = QimenWidgetRender.prefs(this)
        p.edit().apply {
            for (k in demo.keys()) putString(k, demo.getString(k))
            putBoolean("qm_w_premium", true)
        }.commit()
        QimenWidgetRender.saveConfig(
            this, 1, (intent.getStringExtra("items") ?: "").split(','), false, intent.getBooleanExtra("board", false),
        )
        val root = FrameLayout(this).apply { setBackgroundColor(Color.GRAY) }
        val box = FrameLayout(this)
        box.addView(QimenWidgetRender.build(this, 1, QimenWidgetRender.LARGE, p, intent.getIntExtra("h", 380)).apply(this, box))
        root.addView(box, FrameLayout.LayoutParams(w, h, Gravity.CENTER))
        setContentView(root)
    }
}
