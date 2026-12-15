package pk.zahi.zahi_life

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Home screen widget: today's spending, open tasks, next prayer and a mic
 * button. The app writes the (already translated) lines; this only draws
 * them. It holds no amounts history and no private notes.
 */
class ZahiWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.zahi_widget).apply {
                setTextViewText(R.id.widget_title, widgetData.getString("w_title", null) ?: "Zahi Life")
                setTextViewText(R.id.widget_spent, widgetData.getString("w_spent", null) ?: "Open Zahi Life once")
                setTextViewText(R.id.widget_tasks, widgetData.getString("w_tasks", null) ?: "")
                setTextViewText(R.id.widget_prayer, widgetData.getString("w_prayer", null) ?: "")
                setTextViewText(R.id.widget_add, widgetData.getString("w_add", null) ?: "+ Expense")

                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("zahilife://home")),
                )
                setOnClickPendingIntent(
                    R.id.widget_mic,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("zahilife://assistant?listen=1")),
                )
                setOnClickPendingIntent(
                    R.id.widget_add,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("zahilife://expense")),
                )
                setOnClickPendingIntent(
                    R.id.widget_prayer,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("zahilife://islam")),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
