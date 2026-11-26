'use strict';
// ---------------------------------------------------------------------------
// Spieler, Gegner, Boss
// ---------------------------------------------------------------------------

const ETYPES = {
  mite:      { hp: 1, r: 13, score: 50,  dive: 100, color: 'cyan',   name: 'MITE',      desc: 'Sturzflug & Schwarm' },
  dart:      { hp: 1, r: 13, score: 80,  dive: 160, color: 'orange', name: 'DART',      desc: 'Tiefflug mit Salven' },
  weaver:    { hp: 1, r: 13, score: 100, dive: 200, color: 'teal',   name: 'WEAVER',    desc: 'Zickzack-Sturz' },
  guard:     { hp: 3, r: 15, score: 150, dive: 300, color: 'taupe',  name: 'GUARD',     desc: 'Gepanzert, Fächerfeuer' },
  bomber:    { hp: 2, r: 16, score: 150, dive: 300, color: 'teal',   name: 'BOMBER',    desc: 'Legt Splitterminen' },
  lancer:    { hp: 2, r: 14, score: 200, dive: 400, color: 'cyan',   name: 'LANCER',    desc: 'Strahl nach Warnlinie' },
  warden:    { hp: 3, r: 17, score: 300, dive: 600, color: 'orange', name: 'WARDEN',    desc: 'Kegel stiehlt Waffen' },
  commander: { hp: 2, r: 18, score: 250, dive: 500, color: 'orange', name: 'COMMANDER', desc: 'Führt Eskorten an' },
};

// ---------------------------------------------------------------------------
class Player {
  constructor() {
    this.weapon = 1; this.drones = 0; this.bombs = 1;
    this.dpos = [{ x: W / 2, y: H }, { x: W / 2, y: H }];
    this.reset();
  }
  reset() {
    this.x = W / 2; this.y = H - 90; this.vx = 0; this.vy = 0;
    this.r = 5; this.alive = true; this.inv = 2.5;
    this.fireCd = 0; this.droneCd = 0;
    this.dashT = 0; this.dashCd = 0; this.dashDir = 0;
    this.tilt = 0; this.shield = 0; this.jam = 0;
    this.ghosts = [];
  }
  update(dt, inp) {
    const sp = 340;
    const ax = (inp.right ? 1 : 0) - (inp.left ? 1 : 0);
    const ay = (inp.down ? 1 : 0) - (inp.up ? 1 : 0);
    let tvx, tvy;
    if (inp.tx !== null) {
      tvx = clamp((inp.tx - this.x) * 12, -sp * 1.4, sp * 1.4);
      tvy = clamp((inp.ty - this.y) * 12, -sp * 1.2, sp * 1.2);
    } else {
      tvx = ax * sp; tvy = ay * sp * 0.8;
    }
    const k = Math.min(1, dt * 14);
    this.vx = lerp(this.vx, tvx, k);
    this.vy = lerp(this.vy, tvy, k);

    this.dashCd -= dt;
    if (inp.dash && this.dashCd <= 0) {
      this.dashDir = ax || Math.sign(this.vx) || (this.x < W / 2 ? 1 : -1);
      this.dashT = 0.17; this.dashCd = 0.9;
      Sfx.dash();
    }
    if (this.dashT > 0) {
      this.dashT -= dt;
      this.vx = this.dashDir * 980;
      this.ghosts.push({ x: this.x, y: this.y, life: 0.25, tilt: this.tilt });
    }
    for (const g of this.ghosts) g.life -= dt;
    this.ghosts = this.ghosts.filter((g) => g.life > 0);

    this.x = clamp(this.x + this.vx * dt, 22, W - 22);
    this.y = clamp(this.y + this.vy * dt, H - 240, H - 48);
    this.tilt = lerp(this.tilt, clamp(this.vx / sp, -1.5, 1.5) * 0.32, Math.min(1, dt * 10));
    this.inv = Math.max(0, this.inv - dt);
    this.jam = Math.max(0, this.jam - dt);
    this.fireCd -= dt; this.droneCd -= dt;

    for (let i = 0; i < 2; i++) {
      const tx = this.x + (i ? 36 : -36), ty = this.y + 12;
      const p = this.dpos[i];
      p.x = lerp(p.x, tx, Math.min(1, dt * 9));
      p.y = lerp(p.y, ty, Math.min(1, dt * 9));
    }
  }
  get invulnerable() { return this.inv > 0 || this.dashT > 0; }
  draw(ctx, t) {
    for (const g of this.ghosts) drawSpr(ctx, SPR.player[0], g.x, g.y, g.tilt * 0.6, 1, g.life * 1.6 * 0.5);
    // Triebwerksflamme
    ctx.save();
    ctx.globalCompositeOperation = 'lighter';
    const fl = 10 + Math.sin(t * 40) * 3 + (this.vy < -50 ? 8 : 0);
    drawDot(ctx, DOT.orange, this.x, this.y + 18, 9);
    ctx.globalAlpha = 0.85;
    ctx.drawImage(BOLT.orange, this.x - 5, this.y + 12, 10, fl * 2);
    ctx.restore();
    const blink = this.inv > 0 && Math.floor(t * 18) % 2 === 0;
    drawSpr(ctx, SPR.player[0], this.x, this.y, this.tilt * 0.6, 1, blink ? 0.35 : 1);
    // Trefferzone sichtbar machen (kleiner Kern)
    ctx.save();
    ctx.globalCompositeOperation = 'lighter';
    drawDot(ctx, DOT.white, this.x, this.y + 2, 4);
    ctx.restore();
    for (let i = 0; i < this.drones; i++) {
      const p = this.dpos[i];
      drawSpr(ctx, SPR.drone[0], p.x, p.y, Math.sin(t * 3 + i) * 0.15, 1);
    }
    if (this.shield > 0) {
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      ctx.strokeStyle = PAL.cyan; ctx.globalAlpha = 0.5 + 0.25 * Math.sin(t * 8);
      ctx.lineWidth = 2; ctx.shadowColor = PAL.cyan; ctx.shadowBlur = 12;
      ctx.beginPath(); ctx.arc(this.x, this.y, 27, 0, TAU); ctx.stroke();
      ctx.restore();
    }
    if (this.jam > 0) {
      ctx.save();
      ctx.fillStyle = PAL.orange; ctx.font = `800 11px ${FONT}`; ctx.textAlign = 'center';
      ctx.globalAlpha = 0.6 + 0.4 * Math.sin(t * 20);
      ctx.fillText('GESTÖRT', this.x, this.y + 40);
      ctx.restore();
    }
  }
}

// ---------------------------------------------------------------------------
class Enemy {
  constructor(type, col, row) {
    const d = ETYPES[type];
    this.type = type; this.def = d; this.col = col; this.row = row;
    this.hp = d.hp; this.r = d.r;
    this.x = -200; this.y = -200; this.heading = Math.PI / 2; this.spd = 0;
    this.state = 'enter'; this.flash = 0; this.anim = Math.random() * 10;
    this.fireQ = []; this.loot = []; this.elite = false;
    this.jukeV = 0; this.jukeCd = 0; this.dead = false;
    this.leader = null; this.escortOff = null; this.noSlot = false;
    this.delay = 0; this.mineT = 0; this.act = null;
  }
  makeElite() { this.elite = true; this.hp += 1; }
  slot() { return Formation.pos(this.col, this.row); }

  setPath(pts) {
    this.path = pts; this.cum = [0];
    for (let i = 1; i < pts.length; i++) this.cum.push(this.cum[i - 1] + Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y));
    this.pd = 0; this.pi = 0; this.state = 'enter';
    this.x = pts[0].x; this.y = pts[0].y;
  }

  update(dt) {
    this.anim += dt;
    this.flash = Math.max(0, this.flash - dt);
    this.jukeCd -= dt;
    const D = G.D;
    switch (this.state) {
      case 'enter': {
        const total = this.cum[this.cum.length - 1];
        this.spd = 330 * Math.min(1.35, D.speedMul);
        this.pd += this.spd * dt;
        if (this.pd >= total) { this.state = 'settle'; break; }
        while (this.pi < this.path.length - 2 && this.cum[this.pi + 1] < this.pd) this.pi++;
        const a = this.path[this.pi], b = this.path[this.pi + 1];
        const seg = this.cum[this.pi + 1] - this.cum[this.pi];
        const u = seg > 0 ? (this.pd - this.cum[this.pi]) / seg : 0;
        this.x = lerp(a.x, b.x, u); this.y = lerp(a.y, b.y, u);
        this.heading = Math.atan2(b.y - a.y, b.x - a.x);
        if (this.entryShot && this.pd > total * this.entryShot.at && !this.entryShot.done) {
          this.entryShot.done = true;
          if (this.y < G.player.y - 160) enemyShoot(this.x, this.y, 1, 0, 0.85);
        }
        break;
      }
      case 'settle': case 'return': {
        const s = this.slot();
        const dist = Math.hypot(s.x - this.x, s.y - this.y);
        const want = Math.atan2(s.y - this.y, s.x - this.x);
        if (dist < 40) {
          const k = Math.min(1, dt * 7);
          this.x = lerp(this.x, s.x, k); this.y = lerp(this.y, s.y, k);
          this.heading = rotToward(this.heading, Math.PI / 2, dt * 6);
          if (dist < 2.5) { this.state = 'form'; }
        } else {
          this.heading = rotToward(this.heading, want, dt * 7);
          const sp = 260 * D.speedMul;
          this.x += Math.cos(this.heading) * sp * dt;
          this.y += Math.sin(this.heading) * sp * dt;
        }
        break;
      }
      case 'form': {
        const s = this.slot();
        this.x = s.x; this.y = s.y + Math.sin(this.anim * 2 + this.col) * 1.5;
        this.heading = rotToward(this.heading, Math.PI / 2, dt * 6);
        break;
      }
      case 'dive': {
        if (this.delay > 0) { // Kette: wartet in der Formation
          this.delay -= dt;
          if (!this.noSlot) { const s = this.slot(); this.x = s.x; this.y = s.y; }
          if (this.delay <= 0) this.nextStep();
          break;
        }
        this.updateDive(dt);
        break;
      }
      case 'escort': {
        const L = this.leader;
        if (!L || L.dead) { startDive(this, TACTICS.kamikazePlan(this)); break; }
        if (L.state !== 'dive') { this.state = 'exit'; break; }
        const tx = L.x + this.escortOff.x, ty = L.y + this.escortOff.y;
        const k = Math.min(1, dt * 6);
        this.x = lerp(this.x, tx, k); this.y = lerp(this.y, ty, k);
        this.heading = L.heading; this.spd = L.spd;
        break;
      }
      case 'exit': {
        const sp = Math.max(this.spd, 260);
        this.x += Math.cos(this.heading) * sp * dt;
        this.y += Math.sin(this.heading) * sp * dt;
        break;
      }
    }
    // Ausweichmanöver (nur im Angriff)
    if (this.jukeV) {
      this.x += this.jukeV * dt;
      this.jukeV *= Math.exp(-6 * dt);
      if (Math.abs(this.jukeV) < 5) this.jukeV = 0;
    }
    // Offscreen -> zurück in die Formation (oben einfliegen)
    if (this.state === 'dive' || this.state === 'exit' || this.state === 'escort') {
      if (this.x < -70 || this.x > W + 70 || this.y < -80 || this.y > H + 60) {
        if (this.state === 'dive' && this.step < this.plan.length - 1 && this.y < H + 60 && this.y > -80) {
          // seitlich kurz raus während eines Manövers: einfach weiter
        } else if (this.noSlot) {
          this.dead = true; this.silent = true;
        } else {
          this.endAct();
          const s = this.slot();
          this.x = clamp(s.x + rand(-60, 60), 20, W - 20); this.y = -40;
          this.heading = Math.PI / 2; this.state = 'return';
          this.leader = null;
        }
      }
    }
    // Feuerwarteschlange
    for (const f of this.fireQ) {
      f.t -= dt;
      if (f.t <= 0) {
        f.done = true;
        if (this.y > -10 && this.y < G.player.y - 70) enemyShoot(this.x, this.y + 8, f.n, f.spread, f.spd);
      }
    }
    if (this.fireQ.length) this.fireQ = this.fireQ.filter((f) => !f.done);
  }

  queueFire(count, gap = 0.2, n = 1, spread = 0.2, spd = 1) {
    const mul = G.D.fireMul;
    const extra = Math.random() < (mul - 1) * 0.5 ? 1 : 0;
    for (let i = 0; i < count + extra; i++) this.fireQ.push({ t: i * gap / Math.min(1.5, mul), n, spread, spd });
  }

  nextStep() {
    this.step++;
    this.arrived = false;
    if (this.step >= this.plan.length) { this.state = 'exit'; this.endAct(); return; }
    const st = this.plan[this.step];
    this.stT = 0;
    this.tgt = st.to ? resolveTarget(st.to, this) : { x: this.x, y: this.y };
    if (st.fire) this.queueFire(st.fire, st.fireGap || 0.2, st.n || 1, st.spread || 0.22);
    if (st.act === 'mines') this.mineT = 0.25;
  }

  updateDive(dt) {
    const st = this.plan[this.step];
    if (!st) { this.state = 'exit'; return; }
    this.stT += dt;
    const D = G.D;
    if (!this.arrived) {
      if (st.track) this.tgt = resolveTarget(st.to, this);
      const tx = this.tgt.x, ty = this.tgt.y;
      const dx = tx - this.x, dy = ty - this.y, dist = Math.hypot(dx, dy);
      const want = Math.atan2(dy, dx);
      const sp = (st.speed || 250) * D.speedMul;
      this.spd = lerp(this.spd, sp, Math.min(1, dt * 3));
      let turn = (st.turn || 3) * (st.track ? Math.min(1.3, D.speedMul) : 1);
      if (dist < this.spd / turn * 1.3 && angDiff(this.heading, want) > 1.4) turn *= 2.2;
      this.heading = rotToward(this.heading, want, turn * dt);
      this.x += Math.cos(this.heading) * this.spd * dt;
      this.y += Math.sin(this.heading) * this.spd * dt;
      if (st.act === 'mines') {
        this.mineT -= dt;
        if (this.mineT <= 0 && this.y > 40 && this.y < H * 0.6) { dropMine(this); this.mineT = Math.max(0.28, 0.5 / D.fireMul); }
      }
      const reach = Math.max(16, this.spd * 0.09);
      const untilY = st.untilY !== undefined ? (typeof st.untilY === 'function' ? st.untilY() : st.untilY) : null;
      if (dist < reach || this.stT > (st.time || 2.6) || (untilY !== null && this.y >= untilY)) {
        if (st.wait) {
          this.arrived = true; this.holdT = 0;
          if (st.act === 'beam' || st.act === 'tether') this.startAct(st.act, st.wait);
        } else {
          this.nextStep();
        }
      }
    } else {
      this.holdT += dt;
      this.spd = lerp(this.spd, 0, Math.min(1, dt * 6));
      this.x += Math.cos(this.heading) * this.spd * dt;
      this.y += Math.sin(this.heading) * this.spd * dt;
      this.heading = rotToward(this.heading, Math.PI / 2, dt * 6);
      if (this.holdT >= st.wait) { this.endAct(); this.nextStep(); }
    }
  }

  startAct(kind, dur) {
    this.endAct();
    if (kind === 'beam') {
      this.act = { kind: 'beam', owner: this, t: 0, charge: Math.max(0.6, 1.0 - G.wave * 0.02), dur, fired: false };
      Sfx.charge();
    } else if (kind === 'tether') {
      this.act = { kind: 'tether', owner: this, t: 0, dur, exposure: 0, done: false };
      Sfx.tether();
    }
    if (this.act) G.hazards.push(this.act);
  }
  endAct() { if (this.act) { this.act.dead = true; this.act = null; } }

  draw(ctx) {
    const frame = Math.floor(this.anim * 3) % 2;
    const spr = this.flash > 0 ? SPRF[this.type][frame] : SPR[this.type][frame];
    const rot = this.heading + Math.PI / 2;
    if (this.elite) {
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      ctx.globalAlpha = 0.35 + 0.15 * Math.sin(this.anim * 6);
      drawDot(ctx, DOT.cyan, this.x, this.y, this.r * 2.2);
      ctx.restore();
    }
    if (this.loot.length) {
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      ctx.globalAlpha = 0.5 + 0.3 * Math.sin(this.anim * 10);
      drawDot(ctx, DOT.orange, this.x, this.y, this.r * 2.6);
      ctx.restore();
    }
    drawSpr(ctx, spr, this.x, this.y, rot, 1);
  }
}

function resolveTarget(to, e) {
  return typeof to === 'function' ? to(e) : to;
}

// ---------------------------------------------------------------------------
// Formation: schwingt seitlich, "atmet" sobald vollständig
// ---------------------------------------------------------------------------
const Formation = {
  t: 0, ox: 0, spread: 1, breathe: 0, cols: 10,
  reset(cols) { this.t = 0; this.ox = 0; this.spread = 1; this.breathe = 0; this.cols = cols; },
  update(dt, assembled) {
    this.t += dt;
    this.breathe = lerp(this.breathe, assembled ? 1 : 0, Math.min(1, dt * 0.8));
    this.ox = Math.sin(this.t * 0.55) * 34 * (1 - this.breathe * 0.6);
    this.spread = 1 + 0.085 * Math.sin(this.t * 1.25) * this.breathe;
  },
  pos(col, row) {
    const sx = 44 * this.spread, sy = 40 * (1 + (this.spread - 1) * 0.5);
    return { x: W / 2 + this.ox + (col - (this.cols - 1) / 2) * sx, y: 108 + row * sy };
  },
};

// ---------------------------------------------------------------------------
// Boss "KOLOSS"
// ---------------------------------------------------------------------------
class Boss {
  constructor(level) {
    this.level = level;
    this.x = W / 2; this.y = -160; this.ty = 150;
    this.maxHp = 200 + level * 100; this.hp = this.maxHp;
    const thp = 35 + level * 15;
    this.turrets = [{ dx: -84, dy: 20, hp: thp, max: thp, cd: 1.2, flash: 0 }, { dx: 84, dy: 20, hp: thp, max: thp, cd: 1.8, flash: 0 }];
    this.t = 0; this.phase = 1; this.entering = true; this.dead = false; this.dying = 0;
    this.r = 40; this.flash = 0; this.spiralA = 0; this.spiralOn = 0;
    this.cd = { aim: 2.2, ring: 3.5, sweep: 6, spiral: 4, summon: 5 };
    this.sweep = null;
  }
  get turretsAlive() { return this.turrets.filter((t) => t.hp > 0).length; }
  update(dt) {
    this.t += dt;
    this.flash = Math.max(0, this.flash - dt);
    for (const tu of this.turrets) tu.flash = Math.max(0, tu.flash - dt);
    if (this.dying > 0) {
      this.dying -= dt;
      if (Math.random() < dt * 14) {
        const px = this.x + rand(-110, 110), py = this.y + rand(-40, 45);
        FX.explode(px, py, pick(['orange', 'cyan', 'teal']), Math.random() < 0.3);
        Sfx.explode(Math.random() < 0.3);
        G.shake = Math.max(G.shake, 6);
      }
      if (this.dying <= 0) {
        this.dead = true;
        FX.explode(this.x, this.y, 'orange', true); FX.explode(this.x, this.y, 'cyan', true);
        FX.ring(this.x, this.y, 'white', 260, 0.8, 8);
        G.shake = 18; Sfx.explode(true);
      }
      return;
    }
    if (this.entering) {
      this.y = lerp(this.y, this.ty, Math.min(1, dt * 1.2));
      if (Math.abs(this.y - this.ty) < 3) this.entering = false;
      return;
    }
    const frac = this.hp / this.maxHp;
    const newPhase = frac < 0.3 ? 3 : (frac < 0.62 || this.turretsAlive === 0) ? 2 : 1;
    if (newPhase !== this.phase) {
      this.phase = newPhase;
      G.ticker = { text: newPhase === 2 ? 'KOLOSS: PHASE 2' : 'KOLOSS: LETZTE PHASE', t: 2 };
      FX.ring(this.x, this.y, 'orange', 160, 0.6, 6);
      Sfx.warn();
    }
    const amp = this.phase === 1 ? 130 : 165;
    this.x = W / 2 + Math.sin(this.t * (0.4 + this.phase * 0.08)) * amp;
    this.y = this.ty + Math.sin(this.t * 0.9) * 14;
    const D = G.D;
    for (const k in this.cd) this.cd[k] -= dt;

    // Türme
    for (const tu of this.turrets) {
      if (tu.hp <= 0) continue;
      tu.cd -= dt;
      if (tu.cd <= 0) {
        tu.cd = (this.phase === 1 ? 1.3 : 1.0) / D.fireMul + rand(0, 0.4);
        enemyShoot(this.x + tu.dx, this.y + tu.dy + 14, this.phase === 1 ? 1 : 2, 0.25, 0.9);
      }
    }
    // gezielter Fächer
    if (this.cd.aim <= 0) {
      this.cd.aim = (this.phase === 3 ? 1.3 : 1.7) / Math.sqrt(D.fireMul);
      enemyShoot(this.x, this.y + 30, this.phase === 1 ? 5 : 7, 0.17, 1);
    }
    if (this.phase >= 2 && this.cd.ring <= 0) {
      this.cd.ring = this.phase === 3 ? 2.6 : 2.2;
      const n = 14 + this.level * 2, off = Math.random() * TAU;
      for (let i = 0; i < n; i++) {
        const a = off + i / n * TAU;
        addEBullet(this.x, this.y + 10, Math.cos(a) * 170, Math.sin(a) * 170, 'ring');
      }
      Sfx.enemyShoot();
    }
    if (this.phase >= 2 && this.cd.sweep <= 0 && !this.sweep) {
      this.cd.sweep = 7.5;
      const leftToRight = Math.random() < 0.5;
      this.sweep = { kind: 'sweep', owner: this, t: 0, charge: 1.0, dur: 2.2,
        a0: leftToRight ? Math.PI * 0.82 : Math.PI * 0.18, a1: leftToRight ? Math.PI * 0.18 : Math.PI * 0.82 };
      G.hazards.push(this.sweep);
      Sfx.charge();
    }
    if (this.sweep && this.sweep.dead) this.sweep = null;
    if (this.phase === 3) {
      if (this.cd.spiral <= 0) { this.spiralOn = 2.6; this.cd.spiral = 5; }
      if (this.spiralOn > 0) {
        this.spiralOn -= dt;
        this.spiralT = (this.spiralT || 0) - dt;
        if (this.spiralT <= 0) {
          this.spiralT = 0.075;
          this.spiralA += 0.42;
          for (let k = 0; k < 2; k++) {
            const a = this.spiralA + k * Math.PI;
            addEBullet(this.x, this.y + 6, Math.cos(a) * 150, Math.sin(a) * 150, 'ring');
          }
        }
      }
    }
    if (this.cd.summon <= 0) {
      this.cd.summon = this.phase === 1 ? 7 : 5.5;
      const n = this.phase === 3 ? 4 : 3;
      for (let i = 0; i < n; i++) {
        const e = new Enemy(this.phase === 3 && i % 2 ? 'dart' : 'mite', 0, 0);
        e.noSlot = true;
        e.x = this.x + (i - (n - 1) / 2) * 50; e.y = this.y + 30; e.heading = Math.PI / 2; e.spd = 150;
        startDive(e, this.phase === 3 ? TACTICS.kamikazePlan(e) : TACTICS.swoopPlan(e), i * 0.25);
        G.enemies.push(e);
      }
    }
  }
  hitTest(b) {
    for (const tu of this.turrets) {
      if (tu.hp <= 0) continue;
      if (d2(b.x, b.y, this.x + tu.dx, this.y + tu.dy) < (16 + b.r) ** 2) return tu;
    }
    if (d2(b.x, b.y, this.x, this.y + 4) < (this.r + b.r) ** 2) return 'core';
    // Rumpf blockt Schüsse (ohne Schaden)
    if (Math.abs(b.x - this.x) < 115 && b.y > this.y - 30 && b.y < this.y + 30) return 'hull';
    return null;
  }
  draw(ctx) {
    const shakeX = this.dying > 0 ? rand(-3, 3) : 0;
    ctx.save();
    ctx.translate(shakeX, 0);
    drawSpr(ctx, BOSS_SPR, this.x, this.y, 0, 1);
    for (const tu of this.turrets) {
      if (tu.hp <= 0) {
        ctx.save(); ctx.globalAlpha = 0.6;
        ctx.fillStyle = PAL.slateDark;
        ctx.beginPath(); ctx.arc(this.x + tu.dx, this.y + tu.dy, 10, 0, TAU); ctx.fill();
        ctx.restore();
        if (Math.random() < 0.15) FX.spark(this.x + tu.dx, this.y + tu.dy, 'orange', 1, 120);
        continue;
      }
      const a = Math.atan2(G.player.y - (this.y + tu.dy), G.player.x - (this.x + tu.dx)) - Math.PI / 2;
      drawSpr(ctx, tu.flash > 0 ? SPRF.bossTurret[0] : SPR.bossTurret[0], this.x + tu.dx, this.y + tu.dy, a, 1);
    }
    // Kern
    ctx.globalCompositeOperation = 'lighter';
    const pulse = 0.7 + 0.3 * Math.sin(this.t * 6);
    const shielded = this.turretsAlive > 0;
    drawDot(ctx, shielded ? DOT.cyan : DOT.orange, this.x, this.y + 4, (shielded ? 26 : 32) * pulse + (this.flash > 0 ? 8 : 0));
    if (shielded) {
      ctx.strokeStyle = PAL.cyan; ctx.globalAlpha = 0.45; ctx.lineWidth = 2;
      ctx.beginPath(); ctx.arc(this.x, this.y + 4, 30, 0, TAU); ctx.stroke();
    }
    ctx.restore();
  }
}
