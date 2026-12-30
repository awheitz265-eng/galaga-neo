package ch.pvcomp.novaswarm

import android.annotation.SuppressLint
import android.app.Activity
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.window.OnBackInvokedDispatcher
import androidx.core.util.Consumer
import androidx.window.java.layout.WindowInfoTrackerCallbackAdapter
import androidx.window.layout.FoldingFeature
import androidx.window.layout.WindowInfoTracker
import androidx.window.layout.WindowLayoutInfo

class MainActivity : Activity() {
    lateinit var view: GameView; private set
    private lateinit var audio: AudioOut
    private lateinit var folds: WindowInfoTrackerCallbackAdapter
    private val onFold = Consumer<WindowLayoutInfo> { info ->
        // Halb geklappt mit waagrechtem Scharnier = Gerät steht wie ein kleiner Laptop auf dem Tisch
        val f = info.displayFeatures.filterIsInstance<FoldingFeature>()
            .firstOrNull { it.state == FoldingFeature.State.HALF_OPENED && it.orientation == FoldingFeature.Orientation.HORIZONTAL }
        view.setHinge(f?.bounds)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val prefs = getSharedPreferences("novaswarm", Context.MODE_PRIVATE)
        val synth = Synth(AudioOut.RATE, prefs.getBoolean("muted", false)) { prefs.edit().putBoolean("muted", it).apply() }
        val game = Game(synth, prefs.getInt("hi", 0), { prefs.edit().putInt("hi", it).apply() }, ::vibrate)
        audio = AudioOut(synth)
        view = GameView(this, game, synth)

        window.attributes = window.attributes.apply {
            layoutInDisplayCutoutMode = if (Build.VERSION.SDK_INT >= 30) WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
            else WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
        setContentView(view)
        view.requestFocus()
        hideBars()

        folds = WindowInfoTrackerCallbackAdapter(WindowInfoTracker.getOrCreate(this))
        if (Build.VERSION.SDK_INT >= 33) onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, ::back)
    }

    override fun onStart() { super.onStart(); folds.addWindowLayoutInfoListener(this, mainExecutor, onFold) }
    override fun onStop() { folds.removeWindowLayoutInfoListener(onFold); super.onStop() }
    override fun onResume() { super.onResume(); audio.start() }
    override fun onPause() { view.pauseGame(); audio.stop(); super.onPause() }
    override fun onDestroy() { super.onDestroy(); view.release() }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideBars() else view.pauseGame()
    }

    @SuppressLint("GestureBackNavigation") // ab Android 13 übernimmt der Callback in onCreate
    @Deprecated("Nur für Android 12 und älter")
    override fun onBackPressed() = back()

    /** Zurück pausiert ein laufendes Spiel, sonst wird die App verlassen. */
    private fun back() = view.onGame { if (state == GS.PLAY) pause() else runOnUiThread { finish() } }

    @Suppress("DEPRECATION")
    private fun hideBars() {
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let {
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
                it.hide(WindowInsets.Type.systemBars())
            }
        } else {
            window.decorView.systemUiVisibility = View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or View.SYSTEM_UI_FLAG_FULLSCREEN or
                View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or View.SYSTEM_UI_FLAG_LAYOUT_STABLE or
                View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        }
    }

    private fun vibrate(h: Haptic) {
        val effect = when (h) {
            Haptic.TICK -> VibrationEffect.EFFECT_TICK
            Haptic.CLICK -> VibrationEffect.EFFECT_CLICK
            Haptic.HEAVY -> VibrationEffect.EFFECT_HEAVY_CLICK
        }
        getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createPredefined(effect))
    }
}
