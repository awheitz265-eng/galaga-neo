package ch.pvcomp.novaswarm

import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sign
import kotlin.math.sin
import kotlin.math.sqrt

enum class EType(val hp: Int, val r: Float, val score: Int, val dive: Int, val col: Col, val desc: String) {
    MITE(1, 13f, 50, 100, Col.CYAN, "Sturzflug & Schwarm"),
    DART(1, 13f, 80, 160, Col.ORANGE, "Tiefflug mit Salven"),
    WEAVER(1, 13f, 100, 200, Col.TEAL, "Zickzack-Sturz"),
    GUARD(3, 15f, 150, 300, Col.TAUPE, "Gepanzert, Fächerfeuer"),
    BOMBER(2, 16f, 150, 300, Col.TEAL, "Legt Splitterminen"),
    LANCER(2, 14f, 200, 400, Col.CYAN, "Strahl nach Warnlinie"),
    WARDEN(3, 17f, 300, 600, Col.ORANGE, "Kegel stiehlt Waffen"),
    COMMANDER(2, 18f, 250, 500, Col.ORANGE, "Führt Eskorten an"),
}

enum class PUp(val col: Col, val label: String, val title: String) {
    WEAPON(Col.ORANGE, "W", "WAFFE+"),
    SHIELD(Col.CYAN, "S", "SCHILD"),
    DRONE(Col.TEAL, "D", "DROHNE"),
    BOMB(Col.TAUPE, "B", "NOVA-BOMBE"),
}

/** Steuerzustand. [tx]/[ty] sind gesetzt, solange per Finger gesteuert wird. */
class Input {
    var ax = 0f; var ay = 0f
    var fire = false; var dash = false; var bomb = false
    var tx: Float? = null; var ty: Float? = null
}

class Player(private val g: Game) {
    class Ghost(val x: Float, val y: Float, var life: Float, val tilt: Float)

    var weapon = 1; var drones = 0; var bombs = 1
    val dx = floatArrayOf(W / 2, W / 2); val dy = floatArrayOf(H, H)
    var x = 0f; var y = 0f; var vx = 0f; var vy = 0f
    val r = 5f
    var alive = true; var inv = 0f; var fireCd = 0f; var droneCd = 0f
    var dashT = 0f; var dashCd = 0f; private var dashDir = 0f
    var tilt = 0f; var shield = false; var jam = 0f
    val ghosts = ArrayList<Ghost>()
    val invulnerable get() = inv > 0f || dashT > 0f

    init { reset() }

    fun reset() {
        x = W / 2; y = H - 90; vx = 0f; vy = 0f
        alive = true; inv = 2.5f; fireCd = 0f; droneCd = 0f; dashT = 0f; dashCd = 0f; dashDir = 0f
        tilt = 0f; shield = false; jam = 0f; ghosts.clear()
    }

    fun update(dt: Float, inp: Input) {
        val sp = 340f
        val tx = inp.tx; val ty = inp.ty
        val tvx: Float; val tvy: Float
        if (tx != null && ty != null) {
            tvx = clamp((tx - x) * 12, -sp * 1.4f, sp * 1.4f)
            tvy = clamp((ty - y) * 12, -sp * 1.2f, sp * 1.2f)
        } else {
            tvx = inp.ax * sp; tvy = inp.ay * sp * 0.8f
        }
        val k = min(1f, dt * 14)
        vx = lerp(vx, tvx, k); vy = lerp(vy, tvy, k)

        dashCd -= dt
        if (inp.dash && dashCd <= 0f) {
            dashDir = when {
                abs(inp.ax) > 0.3f -> sign(inp.ax)
                abs(vx) > 1f -> sign(vx)
                else -> if (x < W / 2) 1f else -1f
            }
            dashT = 0.17f; dashCd = 0.9f
            g.sfx.play(Snd.DASH); g.haptic(Haptic.TICK)
        }
        val dashing = dashT > 0f
        if (dashing) {
            dashT -= dt
            vx = dashDir * 980
            ghosts.add(Ghost(x, y, 0.25f, tilt))
        }
        for (gh in ghosts) gh.life -= dt
        ghosts.removeAll { it.life <= 0f }

        x = clamp(x + vx * dt, 22f, W - 22)
        y = clamp(y + vy * dt, H - 240, H - 48)
        // Fingerziel mitnehmen, sonst zöge es das Schiff nach dem Dash wieder zurück
        if ((dashing || abs(vx) > sp * 1.4f) && inp.tx != null) inp.tx = x
        tilt = lerp(tilt, clamp(vx / sp, -1.5f, 1.5f) * 0.32f, min(1f, dt * 10))
        inv = max(0f, inv - dt); jam = max(0f, jam - dt)
        fireCd -= dt; droneCd -= dt
        for (i in 0..1) {
            dx[i] = lerp(dx[i], x + (if (i == 1) 36f else -36f), min(1f, dt * 9))
            dy[i] = lerp(dy[i], y + 12, min(1f, dt * 9))
        }
    }
}

enum class Act { MINES, BEAM, TETHER }

/** Ein Wegpunkt eines Angriffsplans samt Aktionen. */
class Step(
    val to: (Enemy) -> Pt,
    val speed: Float = 250f,
    val turn: Float = 3f,
    val time: Float = 2.6f,
    var fire: Int = 0,
    val fireGap: Float = 0.2f,
    var n: Int = 1,
    var spread: Float = 0.22f,
    val track: Boolean = false,
    val untilY: (() -> Float)? = null,
    val wait: Float = 0f,
    val act: Act? = null,
)

enum class ES { ENTER, SETTLE, RETURN, FORM, DIVE, ESCORT, EXIT }

class Enemy(private val g: Game, val type: EType, val col: Int, val row: Int) {
    class Shot(var t: Float, val n: Int, val spread: Float, val spd: Float)

    var hp = type.hp; val r = type.r
    var x = -200f; var y = -200f; var heading = PIF / 2; var spd = 0f
    var state = ES.ENTER; var flash = 0f; var anim = rnd() * 10
    val fireQ = ArrayList<Shot>(); val loot = ArrayList<PUp>()
    var elite = false; var jukeV = 0f; var jukeCd = 0f; var dead = false
    var leader: Enemy? = null; var escX = 0f; var escY = 0f
    var noSlot = false; var delay = 0f; var act: Hazard? = null
    var plan: List<Step> = emptyList(); var step = -1; var arrived = false
    var entryShotAt = -1f
    private var mineT = 0f; private var stT = 0f; private var holdT = 0f; private var tgt = Pt(0f, 0f)
    private var path: List<Pt> = emptyList(); private var cum = FloatArray(0); private var pd = 0f; private var pi = 0

    fun makeElite() { elite = true; hp += 1 }
    private fun slotX() = g.formation.x(col)
    private fun slotY() = g.formation.y(row)

    fun setPath(pts: List<Pt>) {
        path = pts; cum = FloatArray(pts.size)
        for (i in 1 until pts.size) cum[i] = cum[i - 1] + hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y)
        pd = 0f; pi = 0; state = ES.ENTER; x = pts[0].x; y = pts[0].y
    }

    private fun fly(speed: Float, dt: Float) { x += cos(heading) * speed * dt; y += sin(heading) * speed * dt }

    fun update(dt: Float) {
        anim += dt; flash = max(0f, flash - dt); jukeCd -= dt
        val d = g.d
        when (state) {
            ES.ENTER -> {
                val total = cum.last()
                spd = 330 * min(1.35f, d.speedMul)
                pd += spd * dt
                if (pd >= total) state = ES.SETTLE
                else {
                    while (pi < path.size - 2 && cum[pi + 1] < pd) pi++
                    val a = path[pi]; val b = path[pi + 1]
                    val seg = cum[pi + 1] - cum[pi]
                    val u = if (seg > 0f) (pd - cum[pi]) / seg else 0f
                    x = lerp(a.x, b.x, u); y = lerp(a.y, b.y, u)
                    if (seg > 0f) heading = atan2(b.y - a.y, b.x - a.x)
                    if (entryShotAt >= 0f && pd > total * entryShotAt) {
                        entryShotAt = -1f
                        if (y < g.player.y - 160) g.enemyShoot(x, y, 1, 0f, 0.85f)
                    }
                }
            }
            ES.SETTLE, ES.RETURN -> {
                val sx = slotX(); val sy = slotY()
                val dist = hypot(sx - x, sy - y)
                if (dist < 40f) {
                    val k = min(1f, dt * 7)
                    x = lerp(x, sx, k); y = lerp(y, sy, k)
                    heading = rotToward(heading, PIF / 2, dt * 6)
                    if (dist < 2.5f) state = ES.FORM
                } else {
                    heading = rotToward(heading, atan2(sy - y, sx - x), dt * 7)
                    fly(260 * d.speedMul, dt)
                }
            }
            ES.FORM -> {
                x = slotX(); y = slotY() + sin(anim * 2 + col) * 1.5f
                heading = rotToward(heading, PIF / 2, dt * 6)
            }
            ES.DIVE -> if (delay > 0f) { // Kette: wartet in der Formation
                delay -= dt
                if (!noSlot) { x = slotX(); y = slotY() }
                if (delay <= 0f) nextStep()
            } else updateDive(dt)
            ES.ESCORT -> {
                val l = leader
                if (l == null || l.dead) g.tactics.startDive(this, g.tactics.kamikaze(this))
                else if (l.state != ES.DIVE) state = ES.EXIT
                else {
                    val k = min(1f, dt * 6)
                    x = lerp(x, l.x + escX, k); y = lerp(y, l.y + escY, k)
                    heading = l.heading; spd = l.spd
                }
            }
            ES.EXIT -> fly(max(spd, 260f), dt)
        }
        // Ausweichmanöver (nur im Angriff)
        if (jukeV != 0f) {
            x += jukeV * dt
            jukeV *= exp(-6 * dt)
            if (abs(jukeV) < 5f) jukeV = 0f
        }
        // Ausserhalb -> zurück in die Formation (oben einfliegen)
        if ((state == ES.DIVE || state == ES.EXIT || state == ES.ESCORT) && (x < -70 || x > W + 70 || y < -80 || y > H + 60)) {
            val shortExcursion = state == ES.DIVE && step < plan.size - 1 && y < H + 60 && y > -80
            if (!shortExcursion) {
                endAct()
                if (noSlot) dead = true
                else {
                    x = clamp(slotX() + rand(-60f, 60f), 20f, W - 20); y = -40f
                    heading = PIF / 2; state = ES.RETURN; leader = null
                }
            }
        }
        // Feuerwarteschlange
        if (fireQ.isNotEmpty()) {
            for (f in fireQ) {
                f.t -= dt
                if (f.t <= 0f && y > -10 && y < g.player.y - 70) g.enemyShoot(x, y + 8, f.n, f.spread, f.spd)
            }
            fireQ.removeAll { it.t <= 0f }
        }
    }

    private fun queueFire(count: Int, gap: Float, n: Int, spread: Float) {
        val mul = g.d.fireMul
        val extra = if (rnd() < (mul - 1) * 0.5f) 1 else 0
        for (i in 0 until count + extra) fireQ.add(Shot(i * gap / min(1.5f, mul), n, spread, 1f))
    }

    fun nextStep() {
        step++; arrived = false
        if (step >= plan.size) { state = ES.EXIT; endAct(); return }
        val st = plan[step]
        stT = 0f; tgt = st.to(this)
        if (st.fire > 0) queueFire(st.fire, st.fireGap, st.n, st.spread)
        if (st.act == Act.MINES) mineT = 0.25f
    }

    private fun updateDive(dt: Float) {
        val st = plan.getOrNull(step) ?: run { state = ES.EXIT; return }
        stT += dt
        val d = g.d
        if (!arrived) {
            if (st.track) tgt = st.to(this)
            val dx = tgt.x - x; val dy = tgt.y - y; val dist = hypot(dx, dy)
            val want = atan2(dy, dx)
            spd = lerp(spd, st.speed * d.speedMul, min(1f, dt * 3))
            var turn = st.turn * (if (st.track) min(1.3f, d.speedMul) else 1f)
            if (dist < spd / turn * 1.3f && angDiff(heading, want) > 1.4f) turn *= 2.2f
            heading = rotToward(heading, want, turn * dt)
            fly(spd, dt)
            if (st.act == Act.MINES) {
                mineT -= dt
                if (mineT <= 0f && y > 40 && y < H * 0.6f) { g.dropMine(this); mineT = max(0.28f, 0.5f / d.fireMul) }
            }
            val until = st.untilY
            if (dist < max(16f, spd * 0.09f) || stT > st.time || (until != null && y >= until())) {
                if (st.wait > 0f) {
                    arrived = true; holdT = 0f
                    if (st.act == Act.BEAM || st.act == Act.TETHER) startAct(st.act, st.wait)
                } else nextStep()
            }
        } else {
            holdT += dt
            spd = lerp(spd, 0f, min(1f, dt * 6))
            fly(spd, dt)
            heading = rotToward(heading, PIF / 2, dt * 6)
            if (holdT >= st.wait) { endAct(); nextStep() }
        }
    }

    private fun startAct(kind: Act, dur: Float) {
        endAct()
        val h = if (kind == Act.BEAM) {
            g.sfx.play(Snd.CHARGE)
            Hazard(HK.BEAM, dur, max(0.6f, 1f - g.wave * 0.02f), this)
        } else {
            g.sfx.play(Snd.TETHER)
            Hazard(HK.TETHER, dur, 0f, this)
        }
        act = h; g.hazards.add(h)
    }

    fun endAct() { act?.dead = true; act = null }
}

enum class HK { BEAM, TETHER, SWEEP }

/** Gefahrenzone: Lancer-Strahl, Traktorkegel oder Boss-Schwenklaser. */
class Hazard(val kind: HK, val dur: Float, val charge: Float, val owner: Enemy?, val a0: Float = 0f, val a1: Float = 0f) {
    var t = 0f; var fired = false; var done = false; var dead = false; var placed = false
    var x = 0f; var y = 0f; var a = a0; var exposure = 0f
}

/** Formation: schwingt seitlich, «atmet» sobald vollständig. */
class Formation {
    private var t = 0f; private var ox = 0f; private var spread = 1f; private var breathe = 0f; private var cols = 10
    fun reset(c: Int) { t = 0f; ox = 0f; spread = 1f; breathe = 0f; cols = c }
    fun update(dt: Float, assembled: Boolean) {
        t += dt
        breathe = lerp(breathe, if (assembled) 1f else 0f, min(1f, dt * 0.8f))
        ox = sin(t * 0.55f) * 34 * (1 - breathe * 0.6f)
        spread = 1 + 0.085f * sin(t * 1.25f) * breathe
    }
    fun x(col: Int) = W / 2 + ox + (col - (cols - 1) / 2f) * 44 * spread
    fun y(row: Int) = 108 + row * 40 * (1 + (spread - 1) * 0.5f)
}

/** Boss «KOLOSS». */
class Boss(private val g: Game, val level: Int) {
    class Turret(val dx: Float, val dy: Float, var hp: Float, var cd: Float) { val max = hp; var flash = 0f }

    var x = W / 2; var y = -160f; private val ty = 150f
    val maxHp = 200f + level * 100; var hp = maxHp
    val turrets = (35f + level * 15).let { listOf(Turret(-84f, 20f, it, 1.2f), Turret(84f, 20f, it, 1.8f)) }
    var t = 0f; private var phase = 1; var entering = true; var dead = false; var dying = 0f
    val r = 40f; var flash = 0f
    private var spiralA = 0f; private var spiralOn = 0f; private var spiralT = 0f
    private var cdAim = 2.2f; private var cdRing = 3.5f; private var cdSweep = 6f; private var cdSpiral = 4f; private var cdSummon = 5f
    private var sweep: Hazard? = null
    val turretsAlive get() = turrets.count { it.hp > 0f }
    val vulnerable get() = !entering && dying <= 0f && !dead

    fun update(dt: Float) {
        if (dead) return
        t += dt; flash = max(0f, flash - dt)
        for (tu in turrets) {
            tu.flash = max(0f, tu.flash - dt)
            if (tu.hp <= 0f && rnd() < dt * 9) g.fx.spark(x + tu.dx, y + tu.dy, Col.ORANGE, 1, 120f)
        }
        if (dying > 0f) {
            dying -= dt
            if (rnd() < dt * 14) {
                g.fx.explode(x + rand(-110f, 110f), y + rand(-40f, 45f), listOf(Col.ORANGE, Col.CYAN, Col.TEAL).random(), rnd() < 0.3f)
                g.sfx.play(if (rnd() < 0.3f) Snd.EXPLODE_BIG else Snd.EXPLODE)
                g.shake = max(g.shake, 6f)
            }
            if (dying <= 0f) {
                dead = true
                g.fx.explode(x, y, Col.ORANGE, true); g.fx.explode(x, y, Col.CYAN, true)
                g.fx.ring(x, y, Col.WHITE, 260f, 0.8f, 8f)
                g.shake = 18f; g.sfx.play(Snd.EXPLODE_BIG); g.haptic(Haptic.HEAVY)
            }
            return
        }
        if (entering) {
            y = lerp(y, ty, min(1f, dt * 1.2f))
            if (abs(y - ty) < 3f) entering = false
            return
        }
        val frac = hp / maxHp
        val np = if (frac < 0.3f) 3 else if (frac < 0.62f || turretsAlive == 0) 2 else 1
        if (np != phase) {
            phase = np
            g.tick(if (np == 2) "KOLOSS: PHASE 2" else "KOLOSS: LETZTE PHASE", 2f)
            g.fx.ring(x, y, Col.ORANGE, 160f, 0.6f, 6f)
            g.sfx.play(Snd.WARN)
        }
        x = W / 2 + sin(t * (0.4f + phase * 0.08f)) * (if (phase == 1) 130 else 165)
        y = ty + sin(t * 0.9f) * 14
        val d = g.d
        cdAim -= dt; cdRing -= dt; cdSweep -= dt; cdSpiral -= dt; cdSummon -= dt

        for (tu in turrets) {
            if (tu.hp <= 0f) continue
            tu.cd -= dt
            if (tu.cd <= 0f) {
                tu.cd = (if (phase == 1) 1.3f else 1f) / d.fireMul + rand(0f, 0.4f)
                g.enemyShoot(x + tu.dx, y + tu.dy + 14, if (phase == 1) 1 else 2, 0.25f, 0.9f)
            }
        }
        if (cdAim <= 0f) { // gezielter Fächer
            cdAim = (if (phase == 3) 1.3f else 1.7f) / sqrt(d.fireMul)
            g.enemyShoot(x, y + 30, if (phase == 1) 5 else 7, 0.17f, 1f)
        }
        if (phase >= 2 && cdRing <= 0f) {
            cdRing = if (phase == 3) 2.6f else 2.2f
            g.ringShot(x, y + 10, 14 + level * 2, 170f)
            g.sfx.play(Snd.ENEMY_SHOOT)
        }
        if (sweep?.dead == true) sweep = null
        if (phase >= 2 && cdSweep <= 0f && sweep == null) {
            cdSweep = 7.5f
            val ltr = rnd() < 0.5f
            sweep = Hazard(HK.SWEEP, 2.2f, 1f, null, PIF * (if (ltr) 0.82f else 0.18f), PIF * (if (ltr) 0.18f else 0.82f)).also { g.hazards.add(it) }
            g.sfx.play(Snd.CHARGE)
        }
        if (phase == 3) {
            if (cdSpiral <= 0f) { spiralOn = 2.6f; cdSpiral = 5f }
            if (spiralOn > 0f) {
                spiralOn -= dt; spiralT -= dt
                if (spiralT <= 0f) {
                    spiralT = 0.075f; spiralA += 0.42f
                    for (k in 0..1) {
                        val a = spiralA + k * PIF
                        g.addEBullet(x, y + 6, cos(a) * 150, sin(a) * 150, BK.RING)
                    }
                }
            }
        }
        if (cdSummon <= 0f) {
            cdSummon = if (phase == 1) 7f else 5.5f
            val n = if (phase == 3) 4 else 3
            for (i in 0 until n) {
                val e = Enemy(g, if (phase == 3 && i % 2 == 1) EType.DART else EType.MITE, 0, 0)
                e.noSlot = true
                e.x = x + (i - (n - 1) / 2f) * 50; e.y = y + 30; e.spd = 150f
                g.tactics.startDive(e, if (phase == 3) g.tactics.kamikaze(e) else g.tactics.swoop(e), i * 0.25f)
                g.enemies.add(e)
            }
        }
    }

    enum class Part { CORE, HULL, TURRET_L, TURRET_R }

    fun hitTest(b: PBullet): Part? {
        for ((i, tu) in turrets.withIndex()) {
            if (tu.hp > 0f && d2(b.x, b.y, x + tu.dx, y + tu.dy) < (16 + b.r) * (16 + b.r)) return if (i == 0) Part.TURRET_L else Part.TURRET_R
        }
        if (d2(b.x, b.y, x, y + 4) < (r + b.r) * (r + b.r)) return Part.CORE
        // Rumpf blockt Schüsse (ohne Schaden)
        if (abs(b.x - x) < 115 && b.y > y - 30 && b.y < y + 30) return Part.HULL
        return null
    }
}

fun animFrame(t: Float): Int = floor(t * 3).toInt() and 1
