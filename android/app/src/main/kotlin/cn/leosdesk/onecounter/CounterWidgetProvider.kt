package cn.leosdesk.onecounter

import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.util.Calendar
import java.util.Date

internal enum class CounterWidgetSize(
    val key: String,
    private val provider: Class<out CounterWidgetProvider>,
    val nominalWidth: Float,
    val nominalHeight: Float,
) {
    COMPACT("compact", CounterWidgetProvider::class.java, 160f, 156f),
    WIDE("wide", WideCounterWidgetProvider::class.java, 320f, 156f),
    LARGE("large", LargeCounterWidgetProvider::class.java, 320f, 320f);

    fun component(context: Context) = ComponentName(context, provider)
}

class WideCounterWidgetProvider : CounterWidgetProvider()

class LargeCounterWidgetProvider : CounterWidgetProvider()

open class CounterWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        updateFromBroadcast(context)
        scheduleDayBoundary(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        updateFromBroadcast(context)
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        ids.forEach { CounterWidgetPreferences.remove(context, it) }
    }

    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) {
        val previous = oldIds.map { CounterWidgetPreferences.get(context, it) }
        oldIds.forEach { CounterWidgetPreferences.remove(context, it) }
        newIds.zip(previous).forEach { (id, options) -> CounterWidgetPreferences.restore(context, id, options) }
    }

    override fun onDisabled(context: Context) {
        if (boundWidgets(context, AppWidgetManager.getInstance(context)).isEmpty()) {
            context.getSystemService(AlarmManager::class.java).cancel(dayAlarm(context))
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        val app = context.applicationContext
        when (intent.action) {
            ADJUST -> {
                val pending = goAsync()
                val time = Date()
                CounterWidgetStore.worker.execute {
                    try {
                        adjust(app, intent, time)
                    } finally {
                        pending.finish()
                    }
                }
            }
            RETRY -> {
                val id = widgetId(intent)
                if (isBound(app, id)) CounterWidgetUpdates.retry(app, id)
            }
            SELECT_CATEGORY, SCROLL_CATEGORIES -> {
                val id = widgetId(intent)
                if (!isBound(app, id)) return
                val category = intent.getStringExtra(CATEGORY_ID)
                if (intent.action == SELECT_CATEGORY) {
                    CounterWidgetPreferences.setCategory(app, id, category)
                } else {
                    CounterWidgetPreferences.scrollCategories(app, id, category)
                }
                val pending = goAsync()
                CounterWidgetUpdates.schedule(app, id) { pending.finish() }
            }
            DAY_CHANGE, Intent.ACTION_DATE_CHANGED, Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> {
                updateFromBroadcast(app)
                scheduleDayBoundary(app)
            }
        }
    }

    private fun updateFromBroadcast(context: Context) {
        val pending = goAsync()
        CounterWidgetUpdates.schedule(context) { pending?.finish() }
    }

    companion object {
        internal const val OPEN_APP = "cn.leosdesk.onecounter.widget.OPEN_APP"
        internal const val ADJUST = "cn.leosdesk.onecounter.widget.ADJUST"
        internal const val RETRY = "cn.leosdesk.onecounter.widget.RETRY"
        internal const val ROW = "cn.leosdesk.onecounter.widget.ROW"
        internal const val SELECT_CATEGORY = "cn.leosdesk.onecounter.widget.SELECT_CATEGORY"
        internal const val SCROLL_CATEGORIES = "cn.leosdesk.onecounter.widget.SCROLL_CATEGORIES"
        private const val DAY_CHANGE = "cn.leosdesk.onecounter.widget.DAY_CHANGE"
        internal const val SCREEN = "screen"
        internal const val COUNTER_ID = "counterId"
        internal const val CATEGORY_ID = "categoryId"
        internal const val DELTA = "delta"

        internal fun boundWidgets(context: Context, manager: AppWidgetManager): List<Pair<Int, CounterWidgetSize>> =
            CounterWidgetSize.entries.flatMap { size -> manager.getAppWidgetIds(size.component(context)).map { it to size } }

        internal fun widgetId(intent: Intent) = intent.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID,
        )

        internal fun isBound(context: Context, id: Int): Boolean {
            if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return false
            val provider = AppWidgetManager.getInstance(context).getAppWidgetInfo(id)?.provider ?: return false
            return CounterWidgetSize.entries.any { it.component(context) == provider }
        }

        internal fun identity(context: Context, id: Int, action: String, counterId: String? = null): Uri =
            Uri.Builder().scheme("onecounter").authority(context.packageName)
                .appendPath("widget").appendPath(id.toString()).appendPath(action)
                .apply { if (counterId != null) appendPath(counterId) }.build()

        internal fun open(context: Context, id: Int, screen: String, counterId: String? = null) =
            Intent(context, MainActivity::class.java).apply {
                action = OPEN_APP
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                data = identity(context, id, screen, counterId)
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                putExtra(SCREEN, screen)
                putExtra(COUNTER_ID, counterId)
            }

        private fun dayAlarm(context: Context): PendingIntent = PendingIntent.getBroadcast(
            context, 0, Intent(context, CounterWidgetProvider::class.java).setAction(DAY_CHANGE),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )

        private fun scheduleDayBoundary(context: Context) {
            if (boundWidgets(context, AppWidgetManager.getInstance(context)).isEmpty()) return
            val tomorrow = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, 1)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            context.getSystemService(AlarmManager::class.java).setWindow(
                AlarmManager.RTC, tomorrow.timeInMillis, 3_600_000, dayAlarm(context),
            )
        }

        internal fun adjust(context: Context, intent: Intent, time: Date) {
            val id = widgetId(intent)
            val counterId = intent.getStringExtra(COUNTER_ID) ?: return
            val delta = intent.getIntExtra(DELTA, 0)
            if ((delta != 1 && delta != -1) || !isBound(context, id)) return
            try {
                val options = CounterWidgetPreferences.get(context, id)
                if (CounterWidgetStore.adjust(context, counterId, delta, time, options.selected)) {
                    CounterWidgetUpdates.applied(context, counterId)
                } else {
                    CounterWidgetUpdates.schedule(context)
                }
            } catch (error: Exception) {
                Log.e("CounterWidget", "Unable to save widget count", error)
                CounterWidgetUpdates.failed(context, id)
            }
        }

        internal fun includeCounter(context: Context, id: Int, counterId: String) {
            if (!isBound(context, id)) return
            val snapshot = WidgetSnapshot(CounterWidgetStore.read(context))
            val added = snapshot.counters.firstOrNull { it.id == counterId } ?: return
            val options = CounterWidgetPreferences.get(context, id)
            if (options.selected != null || !added.onHome) {
                val selection = options.select(snapshot).map { it.id }
                CounterWidgetPreferences.set(context, id, options.copy(selected = (selection + counterId).distinct()))
            }
            CounterWidgetUpdates.schedule(context)
        }
    }
}

/** The Launcher starts this invisible activity for a collection item through its PendingIntent. */
class CounterWidgetRowActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = applicationContext
        val id = CounterWidgetProvider.widgetId(intent)
        val counterId = intent.getStringExtra(CounterWidgetProvider.COUNTER_ID)
        if (intent.action == CounterWidgetProvider.ROW && counterId != null && CounterWidgetProvider.isBound(app, id)) {
            if (intent.getIntExtra(CounterWidgetProvider.DELTA, 0) == 0) {
                startActivity(CounterWidgetProvider.open(app, id, "detail", counterId))
            } else {
                val click = intent
                val time = Date()
                CounterWidgetStore.worker.execute { CounterWidgetProvider.adjust(app, click, time) }
            }
        }
        finish()
    }
}

internal object CounterWidgetUpdates {
    private val handler = Handler(Looper.getMainLooper())
    private val counterIds = mutableSetOf<String>()
    private val widgetIds = mutableSetOf<Int>()
    private val failedWidgets = mutableSetOf<Int>()
    private val completions = mutableListOf<() -> Unit>()
    private var all = false
    private var queued = false
    private var notifyApp = false
    var onCounterChanged: (() -> Unit)? = null

    fun schedule(context: Context, widgetId: Int? = null, completion: (() -> Unit)? = null) = handler.post {
        if (widgetId == null) all = true else widgetIds.add(widgetId)
        if (completion != null) completions.add(completion)
        enqueue(context.applicationContext)
    }

    fun applied(context: Context, counterId: String) = handler.post {
        counterIds.add(counterId)
        notifyApp = true
        enqueue(context.applicationContext)
    }

    fun failed(context: Context, id: Int) = handler.post {
        failedWidgets.add(id)
        all = true
        enqueue(context.applicationContext)
    }

    fun retry(context: Context, id: Int) = handler.post {
        failedWidgets.remove(id)
        all = true
        enqueue(context.applicationContext)
    }

    private fun enqueue(app: Context) {
        if (queued) return
        queued = true
        handler.postDelayed({
            val affected = if (all) null else counterIds.toSet()
            val widgets = widgetIds.toSet()
            val errors = failedWidgets.toSet()
            val completed = completions.toList()
            all = false
            counterIds.clear()
            widgetIds.clear()
            completions.clear()
            queued = false
            if (notifyApp) {
                notifyApp = false
                onCounterChanged?.invoke()
            }
            CounterWidgetStore.worker.execute {
                try {
                    CounterWidgetViews.update(app, affected, widgets, errors)
                } finally {
                    completed.forEach { it() }
                }
            }
        }, 90)
    }
}
