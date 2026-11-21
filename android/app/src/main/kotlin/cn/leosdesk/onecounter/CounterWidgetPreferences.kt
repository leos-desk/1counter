package cn.leosdesk.onecounter

import android.content.Context
import org.json.JSONArray

internal const val UNCATEGORIZED = ""

internal data class CounterWidgetOptions(
    val selected: List<String>? = null,
    val theme: String = "system",
    val opaque: Boolean = false,
    val categoryId: String? = null,
    val categoryStart: String? = null,
) {
    fun select(snapshot: WidgetSnapshot): List<WidgetCounter> {
        val ids = selected ?: return snapshot.counters.filter { it.onHome }
        val available = snapshot.counters.associateBy { it.id }
        return ids.mapNotNull(available::get)
    }

    fun activeCategory(snapshot: WidgetSnapshot, counters: List<WidgetCounter>): String? = when {
        categoryId == UNCATEGORIZED -> categoryId.takeIf { counters.any { it.categoryId == null } }
        else -> categoryId?.takeIf { id -> snapshot.categories.any { it.id == id } }
    }

    fun filter(counters: List<WidgetCounter>, activeCategory: String?): List<WidgetCounter> = when (activeCategory) {
        null -> counters
        UNCATEGORIZED -> counters.filter { it.categoryId == null }
        else -> counters.filter { it.categoryId == activeCategory }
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
            categoryId = prefs.getString("$widgetId.category", null),
            categoryStart = prefs.getString("$widgetId.category_start", null),
        )
    }

    fun restore(context: Context, widgetId: Int, options: CounterWidgetOptions) {
        set(context, widgetId, options)
        setCategory(context, widgetId, options.categoryId)
        scrollCategories(context, widgetId, options.categoryStart)
    }

    fun setCategory(context: Context, widgetId: Int, categoryId: String?) {
        prefs(context).edit().putString("$widgetId.category", categoryId).apply()
    }

    fun scrollCategories(context: Context, widgetId: Int, first: String?) {
        prefs(context).edit().putString("$widgetId.category_start", first).apply()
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
            .remove("$widgetId.opaque").remove("$widgetId.category").remove("$widgetId.category_start").apply()
    }
}
