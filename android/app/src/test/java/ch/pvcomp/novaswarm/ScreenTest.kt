package ch.pvcomp.novaswarm

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Rect
import android.view.MotionEvent
import android.view.View
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import androidx.window.layout.FoldingFeature
import androidx.window.testing.layout.FoldingFeature
import androidx.window.testing.layout.TestWindowLayoutInfo
import androidx.window.testing.layout.WindowLayoutInfoPublisherRule
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import android.os.Looper
import java.io.File

/** Rendert mit der echten Android-Grafikbibliothek (Skia) auf der JVM und prüft die Activity. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [36])
class ScreenTest {
    @get:Rule val folds = WindowLayoutInfoPublisherRule()

    private val renderer by lazy {
        val r = ApplicationProvider.getApplicationContext<android.content.Context>().resources
        Renderer(r.getFont(R.font.nunito_sans_bold), r.getFont(R.font.nunito_sans_black))
    }

    private fun shot(name: String, g: Game, l: ScreenLayout) {
        val b = Bitmap.createBitmap(l.w.toInt(), l.h.toInt(), Bitmap.Config.ARGB_8888)
        renderer.draw(Canvas(b), g, l, 0.016f, false, true)
        val dir = File(System.getProperty("shots")!!).apply { mkdirs() }
        File(dir, "$name.png").outputStream().use { b.compress(Bitmap.CompressFormat.PNG, 100, it) }
        val px = IntArray(b.width * b.height); b.getPixels(px, 0, b.width, 0, 0, b.width, b.height)
        assertTrue("$name ist leer", px.asSequence().filterIndexed { i, _ -> i % 97 == 0 }.toSet().size > 200)
    }

    private fun play(wave: Int, min: Float, cond: (Game) -> Boolean = { true }): Game {
        val g = Game(hiScore = 48200, startWave = wave, god = true, bot = true).apply { newGame() }
        g.player.weapon = 4; g.player.drones = 2; g.player.shield = true
        repeat(60 * 90) { if (g.t >= min && cond(g)) return g; g.frame(1 / 60f) }
        return g
    }

    private val cover = ScreenLayout(1080f, 2520f, 2.625f, Box(0f, 90f, 1080f, 2520f))
    private val inner = ScreenLayout(1968f, 2184f, 2.25f, Box(0f, 0f, 1968f, 2184f))
    private val wide = ScreenLayout(2184f, 1968f, 2.25f, Box(0f, 0f, 2184f, 1968f))
    private val table = ScreenLayout(2184f, 1968f, 2.25f, Box(0f, 0f, 2184f, 1968f), Box(0f, 984f, 2184f, 984f))

    @Test fun bilder() {
        shot("titel_aussen", Game(hiScore = 48200).apply { frame(0.02f) }, cover)
        shot("titel_innen", Game(hiScore = 48200).apply { frame(0.02f) }, inner)
        shot("spiel_aussen", play(6, 9f) { it.eBullets.size > 3 }, cover)
        shot("strahl_innen", play(6, 8f) { g -> g.hazards.any { it.fired } }, inner)
        shot("boss_quer", play(5, 8f) { g -> g.hazards.any { it.kind == HK.SWEEP && it.fired } }, wide)
        shot("tisch", play(3, 8f) { g -> g.hazards.any { it.kind == HK.TETHER && it.t > 1 } }, table)
        shot("pause_innen", play(2, 7f).apply { pause() }, inner)
        val over = Game(startWave = 8, bot = true).apply { newGame() }
        while (over.state != GS.OVER) over.frame(1 / 60f)
        repeat(95) { over.frame(1 / 60f) }
        shot("ende_aussen", over, cover)
    }

    private fun MainActivity.idle() { shadowOf(view.gameLooper).idle(); shadowOf(Looper.getMainLooper()).idle(); shadowOf(view.gameLooper).idle() }
    private fun MainActivity.state(): GS { idle(); var s: GS? = null; view.onGame { s = state }; idle(); return s!! }
    private fun MainActivity.step() { view.onGame { frame(0.016f) }; idle() }
    private fun MainActivity.touch(x: Float, y: Float) {
        for (a in listOf(MotionEvent.ACTION_DOWN, MotionEvent.ACTION_UP)) MotionEvent.obtain(0, 0, a, x, y, 0).let { view.dispatchTouchEvent(it); it.recycle() }
        step()
    }
    private fun View.size(w: Int, h: Int) {
        measure(View.MeasureSpec.makeMeasureSpec(w, View.MeasureSpec.EXACTLY), View.MeasureSpec.makeMeasureSpec(h, View.MeasureSpec.EXACTLY))
        layout(0, 0, w, h)
    }

    @Test fun faltenPausiertUndWechseltLayout() {
        ActivityScenario.launch(MainActivity::class.java).use { sc ->
            sc.onActivity { a ->
                a.view.size(400, 960); a.idle()
                assertEquals(Mode.TALL, a.view.layout!!.mode)
                assertEquals(GS.TITLE, a.state())
                a.touch(200f, 300f)
                assertEquals(GS.PLAY, a.state())
                a.view.size(900, 800) // aufklappen
                assertEquals(GS.PAUSED, a.state())
                assertEquals(Mode.SIDE, a.view.layout!!.mode)
                a.touch(450f, 300f)
                assertEquals(GS.PLAY, a.state())
            }
            sc.onActivity { a ->
                folds.overrideWindowLayoutInfo(TestWindowLayoutInfo(listOf(
                    FoldingFeature(Rect(0, 0, 900, 800), 400, 0, FoldingFeature.State.HALF_OPENED, FoldingFeature.Orientation.HORIZONTAL))))
                a.idle()
                assertEquals(Mode.TABLETOP, a.view.layout!!.mode)
                assertEquals(GS.PAUSED, a.state())
                a.touch(450f, 200f)
                val p = a.view.layout!!.controls.first { it.id == CtlId.PAUSE }
                a.touch(p.x, p.y)
                assertEquals(GS.PAUSED, a.state())
            }
        }
    }
}
