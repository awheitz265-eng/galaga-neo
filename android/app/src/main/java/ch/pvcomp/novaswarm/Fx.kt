package ch.pvcomp.novaswarm

import kotlin.math.cos
import kotlin.math.sin

/** Partikel, Funken und Ringe (nur Daten, gezeichnet wird im Renderer). */
class Fx {
    class Part(@JvmField var x: Float, @JvmField var y: Float, @JvmField var vx: Float, @JvmField var vy: Float,
               @JvmField var life: Float, @JvmField val max: Float, @JvmField val size: Float, @JvmField val col: Col)
    class Ring(@JvmField val x: Float, @JvmField val y: Float, @JvmField val col: Col, @JvmField val r: Float,
               @JvmField var life: Float, @JvmField val w: Float) { @JvmField val max = life }

    val parts = ArrayList<Part>()
    val sparks = ArrayList<Part>()
    val rings = ArrayList<Ring>()

    fun clear() { parts.clear(); sparks.clear(); rings.clear() }

    fun burst(x: Float, y: Float, col: Col, n: Int, spd: Float, life: Float, size: Float) {
        repeat(n) {
            val a = rnd() * TAU
            val s = spd * (0.25f + rnd() * 0.9f)
            parts.add(Part(x, y, cos(a) * s, sin(a) * s, life * rand(0.6f, 1.2f), life, size * rand(0.6f, 1.4f), col))
        }
    }

    fun spark(x: Float, y: Float, col: Col, n: Int = 8, spd: Float = 260f, dir: Float? = null, spread: Float = TAU) {
        repeat(n) {
            val a = if (dir == null) rnd() * TAU else dir + rand(-spread / 2, spread / 2)
            val s = spd * rand(0.4f, 1.1f)
            sparks.add(Part(x, y, cos(a) * s, sin(a) * s, rand(0.15f, 0.4f), 0.4f, 0f, col))
        }
    }

    fun ring(x: Float, y: Float, col: Col, r: Float = 40f, life: Float = 0.35f, w: Float = 3f) {
        rings.add(Ring(x, y, col, r, life, w))
    }

    fun explode(x: Float, y: Float, col: Col, big: Boolean = false) {
        burst(x, y, col, if (big) 46 else 20, if (big) 300f else 200f, if (big) 0.9f else 0.55f, if (big) 4.5f else 3f)
        burst(x, y, Col.WHITE, if (big) 14 else 6, if (big) 140f else 90f, 0.3f, if (big) 6f else 4f)
        spark(x, y, col, if (big) 22 else 10, if (big) 420f else 300f)
        ring(x, y, col, if (big) 110f else 44f, if (big) 0.6f else 0.3f, if (big) 5f else 3f)
    }

    fun update(dt: Float) {
        move(parts, dt, 2.2f)
        move(sparks, dt, 3f)
        for (r in rings) r.life -= dt
        parts.removeAll { it.life <= 0f }
        sparks.removeAll { it.life <= 0f }
        rings.removeAll { it.life <= 0f }
        if (parts.size > 900) parts.subList(0, parts.size - 900).clear()
    }

    private fun move(l: ArrayList<Part>, dt: Float, drag: Float) {
        val k = 1f - drag * dt
        for (p in l) { p.life -= dt; p.x += p.vx * dt; p.y += p.vy * dt; p.vx *= k; p.vy *= k }
    }
}
