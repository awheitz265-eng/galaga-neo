package ch.pvcomp.novaswarm

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffColorFilter
import android.graphics.RadialGradient
import android.graphics.Shader
import kotlin.math.cos
import kotlin.math.sin

class Sprite(val bmp: Bitmap, val w: Float, val h: Float = w)

/** Einmalig vorgerenderte Grafiken mit Glow. Alle Figuren schauen nach oben (-y). */
class Sprites {
    val player = sprite(56f) { drawPlayer() }
    val drone = sprite(64f) {
        poly(0f, -9f, 6f, 4f, 0f, 1f, -6f, 4f); neon(Col.NAVY_DARK.argb, Col.CYAN, 8f, 1.5f)
        circle(0f, -1f, 2f); fill(Col.ORANGE.argb)
    }
    val enemies: Map<EType, List<Sprite>> = EType.entries.associateWith { t -> List(2) { f -> sprite(64f) { drawEnemy(t, f == 1) } } }
    val enemiesFlash = enemies.mapValues { (_, v) -> v.map(::white) }
    val turret = sprite(64f) {
        circle(0f, 0f, 14f); neon(Col.SLATE.argb, Col.TAUPE, 10f, 2f)
        rect(-3f, 4f, 3f, 18f); fill(Col.NAVY_DARK.argb); stroke(Col.ORANGE, 1.5f)
        circle(0f, 0f, 5f); fill(Col.ORANGE.argb)
    }
    val turretFlash = white(turret)
    val boss = sprite(260f) { drawBoss() }
    val shield = sprite(80f) { circle(0f, 0f, 27f); stroke(Col.CYAN, 2f, 12f) }
    val powerups = PUp.entries.associateWith { u ->
        sprite(48f) {
            ngon(6, 13f, 0f)
            fill(withAlpha(Col.SLATE_DARK.argb, 0.85f)); stroke(u.col, 2f, 10f)
        }
    }
    val dots = Col.entries.associateWith { dot(it) }
    val boltCyan = bolt(Col.CYAN)
    val boltOrange = bolt(Col.ORANGE)
    val nebula = makeNebula()
    val vignette = makeVignette()

    /** Kleine Zeichenhilfe um Canvas/Path/Paint. */
    private class Pen(val c: Canvas) {
        val path = Path()
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { strokeJoin = Paint.Join.ROUND; strokeCap = Paint.Cap.ROUND }

        fun poly(vararg v: Float) {
            path.rewind(); path.moveTo(v[0], v[1])
            for (i in 2 until v.size step 2) path.lineTo(v[i], v[i + 1])
            path.close()
        }
        fun lines(vararg v: Float) { // je 4 Werte eine Strecke
            path.rewind()
            for (i in v.indices step 4) { path.moveTo(v[i], v[i + 1]); path.lineTo(v[i + 2], v[i + 3]) }
        }
        fun circle(x: Float, y: Float, r: Float) { path.rewind(); path.addCircle(x, y, r, Path.Direction.CW) }
        fun oval(x: Float, y: Float, rx: Float, ry: Float) { path.rewind(); path.addOval(x - rx, y - ry, x + rx, y + ry, Path.Direction.CW) }
        fun rect(l: Float, t: Float, r: Float, b: Float) { path.rewind(); path.addRect(l, t, r, b, Path.Direction.CW) }
        fun ngon(n: Int, r: Float, off: Float) = poly(*FloatArray(n * 2) { i ->
            val a = (i / 2) / n.toFloat() * TAU + off
            r * (if (i % 2 == 0) cos(a) else sin(a))
        })

        private fun glow(col: Col?, blur: Float) { if (col != null && blur > 0) p.setShadowLayer(blur / 2, 0f, 0f, col.argb) else p.clearShadowLayer() }
        fun fill(argb: Int, glow: Col? = null, blur: Float = 0f, shader: Shader? = null) {
            p.style = Paint.Style.FILL; p.color = argb; p.shader = shader; glow(glow, blur)
            c.drawPath(path, p); p.shader = null
        }
        fun stroke(col: Col, w: Float, blur: Float = 0f, alpha: Float = 1f) {
            p.style = Paint.Style.STROKE; p.strokeWidth = w; p.color = withAlpha(col.argb, alpha); glow(col, blur)
            c.drawPath(path, p)
        }
        fun neon(fill: Int?, col: Col, blur: Float, w: Float) { if (fill != null) fill(fill, col, blur); stroke(col, w, blur) }
    }

    private fun sprite(size: Float, draw: Pen.() -> Unit): Sprite {
        val b = Bitmap.createBitmap((size * RES).toInt(), (size * RES).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.scale(RES, RES); c.translate(size / 2, size / 2)
        Pen(c).draw()
        return Sprite(b, size)
    }

    private fun white(s: Sprite): Sprite {
        val b = Bitmap.createBitmap(s.bmp.width, s.bmp.height, Bitmap.Config.ARGB_8888)
        Canvas(b).drawBitmap(s.bmp, 0f, 0f, Paint().apply { colorFilter = PorterDuffColorFilter(0xE6FFFFFF.toInt(), PorterDuff.Mode.SRC_ATOP) })
        return Sprite(b, s.w)
    }

    private fun Pen.drawPlayer() {
        poly(0f, -21f, 5f, -9f, 7f, 1f, 19f, 10f, 19f, 15f, 7f, 12f, 4f, 17f, -4f, 17f, -7f, 12f, -19f, 15f, -19f, 10f, -7f, 1f, -5f, -9f)
        val gr = LinearGradient(0f, -21f, 0f, 17f, intArrayOf(Col.WHITE.argb, Col.ORANGE.argb, 0xFF6B3700.toInt()), floatArrayOf(0f, 0.35f, 1f), Shader.TileMode.CLAMP)
        fill(Color.WHITE, Col.ORANGE, 14f, gr); stroke(Col.WHITE, 1f, alpha = 0.7f)
        lines(9f, 6f, 17f, 11f, -9f, 6f, -17f, 11f); stroke(Col.CYAN, 2f, 8f)
        oval(0f, -5f, 2.6f, 6f); fill(Col.CYAN.argb, Col.CYAN, 8f)
    }

    private fun Pen.drawEnemy(t: EType, f: Boolean) {
        when (t) {
            EType.MITE -> {
                val s = if (f) 1f else 0.7f
                for (d in floatArrayOf(-1f, 1f)) {
                    poly(d * 5, -2f, d * (6 + 12 * s), -9f, d * (4 + 11 * s), 6f, d * 5, 5f)
                    neon(Col.NAVY_DARK.argb, Col.CYAN, 9f, 1.5f)
                }
                ngon(6, 8f, PIF / 6); neon(Col.SLATE.argb, Col.CYAN, 10f, 1.6f)
                circle(0f, 0f, 3f); fill(Col.ORANGE.argb, Col.ORANGE, 8f)
            }
            EType.DART -> {
                poly(0f, -17f, 11f, 11f, 0f, 4f, -11f, 11f); neon(0xFF2A1600.toInt(), Col.ORANGE, 12f, 1.8f)
                lines(0f, -10f, 0f, 1f); stroke(Col.CYAN, 1.4f, 6f)
                if (f) { circle(0f, 8f, 2.5f); fill(Col.WHITE.argb) }
            }
            EType.WEAVER -> {
                circle(0f, 0f, 9f); neon(Col.NAVY_DARK.argb, Col.TEAL, 10f, 2.5f)
                val a = if (f) 4f else -1f
                for (d in floatArrayOf(-1f, 1f)) {
                    path.rewind(); path.moveTo(d * 8, -3f)
                    path.quadTo(d * 20, -10 + a, d * 16, 9f); path.quadTo(d * 14, 2f, d * 8, 3f)
                    neon(Col.TEAL.argb, Col.CYAN, 10f, 1.3f)
                }
                circle(0f, 0f, 3.5f); fill(Col.CYAN.argb, Col.CYAN, 10f)
            }
            EType.GUARD -> {
                poly(-14f, -10f, 14f, -10f, 13f, 5f, 0f, 15f, -13f, 5f); neon(Col.SLATE.argb, Col.TAUPE, 10f, 2.2f)
                poly(-8f, -5f, 8f, -5f, 7f, 3f, 0f, 9f, -7f, 3f); neon(Col.NAVY_DARK.argb, Col.CYAN, 6f, 1.2f)
                rect(-2f, -3f, 2f, 3f); fill(if (f) Col.ORANGE.argb else Col.CYAN.argb)
            }
            EType.BOMBER -> {
                oval(0f, 0f, 16f, 9f); neon(Col.NAVY_DARK.argb, Col.TEAL, 10f, 2f)
                for (d in floatArrayOf(-1f, 1f)) { circle(d * 13, 5f, 4.5f); neon(0xFF3A1D00.toInt(), Col.ORANGE, 10f, 1.5f) }
                lines(-8f, -2f, 8f, -2f); stroke(if (f) Col.ORANGE else Col.CYAN, 2f)
            }
            EType.LANCER -> {
                poly(0f, -21f, 4f, -2f, 9f, 8f, 3f, 6f, 3f, 14f, -3f, 14f, -3f, 6f, -9f, 8f, -4f, -2f)
                neon(Col.NAVY_DARK.argb, Col.CYAN, 10f, 1.6f)
                circle(0f, -15f, if (f) 3.5f else 2.5f); fill(Col.ORANGE.argb, Col.ORANGE, 12f)
            }
            EType.WARDEN -> {
                poly(0f, -18f, 17f, 0f, 0f, 18f, -17f, 0f); neon(Col.SLATE_DARK.argb, Col.ORANGE, 12f, 2f)
                circle(0f, 0f, 8f); neon(null, Col.TEAL, 8f, 2.2f)
                val r = if (f) 13f else 11f
                for (i in 0..3) { val a = i / 4f * TAU + PIF / 4; circle(cos(a) * r, sin(a) * r, 2.2f); fill(Col.CYAN.argb) }
                circle(0f, 0f, 3f); fill(Col.WHITE.argb)
            }
            EType.COMMANDER -> {
                val k = if (f) 2f else 0f
                poly(-19f, 5f, -13 - k, -11f, -6f, -4f, 0f, -15f, 6f, -4f, 13 + k, -11f, 19f, 5f, 8f, 13f, -8f, 13f)
                neon(Col.NAVY.argb, Col.ORANGE, 12f, 2f)
                poly(-6f, 2f, 0f, -7f, 6f, 2f, 0f, 8f); neon(Col.SLATE_DARK.argb, Col.CYAN, 8f, 1.4f)
                circle(0f, 1f, 2.5f); fill(Col.WHITE.argb)
            }
        }
    }

    private fun Pen.drawBoss() {
        poly(0f, -48f, 30f, -40f, 58f, -20f, 108f, -6f, 120f, 14f, 92f, 22f, 60f, 18f, 40f, 40f, 14f, 50f,
            -14f, 50f, -40f, 40f, -60f, 18f, -92f, 22f, -120f, 14f, -108f, -6f, -58f, -20f, -30f, -40f)
        fill(Color.WHITE, Col.CYAN, 18f, LinearGradient(0f, -48f, 0f, 50f, Col.SLATE.argb, Col.NAVY_DARK.argb, Shader.TileMode.CLAMP))
        stroke(Col.CYAN, 2.2f, 18f)
        // Panzerplatten
        lines(-58f, -20f, -40f, 20f, -40f, 20f, 40f, 20f, 40f, 20f, 58f, -20f, -108f, -6f, -70f, 8f, 108f, -6f, 70f, 8f)
        stroke(Col.TEAL, 1.4f)
        lines(-118f, 12f, -94f, 18f, 118f, 12f, 94f, 18f, -14f, 46f, 14f, 46f); stroke(Col.ORANGE, 2.5f, 10f)
        // Kernfassung
        circle(0f, 4f, 22f); neon(Col.SLATE_DARK.argb, Col.TAUPE, 8f, 3f)
    }

    private fun dot(col: Col): Bitmap {
        val s = 64f
        val b = Bitmap.createBitmap(64, 64, Bitmap.Config.ARGB_8888)
        Canvas(b).drawPaint(Paint().apply {
            shader = RadialGradient(s / 2, s / 2, s / 2,
                intArrayOf(Color.WHITE, withAlpha(col.argb, 0.95f), withAlpha(col.argb, 0.35f), withAlpha(col.argb, 0f)),
                floatArrayOf(0f, 0.22f, 0.5f, 1f), Shader.TileMode.CLAMP)
        })
        return b
    }

    private fun bolt(col: Col): Sprite {
        val b = Bitmap.createBitmap((16 * RES).toInt(), (40 * RES).toInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(b); c.scale(RES, RES)
        Pen(c).apply { oval(8f, 20f, 3.4f, 14f); fill(col.argb, col, 8f); oval(8f, 18f, 1.4f, 9f); fill(Col.WHITE.argb) }
        return Sprite(b, 16f, 40f)
    }

    private fun makeNebula(): Bitmap {
        val b = Bitmap.createBitmap(W.toInt(), NEBULA_H, Bitmap.Config.ARGB_8888)
        val c = Canvas(b)
        c.drawColor(Col.DEEP.argb)
        val cols = listOf(Col.NAVY to 0.55f, Col.TEAL to 0.28f, Col.SLATE to 0.6f, Col.CYAN to 0.08f, Col.ORANGE to 0.06f, Col.NAVY to 0.4f)
        val p = Paint(Paint.DITHER_FLAG)
        for (i in 0 until 18) {
            val (col, a) = cols[i % cols.size]
            val x = rnd() * W; val y = rnd() * NEBULA_H; val r = rand(120f, 320f)
            for (o in -1..1) { // vertikal nahtlos kachelbar
                val cy = y + o * NEBULA_H
                p.shader = RadialGradient(x, cy, r, withAlpha(col.argb, a), withAlpha(col.argb, 0f), Shader.TileMode.CLAMP)
                c.drawCircle(x, cy, r, p)
            }
        }
        return b
    }

    private fun makeVignette(): Bitmap {
        val b = Bitmap.createBitmap(300, 400, Bitmap.Config.ARGB_8888)
        Canvas(b).drawPaint(Paint().apply {
            shader = RadialGradient(150f, 200f, 300f, intArrayOf(0, 0, 0xA6000000.toInt()), floatArrayOf(0f, 0.33f, 1f), Shader.TileMode.CLAMP)
        })
        return b
    }

    companion object {
        const val RES = 3f
        const val NEBULA_H = 1600
    }
}
