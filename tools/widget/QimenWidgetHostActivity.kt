package com.lclab.qimen_compass

import android.app.Activity
import android.appwidget.AppWidgetHost
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.graphics.Color
import android.os.Bundle
import android.view.Gravity
import android.widget.FrameLayout

/** 只在 widget_preview.yml 的建置加入：像桌面一樣放一個真的大尺寸小工具，檢查改設定後有沒有更新。 */
class QimenWidgetHostActivity : Activity() {
    private lateinit var host: AppWidgetHost

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val d = resources.displayMetrics.density
        val mgr = AppWidgetManager.getInstance(this)
        host = AppWidgetHost(applicationContext, 7)
        val cn = ComponentName(this, QimenWidgetLargeProvider::class.java)
        val own = getSharedPreferences("probe_host", MODE_PRIVATE)
        var id = own.getInt("id", -1)
        if (id < 0) {
            id = host.allocateAppWidgetId()
            check(mgr.bindAppWidgetIdIfAllowed(id, cn)) { "bind refused" }
            own.edit().putInt("id", id).commit()
            QimenWidgetRender.saveConfig(this, id, listOf("door", "next"), false, true)
            QimenWidgetRender.updateOne(this, id)
        }
        val view = host.createView(applicationContext, id, mgr.getAppWidgetInfo(id))
        view.updateAppWidgetSize(null, 330, 380, 330, 380)
        setContentView(FrameLayout(this).apply {
            setBackgroundColor(Color.GRAY)
            addView(view, FrameLayout.LayoutParams((330 * d).toInt(), (380 * d).toInt(), Gravity.CENTER))
        })
    }

    override fun onStart() {
        super.onStart()
        host.startListening()
    }

    override fun onStop() {
        super.onStop()
        host.stopListening()
    }
}
