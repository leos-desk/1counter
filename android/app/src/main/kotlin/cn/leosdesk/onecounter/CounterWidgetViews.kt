package cn.leosdesk.onecounter

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import java.nio.ByteBuffer
import java.security.MessageDigest
import java.text.NumberFormat
import java.util.Locale
import kotlin.math.abs

private const val INLINE_ROWS = 64
private const val ROW_SIZE = "rowSize"

private data class CategoryTabs(val options: List<Pair<String?, String>>, val selected: String?, val start: String?) {
    val visible get() = options.size > 1
}

private data class Size(val width: Float, val height: Float) {
    val tiny get() = width < 144 || height < 132
    val narrow get() = width < 264
    val tall get() = !narrow && height >= 276
    val compactNumber get() = narrow && height < 148

    companion object {
        fun fromOptions(context: Context, options: Bundle, widgetSize: CounterWidgetSize): Size {
            val landscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
            val width = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val height = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            return Size(if (width > 0) width.toFloat() else widgetSize.nominalWidth,
                if (height > 0) height.toFloat() else widgetSize.nominalHeight)
        }
    }
}

internal enum class WidgetRowSize { NARROW, SHORT, TALL }

internal data class WidgetColors(val theme: String, val opaque: Boolean) {
    private val dark = theme == "dark"

    fun panel(views: RemoteViews) {
        val background = when (theme) {
            "light" -> if (opaque) R.drawable.widget_panel_solid_light else R.drawable.widget_panel_light
            "dark" -> if (opaque) R.drawable.widget_panel_solid_dark else R.drawable.widget_panel_dark
            else -> if (opaque) R.drawable.widget_panel_solid else R.drawable.widget_panel
        }
        views.setInt(android.R.id.background, "setBackgroundResource", background)
    }

    fun text(views: RemoteViews, id: Int, secondary: Boolean = false) {
        if (theme == "system") return
        val color = when {
            dark && secondary -> "#B3C8E0"
            dark -> "#F1F7FF"
            secondary -> "#344C67"
            else -> "#10233C"
        }
        views.setTextColor(id, Color.parseColor(color))
    }

    fun primary(views: RemoteViews, id: Int) {
        if (theme != "system") {
            views.setTextColor(id, Color.parseColor(if (dark) "#102942" else "#FFFFFF"))
            views.setInt(id, "setBackgroundResource", if (dark) R.drawable.widget_cta_dark else R.drawable.widget_cta_light)
        }
    }

    fun header(views: RemoteViews, id: Int) {
        if (theme != "system") views.setTextColor(id, Color.parseColor(if (dark) "#9AC7FF" else "#174FAD"))
    }

    fun row(views: RemoteViews) {
        if (theme != "system") {
            views.setInt(R.id.widget_row, "setBackgroundResource", if (dark) R.drawable.widget_row_dark else R.drawable.widget_row_light)
        }
    }

    companion object {
        fun from(options: CounterWidgetOptions, snapshot: WidgetSnapshot?): WidgetColors {
            val theme = if (options.theme == "app") snapshot?.theme ?: "system" else options.theme
            return WidgetColors(theme, options.opaque)
        }
    }
}

internal object CounterWidgetViews {
    fun update(context: Context, affected: Set<String>?, widgets: Set<Int>, errors: Set<Int>) {
        val manager = AppWidgetManager.getInstance(context)
        val boundWidgets = CounterWidgetProvider.boundWidgets(context, manager)
        if (boundWidgets.isEmpty()) return
        val snapshot = try {
            WidgetSnapshot(CounterWidgetStore.read(context))
        } catch (error: Exception) {
            Log.e("CounterWidget", "Unable to read counters", error)
            null
        }
        for ((id, widgetSize) in boundWidgets) {
            try {
                val options = CounterWidgetPreferences.get(context, id)
                val configured = snapshot?.let(options::select).orEmpty()
                val active = snapshot?.let { options.activeCategory(it, configured) }
                val counters = options.filter(configured, active)
                if (snapshot != null && affected != null && id !in widgets && counters.none { it.id in affected }) continue
                val tabs = CategoryTabs(buildList {
                    if (snapshot != null && snapshot.categories.isNotEmpty() && configured.isNotEmpty()) {
                        add(null to context.getString(R.string.widget_category_all))
                        if (configured.any { it.categoryId == null }) {
                            add(UNCATEGORIZED to context.getString(R.string.widget_category_unassigned))
                        }
                        snapshot.categories.forEach { add(it.id to it.name) }
                    }
                }, active, options.categoryStart)
                val colors = WidgetColors.from(options, snapshot)
                val dimensions = manager.getAppWidgetOptions(id)
                val sizes = availableSizes(context, dimensions, widgetSize)
                val useCollectionItems = Build.VERSION.SDK_INT >= 31 && counters.size * sizes.size <= INLINE_ROWS
                val results = sizes.associate { (key, size) ->
                    key to render(context, id, size, snapshot, configured, counters, tabs, colors, id in errors, useCollectionItems)
                }
                val views = if (Build.VERSION.SDK_INT >= 31 && results.size > 1) RemoteViews(results) else results.values.first()
                manager.updateAppWidget(id, views)
                if (!useCollectionItems && counters.isNotEmpty()) refreshLegacyRows(manager, id)
            } catch (error: Exception) {
                Log.e("CounterWidget", "Unable to update widget $id", error)
            }
        }
    }

    private fun availableSizes(context: Context, options: Bundle, widgetSize: CounterWidgetSize): List<Pair<SizeF, Size>> {
        if (Build.VERSION.SDK_INT >= 31) {
            @Suppress("DEPRECATION")
            val sizes = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
            if (!sizes.isNullOrEmpty()) {
                return sizes.distinct().filter { it.width > 0 && it.height > 0 }
                    .take(8).map { it to Size(it.width, it.height) }.ifEmpty { fallbackSize(context, options, widgetSize) }
            }
        }
        return fallbackSize(context, options, widgetSize)
    }

    private fun fallbackSize(context: Context, options: Bundle, widgetSize: CounterWidgetSize): List<Pair<SizeF, Size>> {
        val size = Size.fromOptions(context, options, widgetSize)
        return listOf(SizeF(size.width, size.height) to size)
    }

    private fun render(
        context: Context, id: Int, size: Size, snapshot: WidgetSnapshot?, configured: List<WidgetCounter>,
        counters: List<WidgetCounter>, tabs: CategoryTabs, colors: WidgetColors, failedWrite: Boolean, inline: Boolean,
    ): RemoteViews {
        val availableHeight = if (size.narrow) 156f else 143f
        val fontScale = context.resources.configuration.fontScale
        val largeText = fontScale >= 1.7f && size.height < availableHeight
        val resources = context.resources
        val barHeight = resources.getDimension(R.dimen.widget_category_bar_height) / resources.displayMetrics.density
        val body = if (tabs.visible) size.copy(height = size.height - barHeight) else size
        val focusFits = !body.narrow || body.height >= 44 + 46 * fontScale
        return when {
            size.tiny || largeText -> shortcut(context, id, colors, configured.singleOrNull())
            snapshot == null || failedWrite -> status(context, id, colors, if (failedWrite) "write" else "error", configured.singleOrNull())
            configured.isEmpty() -> status(context, id, colors, if (snapshot.counters.isEmpty()) "empty" else "select")
            configured.size == 1 && counters.size == 1 && (!tabs.visible || focusFits) ->
                focus(context, id, body, counters.single(), colors, tabs)
            else -> collection(context, id, body, counters, colors, inline, tabs, configured.size > 1)
        }
    }

    private fun shortcut(context: Context, id: Int, colors: WidgetColors, counter: WidgetCounter?) =
        RemoteViews(context.packageName, R.layout.widget_shortcut).apply {
            colors.panel(this)
            colors.text(this, R.id.widget_title)
            setOnClickPendingIntent(android.R.id.background, launch(context, id, if (counter == null) "home" else "detail", counter?.id))
        }

    private fun focus(context: Context, id: Int, size: Size, counter: WidgetCounter, colors: WidgetColors, tabs: CategoryTabs): RemoteViews {
        val content = RemoteViews(context.packageName, if (size.narrow) R.layout.widget_focus else R.layout.widget_focus_wide).apply {
            if (tabs.visible) setInt(android.R.id.background, "setBackgroundResource", 0) else colors.panel(this)
            colors.text(this, R.id.widget_title)
            setTextColor(R.id.widget_count, counter.color)
            colors.text(this, R.id.widget_today, secondary = true)
            setTextViewText(R.id.widget_title, counter.displayName)
            val shortCount = readableCount(counter.today, if (size.narrow) 6 else 8)
            setTextViewText(R.id.widget_count, shortCount)
            if (size.narrow) {
                val showLabel = shortCount.length <= 2 && context.resources.configuration.fontScale < 1.5f
                val visibility = if (showLabel) View.VISIBLE else View.GONE
                setViewVisibility(R.id.widget_today, visibility)
                setViewVisibility(R.id.widget_number_spacer, visibility)
            }
            val font = when {
                size.narrow && size.height < 108f -> 22f
                size.height < 112f -> 30f
                shortCount.length > 7 -> 27f
                shortCount.length > 5 -> 35f
                shortCount.length > 3 || size.compactNumber -> 39f
                else -> if (size.narrow) 48f else 53f
            }
            val scale = context.resources.configuration.fontScale
            val safeSize = if (scale >= 1.3f) minOf(font, 48f / scale) else font
            setTextViewTextSize(R.id.widget_count, TypedValue.COMPLEX_UNIT_SP, safeSize)
            setContentDescription(R.id.widget_details, detailsDescription(context, counter))
            setOnClickPendingIntent(R.id.widget_details, launch(context, id, "detail", counter.id))
            actions(context, this, counter) { view, delta ->
                val intent = Intent(context, CounterWidgetProvider::class.java).apply {
                    action = CounterWidgetProvider.ADJUST
                    data = CounterWidgetProvider.identity(context, id, "count/$delta", counter.id)
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                    putExtra(CounterWidgetProvider.COUNTER_ID, counter.id)
                    putExtra(CounterWidgetProvider.DELTA, delta)
                }
                setOnClickPendingIntent(view, PendingIntent.getBroadcast(context, 0, intent, immutableFlags))
            }
        }
        if (!tabs.visible) return content
        return RemoteViews(context.packageName, R.layout.widget_focus_categories).apply {
            colors.panel(this)
            categoryBar(context, id, this, size, colors, tabs, showAction = false)
            removeAllViews(R.id.widget_focus_content)
            addView(R.id.widget_focus_content, content)
        }
    }

    private fun status(context: Context, id: Int, colors: WidgetColors, state: String, last: WidgetCounter? = null) =
        RemoteViews(context.packageName, R.layout.widget_status).apply {
            colors.panel(this)
            colors.text(this, R.id.widget_title)
            colors.text(this, R.id.widget_note, secondary = true)
            colors.primary(this, R.id.widget_cta)
            val title: Int
            val note: CharSequence
            val label: Int
            val action: PendingIntent
            when (state) {
                "empty" -> {
                    title = R.string.widget_empty
                    note = context.getText(R.string.widget_empty_note)
                    label = R.string.widget_add
                    action = launch(context, id, "add")
                }
                "select" -> {
                    title = R.string.widget_select_empty
                    note = context.getText(R.string.widget_select_note)
                    label = R.string.widget_select
                    action = configure(context, id)
                }
                else -> {
                    title = R.string.widget_error
                    note = if (last == null) context.getText(R.string.widget_error_note) else detailsDescription(context, last)
                    label = R.string.widget_retry
                    val retry = Intent(context, CounterWidgetProvider::class.java).apply {
                        this.action = CounterWidgetProvider.RETRY
                        data = CounterWidgetProvider.identity(context, id, "retry")
                        putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                    }
                    action = PendingIntent.getBroadcast(context, 0, retry, immutableFlags)
                }
            }
            setTextViewText(R.id.widget_title, context.getText(title))
            setTextViewText(R.id.widget_note, note)
            setTextViewText(R.id.widget_cta, context.getText(label))
            setViewVisibility(R.id.widget_cta, View.VISIBLE)
            setOnClickPendingIntent(R.id.widget_cta, action)
        }

    private fun collection(
        context: Context, id: Int, size: Size, counters: List<WidgetCounter>, colors: WidgetColors, inline: Boolean,
        tabs: CategoryTabs, showAction: Boolean,
    ) = RemoteViews(context.packageName, R.layout.widget_list).apply {
        val rowSize = when {
            size.narrow -> WidgetRowSize.NARROW
            size.tall -> WidgetRowSize.TALL
            else -> WidgetRowSize.SHORT
        }
        colors.panel(this)
        val categoryVisible = tabs.visible
        setViewVisibility(R.id.widget_list_header, if (categoryVisible) View.GONE else View.VISIBLE)
        if (categoryVisible) {
            categoryBar(context, id, this, size, colors, tabs, showAction)
        } else {
            setViewVisibility(R.id.widget_category_bar, View.GONE)
        }
        if (counters.isEmpty()) {
            colors.text(this, R.id.widget_list_empty, secondary = true)
            setViewVisibility(R.id.widget_list_empty, View.VISIBLE)
            setViewVisibility(R.id.widget_list, View.GONE)
            return@apply
        }
        setViewVisibility(R.id.widget_list_empty, View.GONE)
        setViewVisibility(R.id.widget_list, View.VISIBLE)
        colors.text(this, R.id.widget_title)
        colors.text(this, R.id.widget_today, secondary = true)
        setTextViewText(R.id.widget_today, context.getString(R.string.widget_list_count, counters.size))
        setViewVisibility(R.id.widget_today, if (size.narrow) View.GONE else View.VISIBLE)
        headerAction(context, id, this, R.id.widget_header_action, size, colors)
        setOnClickPendingIntent(R.id.widget_title, launch(context, id, "home"))
        val template = Intent(context, CounterWidgetRowActivity::class.java).apply {
            action = CounterWidgetProvider.ROW
            data = CounterWidgetProvider.identity(context, id, "row")
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        }
        val mutableFlags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        setPendingIntentTemplate(R.id.widget_list, PendingIntent.getActivity(context, 0, template, mutableFlags))
        if (Build.VERSION.SDK_INT >= 31 && inline) {
            val items = RemoteViews.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(1)
            counters.forEach { counter -> items.addItem(stableId(counter.id), row(context, counter, rowSize, colors)) }
            setRemoteAdapter(R.id.widget_list, items.build())
        } else {
            attachLegacyRows(context, this, id, rowSize)
        }
    }

    private fun categoryBar(
        context: Context, id: Int, views: RemoteViews, size: Size, colors: WidgetColors,
        tabs: CategoryTabs, showAction: Boolean,
    ) {
        val width = size.width - 8 - if (showAction) 32 else 0
        val tabWidth = 60 * context.resources.configuration.fontScale.coerceAtLeast(1f)
        val overflow = tabs.options.size > (width / tabWidth).toInt()
        val capacity = if (overflow) ((width - 64) / tabWidth).toInt().coerceAtLeast(1) else tabs.options.size
        val savedStart = tabs.options.indexOfFirst { it.first == tabs.start }.coerceAtLeast(0)
        val start = savedStart / capacity * capacity
        val end = (start + capacity).coerceAtMost(tabs.options.size)

        views.setViewVisibility(R.id.widget_category_bar, View.VISIBLE)
        views.removeAllViews(R.id.widget_category_items)
        for ((category, label) in tabs.options.subList(start, end)) {
            val selected = category == tabs.selected
            val chip = RemoteViews(context.packageName, if (selected) R.layout.widget_category_selected else R.layout.widget_category)
            if (selected) colors.primary(chip, R.id.widget_category)
            else colors.text(chip, R.id.widget_category, secondary = true)
            chip.setTextViewText(R.id.widget_category, label)
            chip.setContentDescription(R.id.widget_category, if (selected) context.getString(R.string.widget_category_selected, label) else label)
            chip.setOnClickPendingIntent(R.id.widget_category, categoryAction(context, id, CounterWidgetProvider.SELECT_CATEGORY, category))
            views.addView(R.id.widget_category_items, chip)
        }
        fun scrollButton(view: Int, target: Int, available: Boolean) {
            views.setViewVisibility(view, when {
                !overflow -> View.GONE
                available -> View.VISIBLE
                else -> View.INVISIBLE
            })
            colors.header(views, view)
            if (available) {
                val category = tabs.options[target].first
                views.setOnClickPendingIntent(view, categoryAction(context, id, CounterWidgetProvider.SCROLL_CATEGORIES, category))
            }
        }
        scrollButton(R.id.widget_category_previous, (start - capacity).coerceAtLeast(0), start > 0)
        scrollButton(R.id.widget_category_next, end, end < tabs.options.size)
        views.setViewVisibility(R.id.widget_category_action, if (showAction) View.VISIBLE else View.GONE)
        if (showAction) headerAction(context, id, views, R.id.widget_category_action, size, colors)
    }

    private fun categoryAction(context: Context, id: Int, action: String, category: String?): PendingIntent {
        val intent = Intent(context, CounterWidgetProvider::class.java).apply {
            this.action = action
            data = CounterWidgetProvider.identity(context, id, action, category)
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            putExtra(CounterWidgetProvider.CATEGORY_ID, category)
        }
        return PendingIntent.getBroadcast(context, 0, intent, immutableFlags)
    }

    private fun headerAction(context: Context, id: Int, views: RemoteViews, view: Int, size: Size, colors: WidgetColors) {
        colors.header(views, view)
        views.setTextViewText(view, if (size.narrow) "↗" else "+")
        views.setContentDescription(view, context.getString(if (size.narrow) R.string.widget_open else R.string.widget_add))
        views.setOnClickPendingIntent(view, launch(context, id, if (size.narrow) "home" else "add"))
    }

    @Suppress("DEPRECATION")
    private fun attachLegacyRows(context: Context, views: RemoteViews, id: Int, rowSize: WidgetRowSize) {
        val adapter = Intent(context, CounterWidgetCollectionService::class.java).apply {
            data = CounterWidgetProvider.identity(context, id, "list/${rowSize.name}")
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            putExtra(ROW_SIZE, rowSize.name)
        }
        views.setRemoteAdapter(R.id.widget_list, adapter)
    }

    @Suppress("DEPRECATION")
    private fun refreshLegacyRows(manager: AppWidgetManager, id: Int) {
        manager.notifyAppWidgetViewDataChanged(id, R.id.widget_list)
    }

    fun row(context: Context, counter: WidgetCounter, size: WidgetRowSize, colors: WidgetColors): RemoteViews {
        val layout = when (size) {
            WidgetRowSize.NARROW -> R.layout.widget_row_narrow
            WidgetRowSize.SHORT -> R.layout.widget_row
            WidgetRowSize.TALL -> R.layout.widget_row_tall
        }
        return RemoteViews(context.packageName, layout).apply {
            colors.row(this)
            colors.text(this, R.id.widget_title)
            setTextColor(R.id.widget_count, counter.color)
            if (size == WidgetRowSize.TALL) colors.text(this, R.id.widget_today, secondary = true)
            setTextViewText(R.id.widget_title, counter.displayName)
            val value = readableCount(counter.today, 6)
            setTextViewText(R.id.widget_count, value)
            if (value.length > 4) setTextViewTextSize(R.id.widget_count, TypedValue.COMPLEX_UNIT_SP, 17f)
            setContentDescription(R.id.widget_details, detailsDescription(context, counter))
            setOnClickFillInIntent(R.id.widget_details, rowAction(counter.id, 0))
            actions(context, this, counter) { view, delta ->
                setOnClickFillInIntent(view, rowAction(counter.id, delta))
            }
        }
    }

    private fun rowAction(id: String, delta: Int) = Intent().apply {
        putExtra(CounterWidgetProvider.COUNTER_ID, id)
        putExtra(CounterWidgetProvider.DELTA, delta)
    }

    private inline fun actions(
        context: Context, views: RemoteViews, counter: WidgetCounter, click: (Int, Int) -> Unit,
    ) {
        views.setInt(R.id.widget_plus, "setColorFilter", counter.color)
        views.setInt(R.id.widget_minus, "setColorFilter", counter.color)
        views.setContentDescription(R.id.widget_minus, context.getString(R.string.widget_subtract_description, counter.displayName))
        views.setContentDescription(R.id.widget_plus, context.getString(R.string.widget_add_description, counter.displayName))
        click(R.id.widget_minus, -1)
        click(R.id.widget_plus, 1)
    }

    private fun detailsDescription(context: Context, counter: WidgetCounter) = context.getString(
        R.string.widget_detail_description, counter.displayName, counter.today.toString(),
    )

    private fun readableCount(value: Long, limit: Int): String {
        val full = value.toString()
        if (full.length <= limit) return full
        val magnitude = abs(value.toDouble())
        val (divisor, suffix) = when {
            magnitude >= 1e16 -> 1e16 to "京"
            magnitude >= 1e12 -> 1e12 to "万亿"
            magnitude >= 1e8 -> 1e8 to "亿"
            else -> 1e4 to "万"
        }
        val format = NumberFormat.getNumberInstance(Locale.SIMPLIFIED_CHINESE).apply {
            isGroupingUsed = false
            maximumFractionDigits = 1
        }
        return format.format(value / divisor) + suffix
    }

    internal fun stableId(id: String): Long = ByteBuffer.wrap(
        MessageDigest.getInstance("SHA-256").digest(id.toByteArray(Charsets.UTF_8)),
    ).getLong() and Long.MAX_VALUE

    private const val immutableFlags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    private fun launch(context: Context, id: Int, screen: String, counterId: String? = null) =
        PendingIntent.getActivity(context, 0, CounterWidgetProvider.open(context, id, screen, counterId), immutableFlags)

    private fun configure(context: Context, id: Int): PendingIntent {
        val intent = Intent(context, CounterWidgetConfigActivity::class.java).apply {
            action = AppWidgetManager.ACTION_APPWIDGET_CONFIGURE
            data = CounterWidgetProvider.identity(context, id, "select")
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        }
        return PendingIntent.getActivity(context, 0, intent, immutableFlags)
    }
}

class CounterWidgetCollectionService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory = object : RemoteViewsFactory {
        private val widgetId = CounterWidgetProvider.widgetId(intent)
        private val rowSize = enumValueOf<WidgetRowSize>(intent.getStringExtra(ROW_SIZE) ?: WidgetRowSize.SHORT.name)
        private var rows = emptyList<WidgetCounter>()
        private var colors = WidgetColors("system", false)

        override fun onCreate() = Unit
        override fun onDestroy() { rows = emptyList() }
        override fun getCount() = rows.size
        override fun getItemId(position: Int) = rows.getOrNull(position)?.let { CounterWidgetViews.stableId(it.id) } ?: -1L
        override fun hasStableIds() = true
        override fun getLoadingView(): RemoteViews? = null
        override fun getViewTypeCount() = 1
        override fun getViewAt(position: Int): RemoteViews? = rows.getOrNull(position)?.let {
            CounterWidgetViews.row(applicationContext, it, rowSize, colors)
        }

        override fun onDataSetChanged() {
            val options = CounterWidgetPreferences.get(applicationContext, widgetId)
            val snapshot = runCatching { WidgetSnapshot(CounterWidgetStore.read(applicationContext)) }.getOrNull() ?: return
            val configured = options.select(snapshot)
            rows = options.filter(configured, options.activeCategory(snapshot, configured))
            colors = WidgetColors.from(options, snapshot)
        }
    }
}
