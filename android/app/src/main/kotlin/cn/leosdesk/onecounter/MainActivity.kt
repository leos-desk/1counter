package cn.leosdesk.onecounter

import android.appwidget.AppWidgetManager
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingRoute: Map<String, Any?>? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        acceptRoute(intent)
        val app = applicationContext
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cn.leosdesk.onecounter/widget")
            .also { bridge ->
                bridge.setMethodCallHandler { call, result ->
                    when (call.method) {
                        "takeRoute" -> {
                            result.success(pendingRoute)
                            pendingRoute = null
                        }
                        "pin" -> {
                            val manager = AppWidgetManager.getInstance(app)
                            val size = CounterWidgetSize.entries.firstOrNull { it.key == call.arguments }
                            val accepted = size != null && android.os.Build.VERSION.SDK_INT >= 26 &&
                                manager.isRequestPinAppWidgetSupported &&
                                manager.requestPinAppWidget(size.component(app), null, null)
                            result.success(accepted)
                        }
                        "read", "save", "includeCounter" -> CounterWidgetStore.worker.execute {
                            try {
                                val answer = when (call.method) {
                                    "save" -> {
                                        val saved = CounterWidgetStore.saveApp(
                                            app,
                                            checkNotNull(call.argument<String>("content")),
                                            (call.argument<Number>("revision") ?: 0).toLong(),
                                            call.argument<Boolean>("replace") == true,
                                        )
                                        CounterWidgetUpdates.schedule(app)
                                        saved.toString()
                                    }
                                    "includeCounter" -> {
                                        CounterWidgetProvider.includeCounter(
                                            app,
                                            call.argument<Int>("widgetId") ?: AppWidgetManager.INVALID_APPWIDGET_ID,
                                            checkNotNull(call.argument<String>("counterId")),
                                        )
                                        null
                                    }
                                    else -> CounterWidgetStore.read(app)?.toString()
                                }
                                runOnUiThread { result.success(answer) }
                            } catch (error: Exception) {
                                runOnUiThread { result.error("local_store", error.localizedMessage, null) }
                            }
                        }
                        else -> result.notImplemented()
                    }
                }
            }
        CounterWidgetUpdates.onCounterChanged = { channel?.invokeMethod("widgetChanged", null) }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        CounterWidgetUpdates.onCounterChanged = null
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        acceptRoute(intent)
        if (pendingRoute != null) channel?.invokeMethod("routeAvailable", null)
    }

    override fun onResume() {
        super.onResume()
        CounterWidgetUpdates.schedule(applicationContext)
    }

    private fun acceptRoute(intent: Intent) {
        if (intent.action != CounterWidgetProvider.OPEN_APP) return
        val screen = intent.getStringExtra(CounterWidgetProvider.SCREEN) ?: return
        pendingRoute = mapOf(
            "screen" to screen,
            "widgetId" to intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID),
            "counterId" to intent.getStringExtra(CounterWidgetProvider.COUNTER_ID),
        )
        intent.action = Intent.ACTION_MAIN
    }
}
