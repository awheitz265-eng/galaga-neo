package ch.pvcomp.novaswarm

import kotlin.math.min

class Box(val l: Float, val t: Float, val r: Float, val b: Float) {
    val w get() = r - l
    val h get() = b - t
}

enum class Mode {
    /** Schmal und hoch (Aussendisplay): Spielfeld oben, Daumenzone darunter. */
    TALL,
    /** Breit oder fast quadratisch (aufgeklappt): Spielfeld mittig, Knöpfe an beiden Rändern. */
    SIDE,
    /** Halb geklappt auf dem Tisch: Spielfeld über dem Scharnier, Steuerung darunter. */
    TABLETOP,
}

enum class CtlId { DASH, BOMB, PAUSE }
class Ctl(val id: CtlId, val x: Float, val y: Float, val r: Float) {
    fun hit(px: Float, py: Float) = d2(px, py, x, y) < r * r * 1.5f
}

/**
 * Berechnet aus der Fenstergrösse die Lage von Spielfeld und Bedienelementen (alles in Pixeln).
 * Das Spielfeld bleibt immer 600 × 800, damit Rekorde auf beiden Displays vergleichbar sind.
 */
class ScreenLayout(val w: Float, val h: Float, val dp: Float, safe: Box, hinge: Box? = null) {
    val mode: Mode
    val scale: Float
    val ox: Float
    val oy: Float
    val controls: List<Ctl>

    init {
        val side = (safe.w - safe.h * W / H) / 2
        val big = 38 * dp
        val small = 24 * dp
        val pad = 12 * dp
        // Nur nutzen, wenn oberhalb und unterhalb des Scharniers genug Platz ist
        val fold = hinge?.takeIf { it.t - safe.t > 200 * dp && safe.b - it.b > 120 * dp }
        if (fold == null && side >= 64 * dp) {
            mode = Mode.SIDE
            scale = safe.h / H
            ox = safe.l + side; oy = safe.t
            val r = min(big, side / 2 - 4 * dp)
            val inset = min(side / 2, r + 28 * dp)
            val y = min(safe.t + safe.h * 0.62f, safe.b - 3 * r - 36 * dp)
            controls = listOf(safe.l + inset, safe.r - inset).flatMap { x ->
                listOf(Ctl(CtlId.BOMB, x, y, r), Ctl(CtlId.DASH, x, y + 2 * r + 24 * dp, r))
            } + Ctl(CtlId.PAUSE, safe.r - inset, safe.t + small + pad, small)
        } else {
            val fieldH: Float
            val zone: Box
            if (fold != null) {
                mode = Mode.TABLETOP
                fieldH = min(safe.w * H / W, fold.t - safe.t)
                zone = Box(safe.l, fold.b, safe.r, safe.b)
            } else {
                mode = Mode.TALL
                fieldH = min(safe.w * H / W, safe.h - 100 * dp)
                zone = Box(safe.l, safe.t + fieldH, safe.r, safe.b)
            }
            scale = fieldH / H
            ox = safe.l + (safe.w - W * scale) / 2; oy = safe.t
            val x = big + 20 * dp
            val y = zone.t + zone.h / 2
            controls = listOf(
                Ctl(CtlId.DASH, zone.l + x, y, big), Ctl(CtlId.BOMB, zone.r - x, y, big),
                Ctl(CtlId.PAUSE, zone.l + zone.w / 2, zone.b - small - pad, small),
            )
        }
    }
}
