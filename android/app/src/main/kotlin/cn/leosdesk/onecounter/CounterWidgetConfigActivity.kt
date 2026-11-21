package cn.leosdesk.onecounter

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Spinner
import android.widget.Switch
import android.widget.TextView

class CounterWidgetConfigActivity : Activity() {
    private val themeValues = listOf("system", "app", "light", "dark")

    override fun onCreate(savedInstanceState: Bundle?) {
        val dark = resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        if (dark) setTheme(android.R.style.Theme_Material_NoActionBar)
        super.onCreate(savedInstanceState)
        val id = CounterWidgetProvider.widgetId(intent)
        val result = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        setResult(RESULT_CANCELED, result)
        if (!CounterWidgetProvider.isBound(this, id)) {
            finish()
            return
        }

        val container = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        val form = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(24), dp(20), dp(24), dp(16))
        }
        val scroll = ScrollView(this).apply { addView(form) }
        container.addView(scroll, LinearLayout.LayoutParams(-1, 0, 1f))
        val save = Button(this).apply {
            setText(R.string.widget_save)
            isAllCaps = false
            isEnabled = false
            backgroundTintList = ColorStateList.valueOf(getColor(R.color.widget_accent))
            setTextColor(getColor(R.color.widget_on_accent))
        }
        container.addView(save, LinearLayout.LayoutParams(-1, dp(52)).apply {
            marginStart = dp(24)
            marginEnd = dp(24)
            bottomMargin = dp(12)
        })
        applyInsets(container)
        setContentView(container)

        form.addView(label(R.string.widget_setup, 24, true))
        form.addView(label(R.string.widget_setup_caption, 14, false), margins(top = 8, bottom = 20))
        val loading = label(R.string.widget_loading, 14, false)
        form.addView(loading)

        val app = applicationContext
        CounterWidgetStore.worker.execute {
            val snapshot = runCatching { WidgetSnapshot(CounterWidgetStore.read(app)) }.getOrNull()
            val option = CounterWidgetPreferences.get(app, id)
            runOnUiThread {
                if (isFinishing || isDestroyed) return@runOnUiThread
                if (snapshot == null) {
                    loading.setText(R.string.widget_error)
                    return@runOnUiThread
                }
                form.removeView(loading)
                val dashboard = Switch(this).apply {
                    setText(R.string.widget_follow_dashboard)
                    minHeight = dp(48)
                    isChecked = savedInstanceState?.getBoolean("dashboard") ?: (option.selected == null)
                }
                form.addView(dashboard)
                val explanation = label(if (snapshot.counters.isEmpty()) R.string.widget_empty else R.string.widget_manual_selection, 14, false)
                form.addView(explanation, margins(bottom = 8))

                val selection = savedInstanceState?.getStringArrayList("choices")?.toSet()
                    ?: option.selected.orEmpty().toSet()
                val checks = snapshot.counters.associate { counter ->
                    val choice = CheckBox(this).apply {
                        text = counter.displayName
                        minHeight = dp(48)
                        isChecked = counter.id in selection
                    }
                    form.addView(choice)
                    counter.id to choice
                }
                fun updateChoices() {
                    checks.values.forEach { it.visibility = if (dashboard.isChecked) View.GONE else View.VISIBLE }
                    save.isEnabled = dashboard.isChecked || checks.values.any { it.isChecked }
                }
                dashboard.setOnCheckedChangeListener { _, _ -> updateChoices() }
                checks.values.forEach { check -> check.setOnCheckedChangeListener { _, _ -> updateChoices() } }

                form.addView(label(R.string.widget_appearance, 18, true), margins(top = 21, bottom = 4))
                val themes = Spinner(this).apply {
                    val labels = listOf(R.string.widget_theme_system, R.string.widget_theme_app, R.string.widget_theme_light, R.string.widget_theme_dark)
                    adapter = ArrayAdapter(this@CounterWidgetConfigActivity, android.R.layout.simple_spinner_dropdown_item, labels.map { getString(it) })
                    setSelection(savedInstanceState?.getInt("theme") ?: themeValues.indexOf(option.theme).coerceAtLeast(0))
                    contentDescription = getString(R.string.widget_appearance)
                    minimumHeight = dp(48)
                }
                form.addView(themes, margins(bottom = 8))
                val solid = CheckBox(this).apply {
                    setText(R.string.widget_solid_background)
                    minHeight = dp(48)
                    isChecked = savedInstanceState?.getBoolean("opaque") ?: option.opaque
                }
                form.addView(solid)
                saveFormState = { state ->
                    state.putBoolean("dashboard", dashboard.isChecked)
                    state.putStringArrayList("choices", ArrayList(checks.filterValues { it.isChecked }.keys))
                    state.putInt("theme", themes.selectedItemPosition)
                    state.putBoolean("opaque", solid.isChecked)
                }
                save.setOnClickListener {
                    val selected = if (dashboard.isChecked) null else checks.filterValues { it.isChecked }.keys.toList()
                    CounterWidgetPreferences.set(app, id, CounterWidgetOptions(selected, themeValues[themes.selectedItemPosition], solid.isChecked))
                    CounterWidgetUpdates.retry(app, id)
                    setResult(RESULT_OK, result)
                    finish()
                }
                updateChoices()
            }
        }
    }

    private var saveFormState: ((Bundle) -> Unit)? = null

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        saveFormState?.invoke(outState)
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density + .5f).toInt()

    private fun margins(top: Int = 0, bottom: Int = 0) = LinearLayout.LayoutParams(-1, -2).apply {
        topMargin = dp(top)
        bottomMargin = dp(bottom)
    }

    private fun label(resource: Int, size: Int, heading: Boolean) = TextView(this).apply {
        setText(resource)
        textSize = size.toFloat()
        gravity = Gravity.START
        if (heading) setTypeface(typeface, Typeface.BOLD)
    }

    @Suppress("DEPRECATION")
    private fun applyInsets(container: View) {
        if (Build.VERSION.SDK_INT < 35) return
        container.setOnApplyWindowInsetsListener { view, insets ->
            val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
            view.setPadding(bars.left, bars.top, bars.right, bars.bottom)
            insets
        }
    }
}
