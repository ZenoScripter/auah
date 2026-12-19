package com.gokadzev.musify

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.widget.RemoteViews

/// Home screen widget: shows the song that is playing. Tapping opens Skyfy.
class SkyfyWidgetProvider : AppWidgetProvider() {
  override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
    for (id in ids) render(context, manager, id)
  }

  companion object {
    const val PREFS = "skyfy_widget"

    fun updateAll(context: Context) {
      val manager = AppWidgetManager.getInstance(context)
      val ids = manager.getAppWidgetIds(ComponentName(context, SkyfyWidgetProvider::class.java))
      for (id in ids) render(context, manager, id)
    }

    fun render(context: Context, manager: AppWidgetManager, id: Int) {
      val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
      val views = RemoteViews(context.packageName, R.layout.skyfy_widget)
      views.setTextViewText(R.id.widget_title, prefs.getString("title", "Skyfy") ?: "Skyfy")
      views.setTextViewText(
        R.id.widget_artist,
        prefs.getString("artist", "") ?: ""
      )
      val playing = prefs.getBoolean("playing", false)
      views.setImageViewResource(
        R.id.widget_play,
        if (playing) R.drawable.ic_widget_pause else R.drawable.ic_widget_play
      )
      val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
      if (launch != null) {
        val pending = PendingIntent.getActivity(
          context,
          0,
          launch,
          PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        views.setOnClickPendingIntent(R.id.widget_root, pending)
      }
      manager.updateAppWidget(id, views)
    }
  }
}
