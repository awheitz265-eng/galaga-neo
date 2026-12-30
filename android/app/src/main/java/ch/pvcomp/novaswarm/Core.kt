package ch.pvcomp.novaswarm

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.sign
import kotlin.random.Random

// Grundlagen: Konstanten, Farbpalette (PVCOMP Corporate Design), Hilfsfunktionen.
// Diese Datei und die gesamte Spiellogik sind frei von Android-Abhängigkeiten.

/** Logische Spielfeldgrösse (3:4), identisch zur Browser-Version. */
const val W = 600f
const val H = 800f
const val PIF = PI.toFloat()
const val TAU = PIF * 2f

enum class Col(val argb: Int) {
    NAVY(0xFF005064.toInt()),
    ORANGE(0xFFF07C01.toInt()),
    SLATE(0xFF253C48.toInt()),
    TAUPE(0xFF918277.toInt()),
    TEAL(0xFF027987.toInt()),
    CYAN(0xFF46BDCF.toInt()),
    WHITE(0xFFEEF7F9.toInt()),

    // dunklere Abstufungen der Palette für Flächen
    NAVY_DARK(0xFF06303C.toInt()),
    SLATE_DARK(0xFF141F26.toInt()),
    DEEP(0xFF060F14.toInt()),
}

fun withAlpha(argb: Int, a: Float): Int =
    (argb and 0xFFFFFF) or ((clamp(a, 0f, 1f) * 255f + 0.5f).toInt() shl 24)

fun rnd(): Float = Random.nextFloat()
fun rand(a: Float, b: Float): Float = a + rnd() * (b - a)
fun clamp(v: Float, a: Float, b: Float): Float = if (v < a) a else if (v > b) b else v
fun lerp(a: Float, b: Float, t: Float): Float = a + (b - a) * t
fun d2(ax: Float, ay: Float, bx: Float, by: Float): Float { val dx = ax - bx; val dy = ay - by; return dx * dx + dy * dy }

private fun wrap(d: Float): Float { val m = d + PIF; return m - TAU * floor(m / TAU) - PIF }
fun rotToward(cur: Float, target: Float, step: Float): Float {
    val d = wrap(target - cur)
    return if (abs(d) <= step) target else cur + sign(d) * step
}
fun angDiff(a: Float, b: Float): Float = abs(wrap(b - a))

fun <T> weightedPick(items: List<Pair<T, Float>>): T? {
    var sum = 0f
    for (it in items) sum += maxOf(0f, it.second)
    if (sum <= 0f) return null
    var r = rnd() * sum
    for (it in items) {
        if (it.second <= 0f) continue
        r -= it.second
        if (r <= 0f) return it.first
    }
    return items.last { it.second > 0f }.first
}

/** Zahl mit Schweizer Tausendertrennzeichen. */
fun fmt(v: Int): String {
    val s = v.toString()
    val sb = StringBuilder()
    for (i in s.indices) {
        if (i > 0 && (s.length - i) % 3 == 0) sb.append('’')
        sb.append(s[i])
    }
    return sb.toString()
}

data class Pt(val x: Float, val y: Float)

enum class Snd {
    SHOOT, ENEMY_SHOOT, HIT, ARMOR, EXPLODE, EXPLODE_BIG, PLAYER_DIE, POWERUP, STEAL, REGAIN, BOMB, DASH,
    CHARGE, BEAM, TETHER, WAVE_CLEAR, EXTRA_LIFE, WARN, OVERDRIVE, SELECT,
}

interface Sfx {
    val muted: Boolean get() = false
    fun play(s: Snd) {}
    fun toggleMute() {}
    fun startMusic() {}
    fun stopMusic() {}
    fun setTempo(bpm: Float) {}
    fun setBossMode(on: Boolean) {}
}

enum class Haptic { TICK, CLICK, HEAVY }
