package ch.pvcomp.novaswarm

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class LogicTest {
    private fun Game.run(sec: Float, dt: Float = 1 / 60f, until: () -> Boolean = { false }) {
        var t = 0f
        while (t < sec && !until()) { frame(dt); t += dt }
    }

    private fun started(wave: Int = 1, god: Boolean = false, bot: Boolean = false) =
        Game(startWave = wave, god = god, bot = bot).apply { newGame() }

    @Test fun botSpieltDurchMehrereWellenInklusiveBoss() {
        val g = started(god = true, bot = true)
        g.run(1500f) {
            for (e in g.enemies) assertTrue("${e.type} ${e.state}", e.x.isFinite() && e.y.isFinite() && e.heading.isFinite())
            g.wave >= 8
        }
        assertEquals("nach ${g.t} s", 8, g.wave)
        assertTrue(g.kills > 200)
    }

    @Test fun jedeSpaetereWelleLaeuftStabil() {
        for (w in 9..16) {
            val g = started(w, god = true, bot = true)
            g.run(600f) { g.wave > w }
            assertEquals("Welle $w nicht beendet", w + 1, g.wave)
        }
    }

    @Test fun ohneGegenwehrEndetDasSpielUndSpeichertRekord() {
        var saved = -1
        val g = Game(startWave = 6, bot = true, saveHi = { saved = it }).apply { newGame() }
        g.run(1200f) { g.state == GS.OVER }
        assertEquals(GS.OVER, g.state)
        assertEquals(g.score, saved)
        g.run(2f); g.press(Btn.TAP); g.frame(0.016f)
        assertEquals(GS.PLAY, g.state)
        assertEquals(3, g.lives)
    }

    @Test fun pauseFriertAllesEinUndTippenSetztFort() {
        val g = started(); g.run(3f)
        g.pause(); val t = g.t; g.run(5f)
        assertEquals(t, g.t, 0f)
        g.press(Btn.TAP); g.frame(0.016f)
        assertEquals(GS.PLAY, g.state)
        assertTrue(g.t > t)
    }

    @Test fun fingerSteuertRelativUndDashSpringtNichtZurueck() {
        val g = started(god = true); g.run(0.5f)
        g.beginSteer(); g.steer(100f, 0f); g.run(1f)
        assertEquals(400f, g.player.x, 3f)
        assertTrue("Autofeuer beim Ziehen", g.shots > 0)
        g.steer(-60f, 0f); g.run(0.05f)
        g.press(Btn.DASH); g.run(0.3f)
        val x = g.player.x
        assertTrue("Dash nach links: $x", x < 260)
        g.run(1f); assertEquals(x, g.player.x, 25f)
    }

    @Test fun bombeLoeschtGeschosseUndIstBegrenzt() {
        val g = started(god = true)
        g.addEBullet(300f, 100f, 0f, 1f); g.press(Btn.BOMB); g.frame(0.01f)
        assertTrue(g.eBullets.isEmpty()); assertEquals(0, g.player.bombs)
        g.addEBullet(300f, 100f, 0f, 1f); g.press(Btn.BOMB); g.frame(0.01f)
        assertEquals(1, g.eBullets.size)
    }

    @Test fun zahlenformat() {
        assertEquals("0", fmt(0)); assertEquals("999", fmt(999)); assertEquals("1’234’567", fmt(1234567))
    }

    // --- Layout -----------------------------------------------------------------------

    private fun check(name: String, w: Float, h: Float, dp: Float, mode: Mode, top: Float = 0f, hinge: Box? = null) {
        val l = ScreenLayout(w, h, dp, Box(0f, top, w, h), hinge)
        assertEquals(name, mode, l.mode)
        val fx1 = l.ox + W * l.scale; val fy1 = l.oy + H * l.scale
        assertTrue("$name Feld im Bild", l.ox >= -1 && l.oy >= top - 1 && fx1 <= w + 1 && fy1 <= h + 1)
        if (hinge != null) assertTrue("$name Feld über Scharnier", fy1 <= hinge.t + 1)
        for ((i, c) in l.controls.withIndex()) {
            assertTrue("$name ${c.id} im Bild", c.x - c.r >= 0 && c.x + c.r <= w && c.y - c.r >= top && c.y + c.r <= h)
            assertTrue("$name ${c.id} mind. 48 dp", c.r * 2 >= 48 * dp - 1)
            val nx = clamp(c.x, l.ox, fx1); val ny = clamp(c.y, l.oy, fy1)
            assertTrue("$name ${c.id} verdeckt das Feld", d2(c.x, c.y, nx, ny) >= (c.r - 1) * (c.r - 1))
            if (hinge != null) assertTrue("$name ${c.id} unter Scharnier", c.y - c.r >= hinge.b)
            for (o in l.controls.drop(i + 1)) assertTrue("$name ${c.id}/${o.id} überlappen", d2(c.x, c.y, o.x, o.y) > (c.r + o.r) * (c.r + o.r))
        }
    }

    @Test fun layoutFuerFaltgeraete() {
        for (dp in listOf(2.25f, 2.625f, 3f)) {
            check("aussen 21:9 @$dp", 1080f, 2520f, dp, Mode.TALL, top = 90f)
            check("aussen schmal @$dp", 968f, 2376f, dp, Mode.TALL, top = 90f)
            check("aussen quer @$dp", 2520f, 1080f, dp, Mode.SIDE)
            check("innen quer @$dp", 2184f, 1968f, dp, Mode.SIDE)
            check("halb geklappt @$dp", 2184f, 1968f, dp, Mode.TABLETOP, hinge = Box(0f, 984f, 2184f, 984f))
        }
        check("innen hoch", 1968f, 2184f, 2.25f, Mode.SIDE)
        check("innen hoch, grosse Anzeige", 1968f, 2184f, 3f, Mode.TALL)
        check("innen hoch, altes Format", 1812f, 2176f, 2.625f, Mode.TALL)
    }

    // --- Synthesizer ------------------------------------------------------------------------

    @Test fun jederKlangIstHoerbarUndUebersteuertNicht() {
        val buf = FloatArray(240)
        for (snd in Snd.entries) {
            val s = Synth(48000); s.play(snd)
            var peak = 0f
            repeat(600) { s.render(buf, 240); for (v in buf) { assertTrue("$snd", v.isFinite()); peak = maxOf(peak, abs(v)) } }
            assertTrue("$snd Pegel $peak", peak > 0.01f && peak < 0.9f)
            assertTrue("$snd klingt aus", buf.all { abs(it) < 0.001f })
        }
    }

    @Test fun musikLaeuftStopptUndStummschaltung() {
        val buf = FloatArray(240); val s = Synth(48000)
        fun peak(n: Int): Float { var p = 0f; repeat(n) { s.render(buf, 240); for (v in buf) p = maxOf(p, abs(v)) }; return p }
        s.startMusic(); assertTrue(peak(400) > 0.05f)
        s.setBossMode(true); assertTrue(peak(400) > 0.05f)
        s.toggleMute(); peak(100); assertTrue(peak(200) < 0.001f); assertTrue(s.muted)
        s.toggleMute(); assertFalse(s.muted); peak(50)
        s.stopMusic(); peak(400); assertTrue(peak(50) < 0.001f)
    }
}
