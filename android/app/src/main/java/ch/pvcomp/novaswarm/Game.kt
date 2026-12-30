package ch.pvcomp.novaswarm

import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

enum class BK { ORB, RING, MINE }

class PBullet(var x: Float, var y: Float, val vx: Float, val vy: Float, val r: Float, var pierce: Int, val small: Boolean, val ang: Float) {
    var dead = false; var hit: Enemy? = null
}
class EBullet(var x: Float, var y: Float, var vx: Float, var vy: Float, val r: Float, val kind: BK, var fuse: Float = 0f) {
    var t = 0f; var dead = false
}
class PowerUp(var x: Float, var y: Float, val type: PUp) { var t = 0f; var dead = false }
class Popup(val x: Float, val y: Float, val text: String, val col: Col, val size: Float) { var t = 0f }
class Banner(val title: String, val sub: String, val dur: Float) { var t = 0f }
class Ticker(val text: String, var t: Float)

enum class GS { TITLE, PLAY, PAUSED, OVER }
enum class Phase { WAVE, CLEAR }
enum class Btn { TAP, PAUSE, DASH, BOMB, AUTOFIRE }

/** Kompletter Spielzustand samt Regeln. Wird ausschliesslich vom Spiel-Thread verwendet. */
class Game(
    val sfx: Sfx = object : Sfx {},
    hiScore: Int = 0,
    private val saveHi: (Int) -> Unit = {},
    val haptic: (Haptic) -> Unit = {},
    private val startWave: Int = 1,
    private val god: Boolean = false,
    private val bot: Boolean = false,
) {
    val fx = Fx(); val formation = Formation(); val tactics = Tactics(this); private val director = Director(this)
    val inp = Input()
    private val pressed = HashSet<Btn>()

    // Eingaben, die zwischen den Frames gehalten werden
    var keyX = 0f; var keyY = 0f; var fireHeld = false
    private var steering = false

    var state = GS.TITLE; private set
    var phase = Phase.WAVE; private set
    var t = 0f; var score = 0; var hi = hiScore; var lives = 3; var wave = 0
    var player = Player(this)
    val enemies = ArrayList<Enemy>(); val pBullets = ArrayList<PBullet>(); val eBullets = ArrayList<EBullet>()
    val hazards = ArrayList<Hazard>(); val powerups = ArrayList<PowerUp>(); val popups = ArrayList<Popup>()
    private var groups: MutableList<Group> = ArrayList()
    var pending = 0; var waveTotal = 1; var waveT = 0f; var waveDeaths = 0
    var boss: Boss? = null; var shake = 0f; var flash = 0f; var warp = 0f
    var d = Difficulty(1); var banner: Banner? = null; var ticker: Ticker? = null
    var chain = 0; var chainT = 0f; var od = 0f; var odT = 0f
    private var nextLife = 30000; private var respawnT = 0f; private var clearT = 0f
    var overT = 0f; private set
    var shots = 0; var hits = 0; var kills = 0; private var shots0 = 0; private var hits0 = 0
    var newHi = false; private set
    private var autofire = false

    // --- Eingabe -----------------------------------------------------------

    fun press(b: Btn) { pressed += b }
    fun beginSteer() { steering = true }
    fun endSteer() { steering = false; inp.tx = null; inp.ty = null }

    /** Relative Fingerbewegung in logischen Einheiten. */
    fun steer(dx: Float, dy: Float) {
        if (!steering || state != GS.PLAY || !player.alive) return
        inp.tx = clamp((inp.tx ?: player.x) + dx, 22f, W - 22)
        inp.ty = clamp((inp.ty ?: player.y) + dy, H - 240, H - 48)
    }

    fun pause() { if (state == GS.PLAY) state = GS.PAUSED }

    fun frame(dtIn: Float) {
        val dt = min(0.05f, dtIn)
        inp.ax = keyX; inp.ay = keyY
        inp.fire = fireHeld || steering || autofire
        inp.dash = Btn.DASH in pressed; inp.bomb = Btn.BOMB in pressed
        if (bot && state == GS.PLAY) botInput()
        val n = max(1, ceil(dt / 0.0125f).toInt())
        for (i in 0 until n) {
            update(dt / n)
            if (i == 0) { inp.dash = false; inp.bomb = false; pressed.clear() }
        }
    }

    /** Einfacher Autopilot, nur für automatisierte Tests. */
    private fun botInput() {
        val p = player
        var target = boss?.x ?: W / 2
        if (boss == null) {
            val divers = enemies.filter { it.state != ES.FORM && it.y > 0 && it.y < p.y }
            (divers.ifEmpty { enemies }).minByOrNull { abs(it.x - p.x) }?.let { target = it.x }
        }
        var dodge = 0
        for (b in eBullets) if (b.y < p.y && b.y > p.y - 140 && abs(b.x - p.x) < 26) dodge += if (b.x < p.x) 1 else -1
        inp.ax = when {
            dodge != 0 -> if (dodge > 0) 1f else -1f
            target < p.x - 8 -> -1f
            target > p.x + 8 -> 1f
            else -> 0f
        }
        inp.ay = if (p.y < H - 80) 1f else 0f
        inp.fire = true
    }

    // --- Ablauf --------------------------------------------------------------

    fun newGame() {
        score = 0; lives = 3; nextLife = 30000; newHi = false
        shots = 0; hits = 0; kills = 0
        player = Player(this)
        enemies.clear(); pBullets.clear(); eBullets.clear(); hazards.clear(); powerups.clear(); popups.clear()
        chain = 0; chainT = 0f; od = 0f; odT = 0f; boss = null; warp = 0f; overT = 0f
        inp.tx = null; inp.ty = null
        fx.clear()
        state = GS.PLAY
        beginWave(startWave)
        sfx.startMusic()
    }

    private fun intro(n: Int) = when {
        n % 5 == 0 -> "WARNUNG: KOLOSS IM ANFLUG"
        n == 2 -> "NEU: WEAVER – Zickzack-Sturzflug"
        n == 3 -> "NEU: WARDEN & GUARD – Vorsicht Traktorkegel!"
        n == 4 -> "NEU: BOMBER – Splitterminen"
        n == 6 -> "NEU: LANCER & SCHWARMKETTEN"
        n == 7 -> "Gegner weichen jetzt aus"
        n % 5 == 4 -> "Nächste Welle: KOLOSS"
        else -> "Bereit machen"
    }

    private fun beginWave(n: Int) {
        wave = n; d = Difficulty(n); waveT = 0f; waveDeaths = 0; phase = Phase.WAVE
        shots0 = shots; hits0 = hits
        hazards.clear(); groups.clear(); pending = 0
        director.reset()
        val isBoss = n % 5 == 0
        if (isBoss) {
            boss = Boss(this, n / 5); formation.reset(10); waveTotal = 1
            sfx.play(Snd.WARN)
        } else {
            boss = null
            groups = buildWave(this, n).toMutableList()
            pending = groups.sumOf { it.list.size }; waveTotal = pending
        }
        banner = Banner("WELLE $n", intro(n), if (isBoss) 3f else 2.6f)
        sfx.setBossMode(isBoss)
        sfx.setTempo(112 + min(n, 20) * 2.2f)
    }

    fun tick(text: String, t: Float) { ticker = Ticker(text, t) }
    private fun popup(x: Float, y: Float, s: String, c: Col = Col.WHITE, size: Float = 13f) { popups.add(Popup(x, y, s, c, size)) }

    private fun addScore(v: Int) {
        score += v
        if (score >= nextLife) {
            lives++; nextLife += if (nextLife < 50000) 50000 else 80000
            popup(player.x, player.y - 40, "EXTRA-LEBEN!", Col.CYAN, 18f)
            sfx.play(Snd.EXTRA_LIFE)
        }
    }

    // --- Geschosse -------------------------------------------------------------

    fun addEBullet(x: Float, y: Float, vx: Float, vy: Float, kind: BK = BK.ORB) {
        if (eBullets.size <= 420) eBullets.add(EBullet(x, y, vx, vy, if (kind == BK.RING) 4.5f else 4f, kind))
    }

    fun ringShot(x: Float, y: Float, n: Int, sp: Float) {
        val off = rnd() * TAU
        for (i in 0 until n) { val a = off + i / n.toFloat() * TAU; addEBullet(x, y, cos(a) * sp, sin(a) * sp, BK.RING) }
    }

    fun enemyShoot(x: Float, y: Float, n: Int = 1, spread: Float = 0.2f, spdMul: Float = 1f) {
        val p = player
        val sp = d.bulletSpeed * spdMul
        val px = p.x + p.vx * (hypot(p.x - x, p.y - y) / sp) * d.lead // Vorhalt
        val base = atan2(p.y - y, px - x)
        for (i in 0 until n) { val a = base + (i - (n - 1) / 2f) * spread; addEBullet(x, y, cos(a) * sp, sin(a) * sp) }
        sfx.play(Snd.ENEMY_SHOOT)
    }

    fun dropMine(e: Enemy) {
        eBullets.add(EBullet(e.x, e.y + 10, e.spd * cos(e.heading) * 0.15f, 70f, 7f, BK.MINE, rand(1.4f, 1.9f)))
    }

    private fun burstMine(m: EBullet) {
        ringShot(m.x, m.y, 8 + min(4, wave / 4), 165f)
        fx.ring(m.x, m.y, Col.ORANGE, 34f, 0.3f)
        fx.spark(m.x, m.y, Col.ORANGE, 6, 200f)
    }

    private fun addPBullet(x: Float, y: Float, a: Float, small: Boolean = false) {
        pBullets.add(PBullet(x, y, sin(a) * 920, -cos(a) * 920, if (small) 3f else 4f, if (odT > 0f) 1 else 0, small, a))
        shots++
    }

    private fun playerFire() {
        val p = player
        if (!p.alive || p.jam > 0f) return
        val od = odT > 0f
        if (p.fireCd <= 0f) {
            p.fireCd = WEAPON_CD[p.weapon] * (if (od) 0.55f else 1f)
            val pat = PATTERNS[p.weapon]
            for (i in pat.indices step 2) addPBullet(p.x + pat[i], p.y - 16, pat[i + 1])
            sfx.play(Snd.SHOOT)
        }
        if (p.drones > 0 && p.droneCd <= 0f) {
            p.droneCd = 0.3f * (if (od) 0.6f else 1f)
            for (i in 0 until p.drones) addPBullet(p.dx[i], p.dy[i] - 8, 0f, true)
        }
    }

    private fun dropEnemyActs() { for (h in hazards) h.owner?.endAct() }

    private fun useBomb() {
        val p = player
        if (!p.alive || p.bombs <= 0) return
        p.bombs--
        sfx.play(Snd.BOMB); haptic(Haptic.HEAVY)
        flash = 0.35f; shake = max(shake, 12f)
        fx.ring(p.x, p.y, Col.CYAN, 700f, 0.7f, 10f)
        fx.ring(p.x, p.y, Col.WHITE, 450f, 0.5f, 6f)
        for (b in eBullets) fx.spark(b.x, b.y, Col.CYAN, 2, 120f)
        eBullets.clear()
        dropEnemyActs()
        for (e in enemies) if (!e.dead && e.y > -10 && e.y < H) damageEnemy(e, 3)
        boss?.let { b ->
            if (b.vulnerable) {
                for (tu in b.turrets) if (tu.hp > 0f) damageTurret(b, tu, tu.max * 0.4f)
                damageBoss(b, b.maxHp * 0.06f)
            }
        }
        p.inv = max(p.inv, 0.6f)
    }

    private fun hitPlayer() {
        val p = player
        if (!p.alive || p.invulnerable || god) return
        if (p.shield) {
            p.shield = false; p.inv = 1.2f
            fx.ring(p.x, p.y, Col.CYAN, 70f, 0.4f, 4f); fx.spark(p.x, p.y, Col.CYAN, 14, 260f)
            sfx.play(Snd.ARMOR); haptic(Haptic.CLICK); popup(p.x, p.y - 30, "SCHILD WEG", Col.CYAN)
            return
        }
        p.alive = false
        lives--; waveDeaths++
        fx.explode(p.x, p.y, Col.ORANGE, true); fx.explode(p.x, p.y, Col.CYAN)
        sfx.play(Snd.PLAYER_DIE); haptic(Haptic.HEAVY)
        shake = 16f; flash = 0.15f
        p.drones = 0; p.weapon = max(1, p.weapon - 1)
        odT = 0f; od = 0f; chain = 0; respawnT = 2f
        if (lives <= 0) overT = 2.6f
    }

    private fun damageEnemy(e: Enemy, dmg: Int) {
        if (e.dead) return
        e.hp -= dmg; e.flash = 0.08f
        if (e.hp <= 0) killEnemy(e) else { sfx.play(Snd.ARMOR); fx.spark(e.x, e.y, e.type.col, 4, 160f) }
    }

    private fun killEnemy(e: Enemy) {
        e.dead = true; e.endAct()
        val diving = e.state != ES.FORM && e.state != ES.ENTER && e.state != ES.SETTLE
        var base = if (diving) e.type.dive else e.type.score
        if (e.elite) base = (base * 1.5f).roundToInt()
        chain++; chainT = 2.2f
        val mult = multiplier()
        var pts = base * mult
        if (e.type == EType.COMMANDER && diving) {
            val esc = enemies.count { it.leader === e && it.state == ES.ESCORT }
            if (esc > 0) { pts += 400 * esc; popup(e.x, e.y - 22, "ESKORTE GESPRENGT", Col.ORANGE, 12f) }
        }
        addScore(pts)
        popup(e.x, e.y, pts.toString(), if (mult > 1) Col.ORANGE else Col.WHITE, if (mult > 1) 14f else 12f)
        fx.explode(e.x, e.y, e.type.col, e.type == EType.WARDEN || e.type == EType.COMMANDER)
        sfx.play(Snd.EXPLODE)
        shake = max(shake, 2.5f); kills++
        if (odT <= 0f) {
            od = min(1f, od + if (diving) 0.06f else 0.035f)
            if (od >= 1f) {
                odT = 7f; sfx.play(Snd.OVERDRIVE); haptic(Haptic.CLICK); tick("OVERDRIVE!", 1.5f)
                fx.ring(player.x, player.y, Col.ORANGE, 120f, 0.5f, 6f)
            }
        }
        if (e.loot.isNotEmpty()) { // Beute zurückholen
            for (l in e.loot) powerups.add(PowerUp(e.x + rand(-20f, 20f), e.y, l))
            val bonus = 1000 * e.loot.size
            addScore(bonus)
            popup(e.x, e.y - 24, "ZURÜCKGEHOLT! +$bonus", Col.CYAN, 14f)
            sfx.play(Snd.REGAIN)
        } else if (!e.noSlot) {
            val chance = (if (e.elite) 0.22f else 0.04f) + (if (diving) 0.02f else 0f) + (if (e.type == EType.WARDEN) 0.12f else 0f)
            if (rnd() < chance) powerups.add(PowerUp(e.x, e.y, weightedPick(DROPS)!!))
        }
    }

    fun multiplier() = min(8, 1 + chain / 5)

    private fun damageTurret(b: Boss, tu: Boss.Turret, dmg: Float) {
        tu.hp -= dmg; tu.flash = 0.08f
        if (tu.hp > 0f) return
        fx.explode(b.x + tu.dx, b.y + tu.dy, Col.ORANGE, true); sfx.play(Snd.EXPLODE_BIG)
        addScore(1500); popup(b.x + tu.dx, b.y + tu.dy, "1500", Col.ORANGE, 15f)
        shake = 8f
        if (b.turretsAlive == 0) tick("KERNSCHILD AUSGEFALLEN", 1.6f)
    }

    private fun damageBoss(b: Boss, dmg: Float) {
        if (b.dying > 0f || b.dead) return
        b.hp -= if (b.turretsAlive > 0) dmg * 0.5f else dmg
        b.flash = 0.06f
        if (b.hp > 0f) return
        b.hp = 0f; b.dying = 2.2f
        for (h in hazards) h.dead = true
        val pts = 5000 * b.level
        addScore(pts)
        popup(b.x, b.y - 60, "KOLOSS VERNICHTET +$pts", Col.ORANGE, 18f)
        for (e in enemies) if (!e.dead) { e.dead = true; fx.explode(e.x, e.y, Col.CYAN) }
        eBullets.clear()
        powerups.add(PowerUp(b.x - 30, b.y, PUp.WEAPON))
        powerups.add(PowerUp(b.x + 30, b.y, listOf(PUp.SHIELD, PUp.DRONE, PUp.BOMB).random()))
    }

    private fun collect(u: PowerUp) {
        val p = player
        val used = when (u.type) {
            PUp.WEAPON -> if (p.weapon < 5) { p.weapon++; true } else false
            PUp.SHIELD -> { p.shield = true; true }
            PUp.DRONE -> if (p.drones < 2) { p.drones++; true } else false
            PUp.BOMB -> if (p.bombs < 3) { p.bombs++; true } else false
        }
        if (!used) addScore(2500)
        popup(p.x, p.y - 34, if (used) u.type.title else "+2500", u.type.col, 14f)
        fx.ring(p.x, p.y, u.type.col, 50f, 0.35f, 3f)
        sfx.play(Snd.POWERUP); haptic(Haptic.TICK)
    }

    // --- Gefahrenzonen -----------------------------------------------------------

    private fun updateHazards(dt: Float) {
        val p = player
        for (h in hazards) {
            if (h.dead) continue
            h.t += dt
            when (h.kind) {
                HK.BEAM -> {
                    val o = h.owner!!
                    if (o.dead) { h.dead = true; continue }
                    h.x = o.x; h.y = o.y + 14; h.placed = true
                    if (h.t >= h.charge && !h.fired) { h.fired = true; sfx.play(Snd.BEAM); shake = max(shake, 4f) }
                    if (h.fired && h.t < h.dur - 0.05f && p.alive && p.y > h.y && abs(p.x - h.x) < 10 + p.r) hitPlayer()
                    if (h.t >= h.dur) h.dead = true
                }
                HK.TETHER -> {
                    val o = h.owner!!
                    if (o.dead) { h.dead = true; continue }
                    h.x = o.x; h.y = o.y + 12; h.placed = true
                    if (h.t > 0.45f && !h.done && p.alive && !p.invulnerable && p.y > h.y && abs(p.x - h.x) < 10 + (p.y - h.y) * 0.17f) {
                        h.exposure += dt
                        p.x = lerp(p.x, h.x, min(1f, dt * 1.2f)) // leichter Sog
                        if (h.exposure > 0.42f) steal(h, o)
                    }
                    if (h.t >= h.dur) h.dead = true
                }
                HK.SWEEP -> {
                    val b = boss
                    if (b == null || b.dead || b.dying > 0f) { h.dead = true; continue }
                    h.x = b.x; h.y = b.y + 10; h.placed = true
                    val k = clamp((h.t - h.charge) / h.dur, 0f, 1f)
                    h.a = lerp(h.a0, h.a1, k * k * (3 - 2 * k))
                    if (h.t >= h.charge && !h.fired) { h.fired = true; sfx.play(Snd.BEAM) }
                    if (h.fired && p.alive) {
                        val dx = p.x - h.x; val dy = p.y - h.y
                        val along = dx * cos(h.a) + dy * sin(h.a)
                        if (along > 0 && abs(-dx * sin(h.a) + dy * cos(h.a)) < 9 + p.r) hitPlayer()
                    }
                    if (h.t >= h.charge + h.dur) h.dead = true
                }
            }
        }
        hazards.removeAll { it.dead }
    }

    private fun steal(h: Hazard, o: Enemy) {
        val p = player
        h.done = true; h.t = max(h.t, h.dur - 0.25f)
        val what = when {
            p.weapon > 1 -> { p.weapon--; o.loot += PUp.WEAPON; "WAFFE GESTOHLEN!" }
            p.drones > 0 -> { p.drones--; o.loot += PUp.DRONE; "DROHNE GESTOHLEN!" }
            p.shield -> { p.shield = false; o.loot += PUp.SHIELD; "SCHILD GESTOHLEN!" }
            else -> { p.jam = 2.2f; "WAFFEN GESTÖRT!" }
        }
        popup(p.x, p.y - 36, what, Col.ORANGE, 15f)
        sfx.play(Snd.STEAL); haptic(Haptic.CLICK)
        fx.spark(p.x, p.y, Col.ORANGE, 14, 260f)
        if (o.loot.isNotEmpty()) tick("WARDEN ABSCHIESSEN = BEUTE ZURÜCK", 2.2f)
    }

    // --- Update --------------------------------------------------------------------

    private fun update(dt: Float) {
        if (state == GS.PAUSED) { // eingefroren
            if (Btn.TAP in pressed || Btn.PAUSE in pressed) state = GS.PLAY
            return
        }
        t += dt
        fx.update(dt)
        shake = max(0f, shake - dt * 30); flash = max(0f, flash - dt)
        for (p in popups) p.t += dt
        popups.removeAll { it.t >= 1.1f }
        ticker?.let { it.t -= dt; if (it.t <= 0f) ticker = null }
        banner?.let { it.t += dt; if (it.t > it.dur) banner = null }

        if (state == GS.TITLE) {
            if (Btn.TAP in pressed) { sfx.play(Snd.SELECT); newGame() }
            return
        }
        if (state == GS.OVER) {
            overT += dt
            if (overT > 1.2f && Btn.TAP in pressed) { sfx.play(Snd.SELECT); newGame() }
            return
        }
        if (Btn.PAUSE in pressed) { state = GS.PAUSED; return }
        if (Btn.AUTOFIRE in pressed) { autofire = !autofire; tick(if (autofire) "AUTOFEUER AN" else "AUTOFEUER AUS", 1f) }
        waveT += dt
        val p = player

        if (p.alive) {
            p.update(dt, inp)
            if (inp.fire) playerFire()
            if (inp.bomb) useBomb()
        } else {
            respawnT -= dt
            if (lives <= 0) {
                overT -= dt
                if (overT <= 0f) { gameOver(); return }
            } else if (respawnT <= 0f) {
                p.reset()
                inp.tx = null; inp.ty = null
                eBullets.clear()
                dropEnemyActs()
            }
        }
        if (odT > 0f) { odT -= dt; od = max(0f, odT / 7); if (odT <= 0f) od = 0f }
        if (chainT > 0f) { chainT -= dt; if (chainT <= 0f) chain = 0 }

        // Gruppen einfliegen lassen
        for (gr in groups) while (gr.idx < gr.list.size && waveT >= gr.nextT) {
            val e = gr.list[gr.idx]
            e.setPath(entryPath(gr.path, gr.mirror, Pt(formation.x(e.col), formation.y(e.row))))
            if (rnd() < d.entryFire) e.entryShotAt = rand(0.25f, 0.6f)
            enemies.add(e)
            gr.idx++; gr.nextT += 0.12f; pending--
        }
        groups.removeAll { it.idx >= it.list.size }

        formation.update(dt, pending == 0 && enemies.none { it.state == ES.ENTER || it.state == ES.SETTLE })
        if (phase == Phase.WAVE) director.update(dt)
        for (e in enemies) e.update(dt)
        boss?.update(dt)
        if (d.dodge > 0f) dodgeShots()

        for (b in pBullets) { b.x += b.vx * dt; b.y += b.vy * dt }
        // Index statt Iterator: explodierende Minen hängen neue Geschosse an
        var i = 0
        while (i < eBullets.size) {
            val b = eBullets[i++]
            b.t += dt; b.x += b.vx * dt; b.y += b.vy * dt
            if (b.kind == BK.MINE) {
                b.vx *= 1 - dt; b.vy = lerp(b.vy, 30f, dt)
                if (p.alive && d2(b.x, b.y, p.x, p.y) < 85 * 85) b.fuse = min(b.fuse, b.t + 0.25f)
                if (b.t >= b.fuse) { b.dead = true; burstMine(b) }
            }
        }

        updateHazards(dt)
        collisions()
        pBullets.removeAll { it.dead || it.y <= -30 || it.x <= -20 || it.x >= W + 20 }
        eBullets.removeAll { it.dead || it.y >= H + 20 || it.y <= -40 || it.x <= -30 || it.x >= W + 30 }

        for (u in powerups) {
            u.t += dt; u.y += 75 * dt; u.x += sin(u.t * 2.5f) * 30 * dt
            if (p.alive && d2(u.x, u.y, p.x, p.y) < 26 * 26) { u.dead = true; collect(u) }
        }
        powerups.removeAll { it.dead || it.y >= H + 30 }
        enemies.removeAll { it.dead }

        if (phase == Phase.WAVE) {
            if (warp > 0f) warp = max(0f, warp - dt * 0.9f)
            if (boss?.dead != false && pending == 0 && enemies.isEmpty() && lives > 0) waveCleared()
        } else {
            clearT -= dt
            warp = if (clearT < 2.2f) clamp((2.2f - clearT) / 0.8f, 0f, 1f) else 0f
            if (clearT <= 0f) beginWave(wave + 1)
        }
    }

    private fun dodgeShots() { // ab Welle 5
        for (e in enemies) {
            if (e.dead || e.jukeCd > 0f || (e.state != ES.DIVE && e.state != ES.ESCORT)) continue
            for (b in pBullets) if (b.y > e.y && b.y - e.y < 110 && abs(b.x - e.x) < 22) {
                e.jukeCd = 0.55f
                if (rnd() < d.dodge) e.jukeV = (if (b.x < e.x) 1 else -1) * rand(230f, 310f)
                break
            }
        }
    }

    private fun waveCleared() {
        phase = Phase.CLEAR; clearT = 3.6f
        val s = shots - shots0
        val acc = if (s > 0) (hits - hits0).toFloat() / s else 0f
        val bonus = (acc * 20).roundToInt() * 100
        var sub = "TREFFERQUOTE ${(acc * 100).roundToInt()}%  +$bonus"
        addScore(bonus)
        if (waveDeaths == 0) { addScore(2000); sub += "   UNVERSEHRT +2000" }
        banner = Banner(if (boss != null) "KOLOSS BESIEGT" else "WELLE GESCHAFFT", sub, 2.4f)
        eBullets.clear()
        sfx.play(Snd.WAVE_CLEAR)
    }

    private fun gameOver() {
        state = GS.OVER; overT = 0f; warp = 0f
        if (score > hi) { hi = score; newHi = true; saveHi(hi) }
        sfx.stopMusic()
    }

    private fun collisions() {
        val p = player
        for (b in pBullets) {
            if (b.dead) continue
            for (e in enemies) {
                if (e.dead || e.y < -20 || b.hit === e) continue
                val rr = e.r + b.r
                if (d2(b.x, b.y, e.x, e.y) < rr * rr) {
                    hits++
                    damageEnemy(e, 1)
                    fx.spark(b.x, b.y, Col.CYAN, 3, 150f, PIF / 2, 1.6f)
                    if (b.pierce > 0) { b.pierce--; b.hit = e } else { b.dead = true; break }
                }
            }
            if (b.dead) continue
            for (m in eBullets) {
                if (m.kind != BK.MINE || m.dead || d2(b.x, b.y, m.x, m.y) >= (m.r + b.r) * (m.r + b.r)) continue
                m.dead = true; b.dead = true; hits++
                addScore(30); fx.explode(m.x, m.y, Col.ORANGE); sfx.play(Snd.HIT)
                break
            }
            if (b.dead) continue
            val bo = boss
            if (bo != null && bo.vulnerable) {
                val part = bo.hitTest(b) ?: continue
                b.dead = true
                if (part == Boss.Part.HULL) { fx.spark(b.x, b.y, Col.TAUPE, 2, 120f); continue }
                hits++; sfx.play(Snd.HIT)
                fx.spark(b.x, b.y, if (part == Boss.Part.CORE && bo.turretsAlive > 0) Col.CYAN else Col.ORANGE, 3, 160f)
                if (part == Boss.Part.CORE) damageBoss(bo, 1f)
                else damageTurret(bo, bo.turrets[if (part == Boss.Part.TURRET_L) 0 else 1], 1f)
            }
        }
        if (!p.alive || god) return
        for (b in eBullets) {
            if (b.dead || p.invulnerable || d2(b.x, b.y, p.x, p.y) >= (b.r + p.r) * (b.r + p.r)) continue
            b.dead = true; hitPlayer()
            if (!p.alive) return
        }
        for (e in enemies) { // Rammen
            if (e.dead || e.state == ES.FORM || p.invulnerable) continue
            val rr = e.r * 0.75f + p.r + 4
            if (d2(e.x, e.y, p.x, p.y) < rr * rr) {
                killEnemy(e); hitPlayer()
                if (!p.alive) return
            }
        }
    }

    private companion object {
        val DROPS = listOf(PUp.WEAPON to 40f, PUp.SHIELD to 22f, PUp.DRONE to 18f, PUp.BOMB to 16f)
        val WEAPON_CD = floatArrayOf(0f, 0.17f, 0.155f, 0.14f, 0.13f, 0.12f)
        // je Waffenstufe: x-Versatz, Winkel, x-Versatz, Winkel, ...
        val PATTERNS = arrayOf(
            floatArrayOf(),
            floatArrayOf(0f, 0f),
            floatArrayOf(-6f, 0f, 6f, 0f),
            floatArrayOf(-6f, 0f, 6f, 0f, -11f, -0.13f, 11f, 0.13f),
            floatArrayOf(0f, 0f, -9f, 0f, 9f, 0f, -12f, -0.14f, 12f, 0.14f),
            floatArrayOf(0f, 0f, -9f, 0f, 9f, 0f, -12f, -0.12f, 12f, 0.12f, -15f, -0.27f, 15f, 0.27f),
        )
    }
}
