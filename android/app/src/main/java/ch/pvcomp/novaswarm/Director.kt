package ch.pvcomp.novaswarm

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

// KI-Direktor: Schwierigkeitskurve, Wellenaufbau, Angriffstaktiken und
// Spielerprofil (Camping/Randlage/Dominanz) für adaptive Taktikwahl.

class Difficulty(n: Int) {
    private val k = (n - 1).toFloat()
    val diveEvery = max(0.5f, 2.5f - k * 0.15f)
    val maxDivers = min(12, 2 + (k * 0.75f).toInt())
    val bulletSpeed = min(440f, 205 + k * 14)
    val speedMul = min(1.7f, 1 + k * 0.045f)
    val fireMul = min(2.6f, 1 + k * 0.11f)
    val lead = min(1f, 0.15f + k * 0.085f)
    val dodge = if (n < 5) 0f else min(0.55f, (n - 4) * 0.07f)
    val elite = if (n < 4) 0f else min(0.4f, (n - 3) * 0.045f)
    val entryFire = if (n < 3) 0f else min(0.5f, (n - 2) * 0.07f)
    val formFire = if (n < 4) 0f else min(1.6f, (n - 3) * 0.18f)
    val groupGap = max(0.9f, 1.7f - k * 0.06f)
}

/** Jede Taktik liefert einen Plan aus Wegpunkten mit Aktionen. */
class Tactics(private val g: Game) {
    private fun fix(x: Float, y: Float): (Enemy) -> Pt { val p = Pt(x, y); return { p } }
    fun predX(t: Float) = clamp(g.player.x + g.player.vx * t * g.d.lead, 24f, W - 24)
    private fun out(e: Enemy) = if (e.x < W / 2) -1f else 1f

    private fun loop(e: Enemy, s: Float) = listOf(
        Step(fix(e.x + s * 36, e.y - 34), 170f, 6.5f, 0.7f),
        Step(fix(e.x + s * 60, e.y + 22), 210f, 6.5f, 0.7f),
    )

    fun startDive(e: Enemy, plan: List<Step>, delay: Float = 0f) {
        e.state = ES.DIVE; e.plan = plan; e.step = -1; e.arrived = false
        e.spd = max(e.spd, 120f); e.leader = null; e.delay = delay
        if (delay <= 0f) e.nextStep() // sonst startet Enemy.update den Plan nach der Verzögerung
    }

    fun swoop(e: Enemy) = loop(e, out(e)) + listOf(
        Step({ Pt(predX(0.9f), H * 0.6f) }, 290f, 3.2f, fire = if (g.wave > 4) 2 else 1, fireGap = 0.22f),
        Step({ Pt(it.x + (g.player.x - it.x) * 0.6f + rand(-40f, 40f), H + 90) }, 330f, 2.2f, 3f),
    )

    fun kamikaze(e: Enemy) = loop(e, out(e)) + listOf(
        Step({ Pt(predX(0.5f), g.player.y) }, 360f, 2.6f, track = true, untilY = { g.player.y - 120 }),
        Step({ Pt(it.x + cos(it.heading) * 260, H + 120) }, 430f, 1f, 3f),
    )

    fun strafe(e: Enemy): List<Step> {
        val s = if (g.player.x < W / 2) 1f else -1f
        val y = clamp(g.player.y - 250, H * 0.42f, H * 0.58f)
        return loop(e, out(e)) + listOf(
            Step(fix(W / 2 + s * (W / 2 - 50), y), 330f, 3.6f),
            Step(fix(W / 2 - s * (W / 2 - 30), y + 30), 270f, 4f, fire = 3, fireGap = 0.3f),
            Step({ Pt(it.x - s * 60, H + 90) }, 320f, 2.5f),
        )
    }

    fun weave(e: Enemy): List<Step> {
        val cx = predX(1f)
        return loop(e, out(e)) + List(5) { i ->
            Step(fix(clamp(cx + (if (i % 2 == 1) 95 else -95), 30f, W - 30), H * 0.28f + i * 105), 280f, 5.2f, fire = if (i == 2) 1 else 0)
        } + Step({ Pt(it.x, H + 90) }, 320f, 3f)
    }

    fun guard(e: Enemy) = loop(e, out(e)) + listOf(
        Step({ Pt(predX(0.8f), H * 0.45f) }, 220f, 3f, fire = 1, n = 3, spread = 0.24f),
        Step({ Pt(predX(0.8f), H * 0.7f) }, 230f, 2.6f, fire = 1, n = 3, spread = 0.3f),
        Step({ Pt(it.x, H + 90) }, 280f, 2f),
    )

    fun bomber(e: Enemy): List<Step> {
        val fromLeft = e.x > W / 2
        val y = H * 0.4f + rand(-30f, 30f)
        return listOf(
            Step(fix(if (fromLeft) 50f else W - 50, y - 70), 250f, 4f),
            Step(fix(if (fromLeft) W - 40 else 40f, y), 190f, 3f, 4f, act = Act.MINES),
            Step({ Pt(it.x + (if (fromLeft) 60 else -60), -100f) }, 260f, 3f),
        )
    }

    fun beam() = listOf(
        Step({ Pt(predX(0.7f), H * 0.26f + rand(0f, 60f)) }, 300f, 5f, wait = 1.75f, act = Act.BEAM),
        Step({ Pt(it.x, -100f) }, 300f, 3f),
    )

    fun tether(e: Enemy) = loop(e, out(e)) + listOf(
        Step({ Pt(clamp(g.player.x, 70f, W - 70), H * 0.4f) }, 230f, 4f, wait = 2.6f, act = Act.TETHER),
        Step({ Pt(it.x, -100f) }, 250f, 3f),
    )

    fun pincer(s: Float) = listOf(
        Step(fix(W / 2 + s * (W / 2 - 40), H * 0.3f + rand(-25f, 25f)), 310f, 4.5f),
        Step({ Pt(clamp(g.player.x + s * 45, 20f, W - 20), g.player.y - 150) }, 350f, 3.4f, fire = 1, fireGap = 0.15f),
        Step({ Pt(it.x - s * 140, H + 90) }, 370f, 2.2f),
    )

    /** Kette: alle fliegen dieselben Wegpunkte, versetzt gestartet. */
    fun swarmPoints(): List<Pt> {
        val s = if (g.player.x < W / 2) 1f else -1f
        return listOf(
            Pt(W / 2 + s * (W / 2 - 50), H * 0.32f), Pt(predX(1.2f), H * 0.62f),
            Pt(W / 2 - s * (W / 2 - 60), H * 0.78f), Pt(W / 2 - s * (W / 2 + 80), H * 0.95f),
        )
    }
    fun swarm(pts: List<Pt>, i: Int) = pts.mapIndexed { k, p -> Step({ p }, 320f, 4.2f, 3.2f, fire = if (k == 1 && i % 2 == 0) 1 else 0) }
}

private enum class T { SWOOP, ESCORT, PINCER, STRAFE, WEAVE, KAMIKAZE, SWARM, GUARD, BOMBER, BEAM, TETHER }

class Director(private val g: Game) {
    private var diveT = 0f; private var sampleT = 0f
    private val samples = ArrayDeque<Float>()
    private var camp = 0f; private var edge = 0f; private var dom = 0f

    fun reset() { diveT = 2.2f; samples.clear(); sampleT = 0f }

    private fun updateProfile(dt: Float) {
        sampleT -= dt
        if (sampleT > 0f) return
        sampleT = 0.25f
        samples.addLast(g.player.x)
        if (samples.size > 24) samples.removeFirst()
        val n = samples.size
        val mean = samples.sum() / n
        var v = 0f
        for (s in samples) v += (s - mean) * (s - mean)
        camp = if (n > 8) 1 - clamp(sqrt(v / n) / 110, 0f, 1f) else 0f
        edge = samples.count { it < 90 || it > W - 90 } / n.toFloat()
        val acc = if (g.shots > 20) g.hits.toFloat() / g.shots else 0.3f
        dom = clamp((if (g.waveDeaths == 0) 0.4f else 0f) + acc - 0.3f, 0f, 1f)
    }

    fun update(dt: Float) {
        updateProfile(dt)
        val form = g.enemies.filter { it.state == ES.FORM && !it.dead }
        val total = g.enemies.size + g.pending
        val assembled = g.pending == 0 && (form.size >= total * 0.65f || g.waveT > 9)
        if (!assembled || !g.player.alive) return
        // Je weniger Gegner übrig sind, desto aggressiver
        val remain = total / max(1, g.waveTotal).toFloat()
        val d = g.d
        if (d.formFire > 0 && form.isNotEmpty() && rnd() < dt * d.formFire * 0.5f) {
            val s = form.random()
            if (s.y < g.player.y - 200) g.enemyShoot(s.x, s.y + 10, 1, 0f, 0.75f)
        }
        diveT -= dt
        if (diveT > 0f) return
        val divers = g.enemies.count { !it.dead && (it.state == ES.DIVE || it.state == ES.ESCORT || it.state == ES.EXIT || it.state == ES.RETURN) }
        if (divers >= (if (remain < 0.25f) d.maxDivers + 3 else d.maxDivers) || form.isEmpty()) { diveT = 0.3f; return }
        launch(form)
        diveT = d.diveEvery * (0.35f + 0.65f * remain) * rand(0.75f, 1.25f)
    }

    private fun launch(form: List<Enemy>) {
        val w = g.wave
        fun has(t: EType) = form.any { it.type == t }
        val o = ArrayList<Pair<T, Float>>()
        o += T.SWOOP to 3f
        if (w >= 2 && has(EType.COMMANDER)) o += T.ESCORT to 2.2f
        if (w >= 3 && form.count { it.x < W / 2 } >= 2 && form.count { it.x >= W / 2 } >= 2) o += T.PINCER to 1.6f + camp * 3 + edge * 1.5f
        if (has(EType.DART)) o += T.STRAFE to 1.5f + camp * 2
        if (has(EType.WEAVER)) o += T.WEAVE to 1.6f
        if (w >= 2 && has(EType.MITE)) o += T.KAMIKAZE to 1f + dom * 1.5f
        if (w >= 6 && form.count { it.type == EType.MITE } >= 4) o += T.SWARM to 1.4f + dom
        if (has(EType.GUARD)) o += T.GUARD to 1.3f
        if (has(EType.BOMBER)) o += T.BOMBER to 1.5f + camp
        if (has(EType.LANCER) && g.hazards.none { it.kind == HK.BEAM }) o += T.BEAM to 1.5f + camp * 2.5f
        if (has(EType.WARDEN) && g.hazards.none { it.kind == HK.TETHER } && (g.player.weapon > 1 || g.player.drones > 0 || w >= 5)) o += T.TETHER to 1.7f
        exec(weightedPick(o) ?: T.SWOOP, form)
    }

    private fun exec(t: T, form: List<Enemy>) {
        val tac = g.tactics
        fun of(e: EType) = form.filter { it.type == e }
        fun nearest(l: List<Enemy>, x: Float) = l.sortedBy { abs(it.x - x) }
        when (t) {
            T.SWOOP -> {
                val c = form.sortedByDescending { it.row }.take(8).toMutableList()
                repeat(if (g.wave >= 4 && rnd() < 0.5f) 2 else 1) {
                    if (c.isNotEmpty()) {
                        val e = c.removeAt(c.indices.random())
                        tac.startDive(e, if (e.type == EType.GUARD) tac.guard(e) else tac.swoop(e))
                    }
                }
            }
            T.KAMIKAZE -> nearest(of(EType.MITE), g.player.x)[0].let { tac.startDive(it, tac.kamikaze(it)) }
            T.STRAFE -> {
                val darts = of(EType.DART).shuffled()
                tac.startDive(darts[0], tac.strafe(darts[0]))
                if (g.wave >= 6 && darts.size > 1) tac.startDive(darts[1], tac.strafe(darts[1]), 0.6f)
            }
            T.WEAVE -> of(EType.WEAVER).random().let { tac.startDive(it, tac.weave(it)) }
            T.GUARD -> of(EType.GUARD).random().let { tac.startDive(it, tac.guard(it)) }
            T.BOMBER -> { of(EType.BOMBER).random().let { tac.startDive(it, tac.bomber(it)) }; g.tick("MINENTEPPICH", 1.4f) }
            T.BEAM -> tac.startDive(of(EType.LANCER).random(), tac.beam())
            T.TETHER -> { of(EType.WARDEN).random().let { tac.startDive(it, tac.tether(it)) }; g.tick("WARDEN: TRAKTORKEGEL", 1.6f) }
            T.ESCORT -> {
                val l = of(EType.COMMANDER).random()
                val mates = nearest(form.filter { it !== l && it.type != EType.COMMANDER && it.type != EType.WARDEN && abs(it.row - l.row) <= 2 }, l.x)
                    .take(if (g.wave >= 6) 3 else 2)
                val plan = tac.swoop(l)
                plan[2].fire = 2; plan[2].n = 3; plan[2].spread = 0.2f
                tac.startDive(l, plan)
                mates.forEachIndexed { i, m ->
                    m.state = ES.ESCORT; m.leader = l
                    m.escX = floatArrayOf(-34f, 34f, 0f)[i]; m.escY = if (i == 2) -50f else -26f
                    m.fireQ.add(Enemy.Shot(1.6f + i * 0.1f, 1, 0f, 1f))
                }
                g.tick("ESKORTE-ANGRIFF", 1.4f)
            }
            T.PINCER -> {
                val n = min(3, 1 + g.wave / 4)
                nearest(form.filter { it.x < W / 2 }, 0f).take(n).forEachIndexed { i, e -> tac.startDive(e, tac.pincer(-1f), i * 0.18f) }
                nearest(form.filter { it.x >= W / 2 }, W).take(n).forEachIndexed { i, e -> tac.startDive(e, tac.pincer(1f), i * 0.18f) }
                g.tick("ZANGENANGRIFF", 1.4f)
            }
            T.SWARM -> {
                val pts = tac.swarmPoints()
                of(EType.MITE).sortedByDescending { it.row }.take(min(7, 3 + g.wave / 3))
                    .forEachIndexed { i, e -> tac.startDive(e, tac.swarm(pts, i), i * 0.22f) }
                g.tick("SCHWARMKETTE", 1.4f)
            }
        }
    }
}

// --- Wellenaufbau ----------------------------------------------------------

class Group(val list: List<Enemy>, val path: Int, val mirror: Boolean, var nextT: Float) { var idx = 0 }

// normalisierte Kontrollpunkte (x, y abwechselnd); werden für rechts gespiegelt
private val ENTRY_PATHS = listOf(
    floatArrayOf(-0.08f, 0.22f, 0.25f, 0.42f, 0.52f, 0.6f, 0.42f, 0.76f, 0.26f, 0.62f, 0.32f, 0.44f),
    floatArrayOf(0.42f, -0.05f, 0.4f, 0.26f, 0.16f, 0.52f, 0.24f, 0.7f, 0.46f, 0.56f, 0.4f, 0.38f),
    floatArrayOf(-0.08f, 0.72f, 0.28f, 0.62f, 0.5f, 0.42f, 0.32f, 0.26f),
    floatArrayOf(0.18f, -0.05f, 0.2f, 0.38f, 0.48f, 0.64f, 0.78f, 0.44f, 0.62f, 0.3f),
    floatArrayOf(-0.08f, 0.5f, 0.3f, 0.5f, 0.6f, 0.35f, 0.45f, 0.15f, 0.3f, 0.3f),
)

fun entryPath(idx: Int, mirror: Boolean, end: Pt): List<Pt> {
    val c = ENTRY_PATHS[idx]
    val pts = ArrayList<Pt>()
    for (i in c.indices step 2) pts += Pt((if (mirror) 1 - c[i] else c[i]) * W, c[i + 1] * H)
    pts += end
    return catmull(pts)
}

private fun catmull(points: List<Pt>, step: Float = 6f): List<Pt> {
    val out = ArrayList<Pt>()
    val p = listOf(points.first()) + points + points.last()
    fun c(a: Float, b: Float, c: Float, d: Float, t: Float) =
        0.5f * (2 * b + (-a + c) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (-a + 3 * b - 3 * c + d) * t * t * t)
    for (i in 1 until p.size - 2) {
        val n = max(2, ceil(hypot(p[i + 1].x - p[i].x, p[i + 1].y - p[i].y) / step).toInt())
        for (j in 0 until n) {
            val t = j / n.toFloat()
            out += Pt(c(p[i - 1].x, p[i].x, p[i + 1].x, p[i + 2].x, t), c(p[i - 1].y, p[i].y, p[i + 1].y, p[i + 2].y, t))
        }
    }
    out += points.last()
    return out
}

private fun buildRoster(n: Int): List<Array<EType?>> {
    val cols = if (n < 3) 8 else 10
    fun row(vararg w: Pair<EType, Float>): Array<EType?> = Array(cols) { weightedPick(w.asList()) }
    // Reihe 0: Kommandanten (Mitte) + Wardens (Flanken)
    val r0 = arrayOfNulls<EType>(cols)
    val mid = cols / 2
    for (c in mid - 2 until mid + 2) r0[c] = EType.COMMANDER
    if (n >= 3) { r0[mid - 3] = EType.WARDEN; r0[mid + 2] = EType.WARDEN }
    if (n >= 7) { r0[mid - 4] = EType.GUARD; r0[mid + 3] = EType.GUARD }
    val rows = arrayListOf(r0)
    rows += row(EType.DART to 5f, EType.LANCER to (if (n >= 5) 2f else 0f), EType.GUARD to (if (n >= 3) 1.4f else 0f))
    if (n >= 2) rows += row(EType.WEAVER to 5f, EType.DART to 1.5f, EType.GUARD to (if (n >= 4) 1f else 0f))
    rows += row(EType.MITE to 5f, EType.BOMBER to (if (n >= 4) 1.6f else 0f))
    rows += row(EType.MITE to 1f)
    // symmetrisch machen (sieht besser aus)
    for (r in rows) for (c in 0 until cols / 2) r[cols - 1 - c] = r[c]
    return rows
}

fun buildWave(g: Game, n: Int): List<Group> {
    val rows = buildRoster(n)
    val cols = rows[0].size
    g.formation.reset(cols)
    val groups = ArrayList<Group>()
    var at = 0.6f
    rows.forEachIndexed { ri, r ->
        // Gruppen: jeweils linke/rechte Hälfte einer Reihe
        val es = r.mapIndexedNotNull { c, t -> t?.let { Enemy(g, it, c, ri).also { e -> if (rnd() < g.d.elite) e.makeElite() } } }
        val path = (n + ri) % ENTRY_PATHS.size
        val together = n >= 3 || ri % 2 == 0
        groups += Group(es.filter { it.col < cols / 2 }, path, false, at)
        groups += Group(es.filter { it.col >= cols / 2 }, path, true, if (together) at else at + g.d.groupGap * 0.5f)
        at += g.d.groupGap
    }
    return groups
}
