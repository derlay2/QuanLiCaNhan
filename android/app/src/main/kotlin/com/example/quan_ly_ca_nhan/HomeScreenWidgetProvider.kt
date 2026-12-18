package com.example.quan_ly_ca_nhan

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

/// Widget màn hình chính: hiện số việc đang chờ, tối đa 3 việc ưu tiên, và nút
/// thêm việc nhanh. Dữ liệu do Flutter ghi vào SharedPreferences qua
/// [saveSnapshot], nên widget vẫn hiển thị khi app đã đóng.
class HomeScreenWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, appWidgetIds: IntArray) {
        for (widgetId in appWidgetIds) {
            manager.updateAppWidget(widgetId, buildViews(context, widgetId))
        }
    }

    companion object {
        const val ROUTE_SCHEME = "quanlicanhan"
        private const val PREFERENCES = "home_widget_snapshot"
        private const val SNAPSHOT_KEY = "snapshot"

        fun saveSnapshot(context: Context, json: String) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .edit()
                .putString(SNAPSHOT_KEY, json)
                .apply()
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, HomeScreenWidgetProvider::class.java),
            )
            for (widgetId in ids) {
                manager.updateAppWidget(widgetId, buildViews(context, widgetId))
            }
        }

        private fun readSnapshot(context: Context): JSONObject {
            val raw = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
                .getString(SNAPSHOT_KEY, null) ?: return JSONObject()
            return try {
                JSONObject(raw)
            } catch (_: Exception) {
                JSONObject()
            }
        }

        private fun buildViews(context: Context, widgetId: Int): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_home)
            val snapshot = readSnapshot(context)
            val count = snapshot.optInt("count", 0)
            val overdue = snapshot.optInt("overdue", 0)

            views.setTextViewText(
                R.id.widget_header,
                when {
                    count == 0 -> "Không có việc đang chờ"
                    overdue > 0 -> "$count việc · $overdue quá hạn"
                    else -> "$count việc đang chờ"
                },
            )

            setOptionalLine(views, R.id.widget_finance, snapshot.optString("finance", ""))
            setOptionalLine(views, R.id.widget_health, snapshot.optString("health", ""))

            val items = snapshot.optJSONArray("items")
            val itemViews = intArrayOf(R.id.widget_item_1, R.id.widget_item_2, R.id.widget_item_3)
            for ((index, viewId) in itemViews.withIndex()) {
                val text = items?.optString(index, "").orEmpty()
                if (text.isEmpty()) {
                    views.setViewVisibility(viewId, View.GONE)
                } else {
                    views.setViewVisibility(viewId, View.VISIBLE)
                    views.setTextViewText(viewId, "• $text")
                }
            }

            views.setOnClickPendingIntent(R.id.widget_root, launchIntent(context, widgetId * 2, "home"))
            views.setOnClickPendingIntent(R.id.widget_add, launchIntent(context, widgetId * 2 + 1, "add"))
            return views
        }

        /// Ẩn dòng khi không có nội dung (chưa có chi tiêu hoặc hồ sơ sức khỏe).
        private fun setOptionalLine(views: RemoteViews, viewId: Int, text: String) {
            if (text.isEmpty()) {
                views.setViewVisibility(viewId, View.GONE)
            } else {
                views.setViewVisibility(viewId, View.VISIBLE)
                views.setTextViewText(viewId, text)
            }
        }

        /// Mở MainActivity với đường dẫn `quanlicanhan://<route>`.
        private fun launchIntent(context: Context, requestCode: Int, route: String): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse("$ROUTE_SCHEME://$route")
            }
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}
