package ch.pvcomp.novaswarm

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/** Zeichnet den Spielzustand. Die logischen 600 × 800 werden über [ScreenLayout] abgebildet. */
class Renderer(private val bold: Typeface, private val black: Typeface) {
    private val s = Sprites()
    private val add = PorterDuffXfermode(PorterDuff.Mode.ADD)
    private val bmpP = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
    private val glowP = Paint(Paint.FILTER_BITMAP_FLAG).apply { xfermode = add }
    private val fillP = Paint(Paint.ANTI_ALIAS_FLAG)
    private val lineP = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE; strokeCap = Paint.Cap.ROUND }
    private val addLine = Paint(lineP).apply { xfermode = add }
    private val addFill = Paint(fillP).apply { xfermode = add }
    private val textP = Paint(Paint.ANTI_ALIAS_FLAG)
    private val hudGrad = Paint().apply {
        shader = LinearGradient(0f, 0f, 0f, 60f, withAlpha(Col.DEEP.argb, 0.85f), withAlpha(Col.DEEP.argb, 0f), Shader.TileMode.CLAMP)
    }
    private val rf = RectF()
    private val path = Path()

    // Sterne in normierten Koordinaten (0..1), damit sie das ganze Display füllen
    private class Star(var x: Float, var y: Float, val sp: Float, val sz: Float, var tw: Float, val layer: Int, val col: Col)
    private val stars = ArrayList<Star>()
    private var scroll = 0f

    init {
        listOf(Triple(110, 14f, 0.8f), Triple(70, 34f, 1.3f), Triple(34, 75f, 2f)).forEachIndexed { li, (n, sp, sz) ->
            repeat(n) {
                val c = rnd()
                stars += Star(rnd(), rnd(), sp * rand(0.8f, 1.2f), sz * rand(0.7f, 1.2f), rnd() * TAU, li,
                    if (c < 0.15f) Col.CYAN else if (c < 0.2f) Col.ORANGE else Col.WHITE)
            }
        }
    }

    // --- Grundfunktionen ---------------------------------------------------------

    private fun Canvas.spr(sp: Sprite, x: Float, y: Float, rot: Float = 0f, sc: Float = 1f, alpha: Float = 1f, p: Paint = bmpP) {
        p.alpha = (clamp(alpha, 0f, 1f) * 255).toInt()
        val hw = sp.w * sc / 2; val hh = sp.h * sc / 2
        rf.set(x - hw, y - hh, x + hw, y + hh)
        if (rot != 0f) { save(); rotate(rot * 180 / PIF, x, y) }
        drawBitmap(sp.bmp, null, rf, p)
        if (rot != 0f) restore()
    }

    private fun Canvas.dot(c: Col, x: Float, y: Float, r: Float, alpha: Float = 1f) {
        glowP.alpha = (clamp(alpha, 0f, 1f) * 255).toInt()
        rf.set(x - r, y - r, x + r, y + r)
        drawBitmap(s.dots.getValue(c), null, rf, glowP)
    }

    private fun Canvas.box(l: Float, t: Float, w: Float, h: Float, argb: Int) { fillP.color = argb; drawRect(l, t, l + w, t + h, fillP) }

    private fun pen(p: Paint, c: Col, w: Float, a: Float = 1f): Paint { p.color = withAlpha(c.argb, a); p.strokeWidth = w; return p }

    private fun Canvas.txt(
        t: String, x: Float, y: Float, size: Float, col: Col = Col.WHITE, align: Paint.Align = CENTER,
        heavy: Boolean = true, glow: Float = 0f, alpha: Float = 1f,
    ) {
        textP.typeface = if (heavy) black else bold
        textP.textSize = size; textP.textAlign = align; textP.color = withAlpha(col.argb, alpha)
        if (glow > 0) textP.setShadowLayer(glow / 2, 0f, 0f, withAlpha(col.argb, alpha)) else textP.clearShadowLayer()
        drawText(t, x, y + size * 0.355f, textP) // vertikal auf Versalhöhe zentriert
    }

    // --- Gesamtbild -----------------------------------------------------------------

    fun draw(c: Canvas, g: Game, l: ScreenLayout, dt: Float, muted: Boolean, touchUi: Boolean) {
        background(c, g, l, if (g.state == GS.PAUSED) 0f else dt)
        c.save()
        c.translate(l.ox, l.oy); c.scale(l.scale, l.scale)
        c.save()
        c.clipRect(0f, 0f, W, H)
        c.save()
        if (g.shake > 0) c.translate(rand(-g.shake, g.shake) * 0.5f, rand(-g.shake, g.shake) * 0.5f)
        if (g.state != GS.TITLE) {
            c.hazards(g)
            for (u in g.powerups) {
                c.dot(u.type.col, u.x, u.y, 26f, 0.5f + 0.2f * sin(u.t * 6))
                c.spr(s.powerups.getValue(u.type), u.x, u.y, u.t * 1.5f)
                c.txt(u.type.label, u.x, u.y, 14f)
            }
            for (e in g.enemies) c.enemy(e)
            g.boss?.let { if (!it.dead) c.boss(it, g) }
            c.bullets(g)
            if (g.player.alive) c.player(g)
        }
        c.effects(g.fx)
        for (p in g.popups) c.txt(p.text, p.x, p.y - p.t * 34, p.size, p.col, glow = 6f, alpha = 1.2f - p.t)
        c.restore()
        if (g.flash > 0) c.box(0f, 0f, W, H, withAlpha(Color.WHITE, min(g.flash, 0.6f)))
        when (g.state) {
            GS.TITLE -> c.title(g)
            else -> {
                c.hud(g)
                c.banner(g)
                if (g.state == GS.PAUSED) {
                    c.box(0f, 0f, W, H, withAlpha(Col.DEEP.argb, 0.6f))
                    c.txt("PAUSE", W / 2, H / 2 - 10, 44f, glow = 14f)
                    c.txt("TIPPEN ZUM FORTSETZEN", W / 2, H / 2 + 34, 14f, Col.CYAN, heavy = false)
                }
                if (g.state == GS.OVER) c.over(g)
            }
        }
        c.restore()
        // feine Feldbegrenzung
        pen(lineP, Col.CYAN, 1f, 0.22f)
        if (l.mode == Mode.SIDE) { c.drawLine(0f, 0f, 0f, H, lineP); c.drawLine(W, 0f, W, H, lineP) } else c.drawLine(0f, H, W, H, lineP)
        c.restore()
        if (touchUi) controls(c, g, l, muted)
    }

    private fun background(c: Canvas, g: Game, l: ScreenLayout, dt: Float) {
        val vw = l.w / l.scale; val vh = l.h / l.scale
        val k = vw / W
        scroll = (scroll + dt * 9 * (1 + g.warp * 6)) % (Sprites.NEBULA_H * k)
        c.save(); c.scale(l.scale, l.scale)
        bmpP.alpha = 255
        var y = scroll - Sprites.NEBULA_H * k
        while (y < vh) {
            rf.set(0f, y, vw, y + Sprites.NEBULA_H * k + 0.5f)
            c.drawBitmap(s.nebula, null, rf, bmpP)
            y += Sprites.NEBULA_H * k
        }
        val mul = 1 + g.warp * 16
        for (st in stars) {
            st.y += st.sp * mul * dt / vh; st.tw += dt * 3
            if (st.y > 1.03f) { st.y -= 1.06f; st.x = rnd() }
            val a = 0.45f + 0.4f * sin(st.tw) * (if (st.layer == 0) 1f else 0.4f) + st.layer * 0.15f
            val len = if (g.warp > 0.05f) st.sp * g.warp * 0.25f * (1 + st.layer) else 0f
            c.box(st.x * vw, st.y * vh - len, st.sz, len + st.sz, withAlpha(st.col.argb, clamp(a, 0.1f, 1f)))
        }
        bmpP.alpha = 255
        rf.set(0f, 0f, vw, vh)
        c.drawBitmap(s.vignette, null, rf, bmpP)
        c.restore()
    }

    // --- Figuren -----------------------------------------------------------------------

    private fun Canvas.enemy(e: Enemy) {
        if (e.elite) dot(Col.CYAN, e.x, e.y, e.r * 2.2f, 0.35f + 0.15f * sin(e.anim * 6))
        if (e.loot.isNotEmpty()) dot(Col.ORANGE, e.x, e.y, e.r * 2.6f, 0.5f + 0.3f * sin(e.anim * 10))
        spr((if (e.flash > 0) s.enemiesFlash else s.enemies).getValue(e.type)[animFrame(e.anim)], e.x, e.y, e.heading + PIF / 2)
    }

    private fun Canvas.boss(b: Boss, g: Game) {
        save()
        if (b.dying > 0) translate(rand(-3f, 3f), 0f)
        spr(s.boss, b.x, b.y)
        for (tu in b.turrets) {
            val x = b.x + tu.dx; val y = b.y + tu.dy
            if (tu.hp <= 0f) { fillP.color = withAlpha(Col.SLATE_DARK.argb, 0.6f); drawCircle(x, y, 10f, fillP) }
            else spr(if (tu.flash > 0) s.turretFlash else s.turret, x, y, atan2(g.player.y - y, g.player.x - x) - PIF / 2)
        }
        val shielded = b.turretsAlive > 0
        val r = (if (shielded) 26 else 32) * (0.7f + 0.3f * sin(b.t * 6)) + (if (b.flash > 0) 8 else 0)
        dot(if (shielded) Col.CYAN else Col.ORANGE, b.x, b.y + 4, r)
        if (shielded) drawCircle(b.x, b.y + 4, 30f, pen(addLine, Col.CYAN, 2f, 0.45f))
        restore()
    }

    private fun Canvas.player(g: Game) {
        val p = g.player
        for (gh in p.ghosts) spr(s.player, gh.x, gh.y, gh.tilt * 0.6f, alpha = gh.life * 0.8f)
        // Triebwerksflamme
        val fl = 10 + sin(g.t * 40) * 3 + (if (p.vy < -50) 8 else 0)
        dot(Col.ORANGE, p.x, p.y + 18, 9f)
        glowP.alpha = 217
        rf.set(p.x - 5, p.y + 12, p.x + 5, p.y + 12 + fl * 2)
        drawBitmap(s.boltOrange.bmp, null, rf, glowP)
        val blink = p.inv > 0 && (g.t * 18).toInt() % 2 == 0
        spr(s.player, p.x, p.y, p.tilt * 0.6f, alpha = if (blink) 0.35f else 1f)
        dot(Col.WHITE, p.x, p.y + 2, 4f) // Trefferzone sichtbar machen
        for (i in 0 until p.drones) spr(s.drone, p.dx[i], p.dy[i], sin(g.t * 3 + i) * 0.15f)
        if (p.shield) spr(s.shield, p.x, p.y, alpha = 0.65f + 0.25f * sin(g.t * 8), p = glowP)
        if (p.jam > 0) txt("GESTÖRT", p.x, p.y + 38, 11f, Col.ORANGE, alpha = 0.6f + 0.4f * sin(g.t * 20))
    }

    private fun Canvas.bullets(g: Game) {
        val bolt = if (g.odT > 0) s.boltOrange else s.boltCyan
        for (b in g.pBullets) spr(bolt, b.x, b.y, b.ang, if (b.small) 0.7f else 1f, p = glowP)
        for (b in g.eBullets) when (b.kind) {
            BK.MINE -> {
                val blink = sin(g.t * (if (b.fuse - b.t < 0.5f) 50 else 10)) > 0
                dot(if (blink) Col.ORANGE else Col.TAUPE, b.x, b.y, 14f)
                drawCircle(b.x, b.y, 7 + sin(g.t * 12) * 1.5f, pen(addLine, Col.ORANGE, 1.5f))
            }
            BK.RING -> { dot(Col.CYAN, b.x, b.y, 10f); dot(Col.WHITE, b.x, b.y, 4f) }
            BK.ORB -> { dot(Col.ORANGE, b.x, b.y, 11f); dot(Col.WHITE, b.x, b.y, 4f) }
        }
    }

    private fun Canvas.effects(fx: Fx) {
        for (p in fx.parts) { val k = clamp(p.life / p.max, 0f, 1f); dot(p.col, p.x, p.y, p.size * (0.5f + k) * 2, k) }
        for (p in fx.sparks) drawLine(p.x, p.y, p.x - p.vx * 0.04f, p.y - p.vy * 0.04f, pen(addLine, p.col, 1.6f, p.life / p.max))
        for (r in fx.rings) {
            val k = 1 - r.life / r.max
            drawCircle(r.x, r.y, r.r * (0.2f + k * 0.8f), pen(addLine, r.col, r.w * (1 - k) + 0.5f, (1 - k) * 0.9f))
        }
    }

    private fun Canvas.hazards(g: Game) {
        for (h in g.hazards) {
            if (!h.placed) continue
            when (h.kind) {
                HK.BEAM -> if (h.t < h.charge) {
                    val k = h.t / h.charge
                    pen(addLine, Col.ORANGE, 1 + k * 1.5f, 0.25f + 0.6f * k * (0.6f + 0.4f * sin(g.t * 40)))
                    addLine.pathEffect = DashPathEffect(floatArrayOf(10f, 8f), (-g.t * 120) % 18)
                    drawLine(h.x, h.y, h.x, H, addLine); addLine.pathEffect = null
                    dot(Col.ORANGE, h.x, h.y, 6 + k * 14)
                } else {
                    val fade = clamp((h.dur - h.t) / 0.15f, 0f, 1f)
                    val wob = 1 + 0.15f * sin(g.t * 60)
                    addFill.color = withAlpha(Col.CYAN.argb, 0.35f * fade); drawRect(h.x - 16 * wob, h.y, h.x + 16 * wob, H, addFill)
                    addFill.color = withAlpha(Col.WHITE.argb, 0.9f * fade); drawRect(h.x - 4 * wob, h.y, h.x + 4 * wob, H, addFill)
                    dot(Col.CYAN, h.x, h.y, 26f, fade)
                }
                HK.TETHER -> {
                    val on = h.t > 0.45f
                    val fade = clamp((h.dur - h.t) / 0.25f, 0f, 1f) * clamp(h.t / 0.45f, 0f, 1f)
                    val half = 10 + (H - h.y) * 0.17f
                    addFill.color = Color.WHITE
                    addFill.shader = LinearGradient(0f, h.y, 0f, H, withAlpha(Col.TEAL.argb, (if (on) 0.45f else 0.15f) * fade), withAlpha(Col.TEAL.argb, 0f), Shader.TileMode.CLAMP)
                    path.rewind(); path.moveTo(h.x - 10, h.y); path.lineTo(h.x + 10, h.y); path.lineTo(h.x + half, H); path.lineTo(h.x - half, H); path.close()
                    drawPath(path, addFill); addFill.shader = null
                    if (on) for (i in 0..5) {
                        val dy = (g.t * 160 + i * 90) % (H - h.y)
                        val w = 10 + dy * 0.17f; val hh = 4 + dy * 0.02f
                        drawOval(h.x - w, h.y + dy - hh, h.x + w, h.y + dy + hh, pen(addLine, if (i % 2 == 1) Col.ORANGE else Col.CYAN, 2f, fade * 0.7f * (1 - dy / (H - h.y))))
                    }
                }
                HK.SWEEP -> {
                    val ex = h.x + cos(h.a) * 1100; val ey = h.y + sin(h.a) * 1100
                    if (h.t < h.charge) {
                        pen(addLine, Col.ORANGE, 2f, 0.3f + 0.5f * abs(sin(g.t * 20)))
                        addLine.pathEffect = DashPathEffect(floatArrayOf(12f, 8f), 0f)
                        drawLine(h.x, h.y, ex, ey, addLine); addLine.pathEffect = null
                    } else {
                        drawLine(h.x, h.y, ex, ey, pen(addLine, Col.CYAN, 30f, 0.35f))
                        drawLine(h.x, h.y, ex, ey, pen(addLine, Col.WHITE, 7f, 0.95f))
                        dot(Col.CYAN, h.x, h.y, 34f)
                    }
                }
            }
        }
    }

    // --- HUD und Bildschirme ---------------------------------------------------------------

    private fun Canvas.hud(g: Game) {
        val p = g.player
        drawRect(0f, 0f, W, 60f, hudGrad)
        txt("PUNKTE", 16f, 14f, 11f, Col.CYAN, LEFT, false)
        txt(fmt(g.score), 16f, 32f, 20f, align = LEFT)
        txt("REKORD", W / 2, 14f, 11f, Col.CYAN, heavy = false)
        txt(fmt(max(g.hi, g.score)), W / 2, 32f, 16f, Col.ORANGE)
        txt("WELLE", W - 16, 14f, 11f, Col.CYAN, RIGHT, false)
        txt(g.wave.toString(), W - 16, 32f, 20f, align = RIGHT)
        if (g.chain >= 5) txt("x${g.multiplier()}  KETTE ${g.chain}", 16f, 54f, 12f, Col.ORANGE, LEFT, glow = 8f, alpha = g.chainT)
        val b = g.boss
        if (b != null && !b.dead) {
            val bw = 360f; val bx = (W - bw) / 2
            txt("KOLOSS", W / 2, 52f, 10f, Col.ORANGE)
            box(bx, 60f, bw, 6f, withAlpha(Col.SLATE.argb, 0.9f))
            box(bx, 60f, bw * b.hp / b.maxHp, 6f, (if (b.turretsAlive > 0) Col.CYAN else Col.ORANGE).argb)
        }
        val y = H - 22
        for (i in 0 until min(g.lives, 7)) spr(s.player, 22f + i * 24, y, sc = 0.5f)
        val x = 30f + min(g.lives, 7) * 24
        for (i in 0 until p.bombs) {
            fillP.color = Col.SLATE.argb; drawCircle(x + i * 18, y, 6f, fillP)
            drawCircle(x + i * 18, y, 6f, pen(lineP, Col.TAUPE, 2f))
            txt("B", x + i * 18, y, 8f)
        }
        txt("WAFFE", W - 160, y - 8, 10f, Col.CYAN, LEFT, false)
        for (i in 0..4) box(W - 160 + i * 9, y, 7f, 6f, if (i < p.weapon) Col.ORANGE.argb else withAlpha(Col.SLATE.argb, 0.9f))
        val od = g.odT > 0
        txt("OVERDRIVE", W - 105, y - 8, 10f, if (od) Col.ORANGE else Col.CYAN, LEFT, false)
        box(W - 105, y, 90f, 6f, withAlpha(Col.SLATE.argb, 0.9f))
        box(W - 105, y, 90 * g.od, 6f, (if (od && sin(g.t * 20) <= 0) Col.WHITE else Col.ORANGE).argb)
        g.ticker?.let { txt(it.text, W / 2, if (b != null) 92f else 78f, 15f, Col.ORANGE, glow = 10f, alpha = it.t * 2) }
    }

    private fun Canvas.banner(g: Game) {
        val bn = g.banner ?: return
        val k = clamp(if (bn.t < 0.3f) bn.t / 0.3f else if (bn.t > bn.dur - 0.4f) (bn.dur - bn.t) / 0.4f else 1f, 0f, 1f)
        val y = H * 0.42f
        box(0f, y - 46, W, 92f, withAlpha(Col.DEEP.argb, 0.55f * k))
        val o = withAlpha(Col.ORANGE.argb, k)
        box(0f, y - 46, W * k, 2f, o); box(W * (1 - k), y + 44, W * k, 2f, o)
        txt(bn.title, W / 2 + (1 - k) * 40, y - 10, 38f, glow = 16f, alpha = k)
        txt(bn.sub, W / 2, y + 26, 15f, Col.CYAN, heavy = false, alpha = k)
    }

    private fun Canvas.title(g: Game) {
        val pulse = 0.85f + 0.15f * sin(g.t * 2)
        txt("NOVA", W / 2, 110f, 66f, glow = 20 * pulse)
        txt("SWARM", W / 2, 172f, 66f, Col.ORANGE, glow = 24 * pulse)
        box(W / 2 - 150, 212f, 300f, 2f, Col.CYAN.argb)
        txt("ARCADE-SHOOTER  ·  ADAPTIVE SCHWARM-KI", W / 2, 230f, 13f, Col.CYAN, heavy = false)
        EType.entries.forEachIndexed { i, t ->
            val x = 74f + (i % 2) * 262; val y = 292f + (i / 2) * 56
            spr(s.enemies.getValue(t)[animFrame(g.t)], x, y, PIF)
            txt(t.name, x + 32, y - 9, 15f, t.col.takeIf { it != Col.TEAL } ?: Col.CYAN, LEFT)
            txt(t.desc, x + 32, y + 10, 13f, align = LEFT, heavy = false, alpha = 0.8f)
        }
        val y = 520f
        box(50f, y, W - 100, 132f, withAlpha(Col.SLATE.argb, 0.55f))
        drawRect(50f, y, W - 50, y + 132, pen(lineP, Col.CYAN, 1f, 0.4f))
        HELP.forEachIndexed { i, (a, b) ->
            txt(a, 70f, y + 24 + i * 28, 14f, Col.ORANGE, LEFT)
            txt(b, 200f, y + 24 + i * 28, 14f, align = LEFT, heavy = false)
        }
        if ((g.t * 2).toInt() % 2 == 0) txt("TIPPEN ZUM START", W / 2, 700f, 22f, glow = 12f)
        txt("REKORD  ${fmt(g.hi)}", W / 2, 746f, 15f, Col.CYAN)
    }

    private fun Canvas.over(g: Game) {
        box(0f, 0f, W, H, withAlpha(Col.DEEP.argb, 0.7f))
        txt("SPIEL VORBEI", W / 2, 250f, 48f, Col.ORANGE, glow = 20f)
        txt(fmt(g.score), W / 2, 330f, 40f, glow = 10f)
        if (g.newHi && (g.t * 3).toInt() % 2 == 0) txt("NEUER REKORD!", W / 2, 378f, 20f, Col.CYAN, glow = 10f)
        val acc = if (g.shots > 0) g.hits * 100 / g.shots else 0
        listOf("ERREICHTE WELLE" to "${g.wave}", "ABSCHÜSSE" to "${g.kills}", "TREFFERQUOTE" to "$acc%").forEachIndexed { i, (a, v) ->
            txt(a, W / 2 - 130, 430f + i * 32, 16f, Col.CYAN, LEFT, false)
            txt(v, W / 2 + 130, 430f + i * 32, 16f, align = RIGHT)
        }
        if (g.overT > 1.2f && (g.t * 2).toInt() % 2 == 0) txt("TIPPEN FÜR NEUSTART", W / 2, 600f, 22f, glow = 12f)
    }

    // --- Bedienelemente (Pixelkoordinaten) ------------------------------------------------------

    private fun controls(c: Canvas, g: Game, l: ScreenLayout, muted: Boolean) {
        val dp = l.dp
        val playing = g.state == GS.PLAY
        val p = g.player
        for (b in l.controls) {
            if (b.id != CtlId.PAUSE && !playing) continue
            val on = when (b.id) {
                CtlId.DASH -> p.dashCd <= 0f
                CtlId.BOMB -> p.bombs > 0
                CtlId.PAUSE -> playing || !muted
            }
            val col = if (!on) Col.TAUPE else if (b.id == CtlId.BOMB) Col.ORANGE else Col.CYAN
            fillP.color = withAlpha(Col.NAVY_DARK.argb, 0.6f); c.drawCircle(b.x, b.y, b.r, fillP)
            c.drawCircle(b.x, b.y, b.r, pen(lineP, col, 2 * dp, if (on) 0.9f else 0.45f))
            when (b.id) {
                CtlId.DASH -> {
                    if (!on) {
                        rf.set(b.x - b.r, b.y - b.r, b.x + b.r, b.y + b.r)
                        c.drawArc(rf, -90f, 360 * (1 - p.dashCd / 0.9f), false, pen(lineP, Col.CYAN, 3 * dp))
                    }
                    c.txt("DASH", b.x, b.y, b.r * 0.42f, col)
                }
                CtlId.BOMB -> {
                    c.txt("NOVA", b.x, b.y - b.r * 0.12f, b.r * 0.42f, col)
                    for (i in 0..2) {
                        fillP.color = if (i < p.bombs) Col.ORANGE.argb else withAlpha(Col.TAUPE.argb, 0.4f)
                        c.drawCircle(b.x + (i - 1) * b.r * 0.32f, b.y + b.r * 0.42f, b.r * 0.1f, fillP)
                    }
                }
                CtlId.PAUSE -> if (playing) {
                    val w = b.r * 0.2f; val h = b.r * 0.8f
                    c.box(b.x - w * 1.6f, b.y - h / 2, w, h, col.argb); c.box(b.x + w * 0.6f, b.y - h / 2, w, h, col.argb)
                } else speaker(c, b, col, muted, dp)
            }
        }
    }

    private fun speaker(c: Canvas, b: Ctl, col: Col, muted: Boolean, dp: Float) {
        val u = b.r * 0.12f
        val x = b.x - u; val y = b.y
        path.rewind()
        path.moveTo(x - 3 * u, y - 1.3f * u); path.lineTo(x - 1.4f * u, y - 1.3f * u); path.lineTo(x + 0.6f * u, y - 3 * u)
        path.lineTo(x + 0.6f * u, y + 3 * u); path.lineTo(x - 1.4f * u, y + 1.3f * u); path.lineTo(x - 3 * u, y + 1.3f * u); path.close()
        fillP.color = col.argb; c.drawPath(path, fillP)
        pen(lineP, col, 2 * dp)
        if (muted) c.drawLine(b.x - 4 * u, b.y + 4 * u, b.x + 4 * u, b.y - 4 * u, lineP)
        else for (r in floatArrayOf(2.2f, 3.8f)) { rf.set(x - r * u + u, y - r * u, x + r * u + u, y + r * u); c.drawArc(rf, -45f, 90f, false, lineP) }
    }

    private companion object {
        val LEFT = Paint.Align.LEFT
        val RIGHT = Paint.Align.RIGHT
        val CENTER = Paint.Align.CENTER
        val HELP = listOf(
            "ZIEHEN" to "Schiff steuern, feuert automatisch",
            "DASH" to "Knopf oder Doppeltipp, kurz unverwundbar",
            "NOVA" to "Bombe: löscht Geschosse, trifft alle",
            "FALTEN" to "Pausiert und passt das Layout an",
        )
    }
}
