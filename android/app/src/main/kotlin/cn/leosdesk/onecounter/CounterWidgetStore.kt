package cn.leosdesk.onecounter

import android.content.Context
import android.util.AtomicFile
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileNotFoundException
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.UUID
import java.util.concurrent.Executors

internal const val WIDGET_REVISION = "widget_revision"

internal data class WidgetCounter(
    val id: String,
    val displayName: String,
    val today: Long,
    val onHome: Boolean,
    val color: Int,
    val categoryId: String?,
)

internal data class WidgetCategory(val id: String, val name: String)

internal fun JSONArray.objects() = (0 until length()).asSequence().map(::getJSONObject)

internal class WidgetSnapshot(body: JSONObject?) {
    val theme = body?.optJSONObject("settings")?.optString("theme_mode") ?: "system"
    val categories = body?.getJSONArray("categories")?.objects()
        ?.sortedBy { it.optInt("sort_order") }
        ?.map { WidgetCategory(it.getString("id"), it.getString("name")) }
        ?.toList().orEmpty()
    val counters: List<WidgetCounter>

    init {
        val categoryIds = categories.mapTo(mutableSetOf()) { it.id }
        val categoryColors = body?.getJSONArray("categories")?.objects()
            ?.associate { it.getString("id") to it.optLong("color", 0xff0b63f6L).toInt() }
            .orEmpty()
        val day = widgetDate(Date())
        val amounts = mutableMapOf<String, Long>()
        body?.getJSONArray("logs")?.objects()?.forEach { event ->
            if (event.getString("date_string") == day) {
                val id = event.getString("counter_id")
                amounts[id] = (amounts[id] ?: 0) + event.getLong("delta")
            }
        }
        counters = body?.getJSONArray("counters")?.objects()
            ?.filter { it.optInt("archived") != 1 }
            ?.sortedBy { it.optInt("sort_order") }
            ?.map { row ->
                val id = row.getString("id")
                val name = row.getString("name")
                val emoji = (row.opt("emoji") as? String)?.takeIf { it.isNotBlank() }
                val displayName = if (emoji == null) name else "$emoji $name"
                val categoryId = (row.opt("category_id") as? String)?.takeIf { it in categoryIds }
                val ownColor = row.optLong("color", 0xff0b63f6L).toInt()
                val color = if (row.optBoolean("follow_category_color", false) ||
                    row.optInt("follow_category_color", 0) == 1) categoryColors[categoryId] ?: ownColor else ownColor
                WidgetCounter(
                    id, displayName, amounts[id] ?: 0, row.optInt("show_on_dashboard", 1) != 0,
                    color, categoryId,
                )
            }?.toList().orEmpty()
    }
}

internal fun widgetDate(time: Date) = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(time)

internal object CounterWidgetStore {
    val worker = Executors.newSingleThreadExecutor()

    private fun file(context: Context): AtomicFile = AtomicFile(
        File(context.getDir("flutter", Context.MODE_PRIVATE), "onecounter.json"),
    )

    @Synchronized
    fun read(context: Context): JSONObject? {
        val file = file(context)
        val bytes = try {
            file.readFully()
        } catch (error: FileNotFoundException) {
            if (!file.baseFile.exists()) return null
            throw error
        }
        return JSONObject(bytes.toString(Charsets.UTF_8)).also(::validate)
    }

    private fun validate(body: JSONObject) {
        require(body.getString("appName") == "1counter" && body.getInt("version") == 2)
        body.getJSONArray("counters")
        body.getJSONArray("logs")
        body.getJSONArray("categories")
    }

    private fun commit(context: Context, body: JSONObject) {
        val file = file(context)
        val stream = file.startWrite()
        try {
            stream.write(body.toString().toByteArray(Charsets.UTF_8))
            stream.fd.sync()
            file.finishWrite(stream)
        } catch (error: Exception) {
            file.failWrite(stream)
            throw error
        }
    }

    @Synchronized
    fun saveApp(context: Context, content: String, seenRevision: Long, replace: Boolean): JSONObject {
        val next = JSONObject(content).also(::validate)
        // Confirmed restore must also work when the previous file cannot be decoded.
        val current = if (replace) runCatching { read(context) }.getOrNull() else read(context)
        val revision = current?.optLong(WIDGET_REVISION) ?: 0
        if (!replace && current != null) {
            mergeWidgetEvents(current, next, seenRevision)
        }
        next.put(WIDGET_REVISION, maxOf(revision, seenRevision))
        commit(context, next)
        return next
    }

    private fun mergeWidgetEvents(current: JSONObject, next: JSONObject, seenRevision: Long) {
        val widgetEvents = current.getJSONArray("logs").objects()
            .filter { it.optLong(WIDGET_REVISION) > 0 }
            .associateBy { it.getString("id") }
        val newEvents = next.getJSONArray("logs")
        val present = mutableSetOf<String>()
        for (event in newEvents.objects()) {
            val id = event.getString("id")
            present.add(id)
            widgetEvents[id]?.let { event.put(WIDGET_REVISION, it.getLong(WIDGET_REVISION)) }
        }
        val counters = next.getJSONArray("counters").objects().associateBy { it.getString("id") }
        for ((id, event) in widgetEvents) {
            if (id in present || event.getLong(WIDGET_REVISION) <= seenRevision) continue
            val counter = counters[event.getString("counter_id")] ?: continue
            newEvents.put(event)
            val timestamp = event.getString("timestamp")
            if (timestamp > counter.optString("updated_at")) counter.put("updated_at", timestamp)
        }
    }

    @Synchronized
    fun adjust(context: Context, id: String, delta: Int, time: Date, selected: List<String>?): Boolean {
        require(delta == 1 || delta == -1)
        val body = read(context) ?: return false
        val counter = body.getJSONArray("counters").objects()
            .firstOrNull { it.getString("id") == id && it.optInt("archived") != 1 }
            ?: return false
        if (!(selected?.contains(id) ?: (counter.optInt("show_on_dashboard", 1) != 0))) return false
        val timestamp = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US).format(time)
        val revision = body.optLong(WIDGET_REVISION) + 1
        body.getJSONArray("logs").put(JSONObject().apply {
            put("id", UUID.randomUUID().toString())
            put("counter_id", id)
            put("counter_name_snapshot", counter.getString("name"))
            put("delta", delta)
            put("action_type", if (delta > 0) "increment" else "decrement")
            put("timestamp", timestamp)
            put("date_string", widgetDate(time))
            put("note", JSONObject.NULL)
            put("created_at", timestamp)
            put(WIDGET_REVISION, revision)
        })
        if (timestamp > counter.optString("updated_at")) counter.put("updated_at", timestamp)
        body.put(WIDGET_REVISION, revision)
        commit(context, body)
        return true
    }
}
