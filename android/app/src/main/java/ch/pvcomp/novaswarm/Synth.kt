package ch.pvcomp.novaswarm

import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.tanh
import kotlin.random.Random

/**
 * Software-Synthesizer (Portierung der WebAudio-Klänge) mit Musik-Sequencer.
 * Befehle kommen aus beliebigen Threads, [render] läuft nur im Audio-Thread.
 */
class Synth(private val rate: Int, muted: Boolean = false, private val saveMuted: (Boolean) -> Unit = {}) : Sfx {
    private enum class Wave { SINE, SQUARE, SAW, TRI, NOISE }
    private enum class Filter { NONE, LOW, HIGH, BAND }

    @Volatile override var muted = muted; private set
    @Volatile private var bossMode = false
    @Volatile private var tempo = 118f
    private val queue = ConcurrentLinkedQueue<() -> Unit>()
    private val voices = ArrayList<Voice>()
    private val noise = FloatArray(rate) { Random.nextFloat() * 2 - 1 }
    private var clock = 0L
    private val last = LongArray(Snd.entries.size) { Long.MIN_VALUE / 2 }
    private var musicOn = false; private var nextStep = 0L; private var step = 0
    private var master = if (muted) 0f else MASTER

    override fun play(s: Snd) { queue.add { start(s) } }
    override fun startMusic() { queue.add { musicOn = true; step = 0; nextStep = clock + rate / 20 } }
    override fun stopMusic() { queue.add { musicOn = false } }
    override fun setTempo(bpm: Float) { tempo = bpm }
    override fun setBossMode(on: Boolean) { bossMode = on }
    override fun toggleMute() { muted = !muted; saveMuted(muted) }

    fun render(out: FloatArray, n: Int) {
        while (true) (queue.poll() ?: break)()
        while (musicOn && nextStep < clock + n) {
            scheduleStep(max(0, (nextStep - clock).toInt()), step++)
            nextStep += (60f / tempo / 4 * rate).toLong()
        }
        out.fill(0f, 0, n)
        for (v in voices) v.mix(out, n)
        voices.removeAll { it.done }
        val target = if (muted) 0f else MASTER
        val glide = 1f / (0.02f * rate)
        for (i in 0 until n) {
            master += (target - master) * glide
            out[i] = tanh(out[i] * master * 1.6f) * 0.9f // weiche Begrenzung
        }
        clock += n
    }

    // --- Stimmen -------------------------------------------------------------

    private inner class Voice(
        val wave: Wave, val delay: Int, dur: Float, val vol: Float, attack: Float,
        f: Float, f2: Float, val filter: Filter, ff: Float, ff2: Float, q: Float,
    ) {
        private val total = (dur * rate).toInt()
        private val att = (attack * rate).toInt()
        private var pos = -delay
        private var phase = 0f
        private var inc = f / rate
        private val incMul = if (f2 > 0f) (max(20f, f2) / f).pow(1f / total) else 1f
        private var env = if (att > 0) FLOOR else vol
        private val attMul = if (att > 0) (vol / FLOOR).pow(1f / att) else 1f
        private val decMul = (FLOOR / vol).pow(1f / max(1, total - att))
        private var np = Random.nextInt(rate)
        // Biquad (Direktform I); wie WebAudio: Q in dB für Tief-/Hochpass
        private var fc = ff
        private val fcMul = if (ff2 > 0f) (ff2 / ff).pow(COEF.toFloat() / total) else 1f
        private val qq = if (filter == Filter.BAND) q else 10f.pow(q / 20)
        private var b0 = 0f; private var b1 = 0f; private var b2 = 0f; private var a1 = 0f; private var a2 = 0f
        private var x1 = 0f; private var x2 = 0f; private var y1 = 0f; private var y2 = 0f
        val done get() = pos >= total

        private fun coeffs() {
            val w = (2 * PI * min(fc, rate * 0.45f) / rate).toFloat()
            val c = cos(w); val al = sin(w) / (2 * qq); val a0 = 1 + al
            when (filter) {
                Filter.LOW -> { b1 = (1 - c) / a0; b0 = b1 / 2; b2 = b0 }
                Filter.HIGH -> { b1 = -(1 + c) / a0; b0 = -b1 / 2; b2 = b0 }
                else -> { b0 = al / a0; b1 = 0f; b2 = -b0 }
            }
            a1 = -2 * c / a0; a2 = (1 - al) / a0
            fc *= fcMul
        }

        private fun blep(p: Float): Float = when { // glättet Sprünge gegen Aliasing
            p < inc -> { val u = p / inc; u + u - u * u - 1 }
            p > 1 - inc -> { val u = (p - 1) / inc; u * u + u + u + 1 }
            else -> 0f
        }

        private fun osc(): Float {
            val p = phase
            phase += inc; if (phase >= 1f) phase -= 1f
            return when (wave) {
                Wave.SINE -> sin(p * TAU)
                Wave.SQUARE -> (if (p < 0.5f) 1f else -1f) + blep(p) - blep(if (p < 0.5f) p + 0.5f else p - 0.5f)
                Wave.SAW -> 2 * p - 1 - blep(p)
                Wave.TRI -> 1 - 4 * abs(p - 0.5f)
                Wave.NOISE -> { np = if (np + 1 >= rate) 0 else np + 1; noise[np] }
            }
        }

        fun mix(out: FloatArray, n: Int) {
            var i = 0
            if (pos < 0) { i = min(n, -pos); pos += i }
            while (i < n && pos < total) {
                var s = osc()
                inc *= incMul
                if (filter != Filter.NONE) {
                    if (pos % COEF == 0) coeffs()
                    val y = b0 * s + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
                    x2 = x1; x1 = s; y2 = y1; y1 = y; s = y
                }
                out[i] += s * env
                env *= if (pos < att) attMul else decMul
                i++; pos++
            }
        }
    }

    private fun tone(
        w: Wave, f: Float, dur: Float, vol: Float, f2: Float = 0f, delay: Float = 0f, a: Float = 0.005f,
        lp: Float = 0f, lp2: Float = 0f, q: Float = 4f, bus: Float = SFX, at: Int = 0,
    ) {
        voices.add(Voice(w, at + (delay * rate).toInt(), dur, vol * bus, a, f, f2, if (lp > 0) Filter.LOW else Filter.NONE, lp, lp2, q))
    }

    private fun noise(ft: Filter, f: Float, dur: Float, vol: Float, f2: Float = 0f, q: Float = 1f, bus: Float = SFX, at: Int = 0) {
        voices.add(Voice(Wave.NOISE, at, dur, vol * bus, 0f, 440f, 0f, ft, f, f2, q))
    }

    private fun midi(n: Int) = 440 * 2f.pow((n - 69) / 12f)
    private fun arp(w: Wave, base: Int, dur: Float, vol: Float, gap: Float, vararg notes: Int) =
        notes.forEachIndexed { i, k -> tone(w, midi(base + k), dur, vol, delay = i * gap) }

    // --- Musik -----------------------------------------------------------------

    private fun scheduleStep(at: Int, s: Int) {
        val bar = (s / 16) % 4; val i = s % 16
        val root = (if (bossMode) BOSS_ROOTS else ROOTS)[bar]
        val ch = (if (bossMode) BOSS_CHORDS else CHORDS)[bar]
        if (i % 2 == 0) tone(Wave.SAW, midi(root + BASS[i / 2]), 0.16f, 0.22f, lp = 900f, lp2 = 180f, q = 6f, bus = MUSIC, at = at)
        if (i % 4 == 0) tone(Wave.SINE, 150f, 0.2f, 0.55f, f2 = 42f, bus = MUSIC, at = at)
        if (i % 8 == 4) noise(Filter.HIGH, 1400f, 0.13f, 0.18f, bus = MUSIC, at = at)
        if (i % 2 == 1) noise(Filter.HIGH, 7000f, 0.03f, 0.06f, bus = MUSIC, at = at)
        tone(Wave.TRI, midi(root + 24 + ch[(s * 3) % 4]), 0.09f, 0.07f, bus = MUSIC, at = at)
        if (i == 0) tone(Wave.SAW, midi(root + 36 + ch[1]), 0.9f, 0.03f, a = 0.2f, lp = 1800f, bus = MUSIC, at = at)
    }

    // --- Effekte -----------------------------------------------------------------

    private fun start(s: Snd) {
        val gap = when (s) {
            Snd.SHOOT -> 0.06f; Snd.ENEMY_SHOOT -> 0.05f; Snd.HIT -> 0.03f; Snd.ARMOR -> 0.04f
            Snd.EXPLODE -> 0.025f; Snd.EXPLODE_BIG -> 0.08f; else -> 0f
        }
        if (clock - last[s.ordinal] < gap * rate) return
        last[s.ordinal] = clock
        when (s) {
            Snd.SHOOT -> tone(Wave.SQUARE, 1100f, 0.07f, 0.07f, 420f)
            Snd.ENEMY_SHOOT -> tone(Wave.SAW, 520f, 0.12f, 0.06f, 180f)
            Snd.HIT -> tone(Wave.SQUARE, 300f, 0.05f, 0.08f, 160f)
            Snd.ARMOR -> tone(Wave.TRI, 1500f, 0.05f, 0.08f, 1100f)
            Snd.EXPLODE -> { noise(Filter.LOW, 2600f, 0.35f, 0.28f, 80f); tone(Wave.SINE, 200f, 0.25f, 0.2f, 35f) }
            Snd.EXPLODE_BIG -> { noise(Filter.LOW, 1800f, 0.9f, 0.5f, 80f); tone(Wave.SINE, 120f, 0.6f, 0.45f, 35f) }
            Snd.PLAYER_DIE -> { noise(Filter.LOW, 3000f, 1.4f, 0.55f, 60f); tone(Wave.SAW, 600f, 1.2f, 0.25f, 40f) }
            Snd.POWERUP -> arp(Wave.SQUARE, 72, 0.09f, 0.09f, 0.055f, 0, 4, 7, 12)
            Snd.STEAL -> tone(Wave.SAW, 900f, 0.6f, 0.18f, 120f)
            Snd.REGAIN -> arp(Wave.TRI, 76, 0.14f, 0.12f, 0.06f, 0, 7, 12, 19)
            Snd.BOMB -> { noise(Filter.BAND, 400f, 0.5f, 0.4f, 4000f, 2f); tone(Wave.SINE, 80f, 1f, 0.6f, 30f) }
            Snd.DASH -> noise(Filter.BAND, 600f, 0.18f, 0.18f, 3000f, 3f)
            Snd.CHARGE -> tone(Wave.SAW, 150f, 0.85f, 0.06f, 900f, lp = 600f, lp2 = 3000f)
            Snd.BEAM -> { noise(Filter.BAND, 900f, 0.5f, 0.25f, q = 4f); tone(Wave.SQUARE, 90f, 0.5f, 0.12f) }
            Snd.TETHER -> { tone(Wave.SINE, 220f, 1.6f, 0.12f, 330f, a = 0.2f); tone(Wave.SINE, 223f, 1.6f, 0.12f, 334f, a = 0.2f) }
            Snd.WAVE_CLEAR -> arp(Wave.TRI, 69, 0.2f, 0.12f, 0.09f, 0, 3, 7, 10, 12)
            Snd.EXTRA_LIFE -> arp(Wave.SQUARE, 72, 0.1f, 0.08f, 0.07f, 0, 4, 7, 12, 16, 19)
            Snd.WARN -> for (i in 0..2) tone(Wave.SQUARE, 440f, 0.35f, 0.12f, 330f, delay = i * 0.5f)
            Snd.OVERDRIVE -> tone(Wave.SAW, 200f, 0.5f, 0.14f, 1600f, lp = 800f, lp2 = 6000f)
            Snd.SELECT -> tone(Wave.SQUARE, 880f, 0.08f, 0.08f, 1320f)
        }
    }

    private companion object {
        const val COEF = 32 // Filterkoeffizienten alle 32 Samples nachführen
        const val FLOOR = 0.0001f
        const val MASTER = 0.55f
        const val SFX = 0.7f
        const val MUSIC = 0.3f
        val BASS = intArrayOf(0, 0, 12, 0, 0, 12, 7, 12)
        val ROOTS = intArrayOf(45, 41, 48, 43)
        val BOSS_ROOTS = intArrayOf(45, 46, 45, 40)
        val CHORDS = arrayOf(intArrayOf(0, 3, 7, 12), intArrayOf(0, 4, 7, 12), intArrayOf(0, 4, 7, 11), intArrayOf(0, 4, 7, 12))
        val BOSS_CHORDS = arrayOf(intArrayOf(0, 3, 7, 12), intArrayOf(0, 4, 7, 12), intArrayOf(0, 3, 7, 10), intArrayOf(0, 4, 7, 11))
    }
}
