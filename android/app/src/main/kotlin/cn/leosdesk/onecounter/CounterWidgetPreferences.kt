package cn.leosdesk.onecounter

import android.content.Context
import org.json.JSONArray

internal data class CounterWidgetOptions(
    val selected: List<String>? = null,
    val theme: String = "system",
    val opaque: Boolean = false,
) {
    fun select(snapshot: WidgetSnapshot): List<WidgetCounter> {
        val ids = selected ?: return snapshot.counters.filter { it.onHome }
        val available = snapshot.counters.associateBy { it.id }
        return ids.mapNotNull(available::get)
    }
}

internal object CounterWidgetPreferences {
    private fun prefs(context: Context) = context.getSharedPreferences("counter_widgets", Context.MODE_PRIVATE)

    fun get(context: Context, widgetId: Int): CounterWidgetOptions {
        val prefs = prefs(context)
        val ids = prefs.getString("$widgetId.ids", null)?.let { json ->
            val values = JSONArray(json)
            (0 until values.length()).map(values::getString)
        }
        return CounterWidgetOptions(
            selected = ids,
            theme = prefs.getString("$widgetId.theme", "system") ?: "system",
            opaque = prefs.getBoolean("$widgetId.opaque", false),
        )
    }

    fun set(context: Context, widgetId: Int, options: CounterWidgetOptions) {
        prefs(context).edit()
            .putString("$widgetId.ids", options.selected?.let { JSONArray(it).toString() })
            .putString("$widgetId.theme", options.theme)
            .putBoolean("$widgetId.opaque", options.opaque)
            .apply()
    }

    fun remove(context: Context, widgetId: Int) {
        prefs(context).edit().remove("$widgetId.ids").remove("$widgetId.theme")
            .remove("$widgetId.opaque").apply()
    }
}
