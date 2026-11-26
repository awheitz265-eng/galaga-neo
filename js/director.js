'use strict';
// ---------------------------------------------------------------------------
// KI-Direktor: Schwierigkeitskurve, Wellenaufbau, Angriffstaktiken,
// Spielerprofil (Camping/Randlage/Dominanz) für adaptive Taktikwahl.
// ---------------------------------------------------------------------------

function difficulty(n) {
  const k = n - 1;
  return {
    diveEvery: Math.max(0.5, 2.5 - k * 0.15),
    maxDivers: Math.min(12, 2 + Math.floor(k * 0.75)),
    bulletSpeed: Math.min(440, 205 + k * 14),
    speedMul: Math.min(1.7, 1 + k * 0.045),
    fireMul: Math.min(2.6, 1 + k * 0.11),
    lead: Math.min(1, 0.15 + k * 0.085),
    dodge: n < 5 ? 0 : Math.min(0.55, (n - 4) * 0.07),
    elite: n < 4 ? 0 : Math.min(0.4, (n - 3) * 0.045),
    entryFire: n < 3 ? 0 : Math.min(0.5, (n - 2) * 0.07),
    formFire: n < 4 ? 0 : Math.min(1.6, (n - 3) * 0.18),
    groupGap: Math.max(0.9, 1.7 - k * 0.06),
  };
}

// ---------------------------------------------------------------------------
// Geschosse
// ---------------------------------------------------------------------------
function addEBullet(x, y, vx, vy, kind = 'orb') {
  if (G.eBullets.length > 420) return;
  G.eBullets.push({ x, y, vx, vy, r: kind === 'ring' ? 4.5 : 4, kind, t: 0 });
}

function enemyShoot(x, y, n = 1, spread = 0.2, spdMul = 1) {
  const P = G.player, D = G.D;
  const sp = D.bulletSpeed * spdMul;
  const tt = Math.hypot(P.x - x, P.y - y) / sp;
  const px = P.x + P.vx * tt * D.lead;
  const base = Math.atan2(P.y - y, px - x);
  for (let i = 0; i < n; i++) {
    const a = base + (i - (n - 1) / 2) * spread;
    addEBullet(x, y, Math.cos(a) * sp, Math.sin(a) * sp);
  }
  Sfx.enemyShoot();
}

function dropMine(e) {
  G.eBullets.push({ x: e.x, y: e.y + 10, vx: e.spd * Math.cos(e.heading) * 0.15, vy: 70, r: 7, kind: 'mine', t: 0, fuse: rand(1.4, 1.9), hp: 1 });
}

function burstMine(m) {
  const n = 8 + Math.min(4, Math.floor(G.wave / 4));
  const off = Math.random() * TAU;
  for (let i = 0; i < n; i++) {
    const a = off + i / n * TAU;
    addEBullet(m.x, m.y, Math.cos(a) * 165, Math.sin(a) * 165, 'ring');
  }
  FX.ring(m.x, m.y, 'orange', 34, 0.3);
  FX.spark(m.x, m.y, 'orange', 6, 200);
}

// ---------------------------------------------------------------------------
// Taktiken: jede liefert einen "Plan" aus Wegpunkten mit Aktionen
// ---------------------------------------------------------------------------
function pred(t) {
  const P = G.player;
  return { x: clamp(P.x + P.vx * t * G.D.lead, 24, W - 24), y: P.y };
}
function loopStart(e, side) {
  return [
    { to: { x: e.x + side * 36, y: e.y - 34 }, speed: 170, turn: 6.5, time: 0.7 },
    { to: { x: e.x + side * 60, y: e.y + 22 }, speed: 210, turn: 6.5, time: 0.7 },
  ];
}
function startDive(e, plan, delay = 0) {
  e.state = 'dive'; e.plan = plan; e.step = -1; e.arrived = false;
  e.spd = Math.max(e.spd, 120);
  e.leader = null;
  e.delay = delay;
  if (delay <= 0) e.nextStep(); // sonst startet Enemy.update den Plan nach der Verzögerung
}

const TACTICS = {
  swoopPlan(e) {
    const side = e.x < W / 2 ? -1 : 1;
    const shots = 1 + (G.wave > 4 ? 1 : 0);
    return [
      ...loopStart(e, side),
      { to: () => ({ x: pred(0.9).x, y: H * 0.6 }), speed: 290, turn: 3.2, fire: shots, fireGap: 0.22 },
      { to: (en) => ({ x: en.x + (G.player.x - en.x) * 0.6 + rand(-40, 40), y: H + 90 }), speed: 330, turn: 2.2, time: 3 },
    ];
  },
  kamikazePlan(e) {
    const side = e.x < W / 2 ? -1 : 1;
    return [
      ...loopStart(e, side),
      { to: () => pred(0.5), track: true, speed: 360, turn: 2.6, untilY: () => G.player.y - 120, time: 2.6 },
      { to: (en) => ({ x: en.x + Math.cos(en.heading) * 260, y: H + 120 }), speed: 430, turn: 1.0, time: 3 },
    ];
  },
  strafePlan(e) {
    const side = G.player.x < W / 2 ? 1 : -1;
    const y = clamp(G.player.y - 250, H * 0.42, H * 0.58);
    return [
      ...loopStart(e, e.x < W / 2 ? -1 : 1),
      { to: { x: W / 2 + side * (W / 2 - 50), y }, speed: 330, turn: 3.6 },
      { to: { x: W / 2 - side * (W / 2 - 30), y: y + 30 }, speed: 270, turn: 4, fire: 3, fireGap: 0.3 },
      { to: (en) => ({ x: en.x - side * 60, y: H + 90 }), speed: 320, turn: 2.5 },
    ];
  },
  weavePlan(e) {
    const steps = [...loopStart(e, e.x < W / 2 ? -1 : 1)];
    const cx = pred(1).x, amp = 95;
    for (let i = 0; i < 5; i++) {
      const y = H * 0.28 + i * 105, sx = i % 2 ? amp : -amp;
      steps.push({ to: { x: clamp(cx + sx, 30, W - 30), y }, speed: 280, turn: 5.2, fire: i === 2 ? 1 : 0 });
    }
    steps.push({ to: (en) => ({ x: en.x, y: H + 90 }), speed: 320, turn: 3 });
    return steps;
  },
  guardPlan(e) {
    const side = e.x < W / 2 ? -1 : 1;
    return [
      ...loopStart(e, side),
      { to: () => ({ x: pred(0.8).x, y: H * 0.45 }), speed: 220, turn: 3, fire: 1, n: 3, spread: 0.24 },
      { to: () => ({ x: pred(0.8).x, y: H * 0.7 }), speed: 230, turn: 2.6, fire: 1, n: 3, spread: 0.3 },
      { to: (en) => ({ x: en.x, y: H + 90 }), speed: 280, turn: 2 },
    ];
  },
  bomberPlan(e) {
    const fromLeft = e.x > W / 2;
    const y = H * 0.4 + rand(-30, 30);
    return [
      { to: { x: fromLeft ? 50 : W - 50, y: y - 70 }, speed: 250, turn: 4 },
      { to: { x: fromLeft ? W - 40 : 40, y }, speed: 190, turn: 3, act: 'mines', time: 4 },
      { to: (en) => ({ x: en.x + (fromLeft ? 60 : -60), y: -100 }), speed: 260, turn: 3 },
    ];
  },
  beamPlan(e) {
    return [
      { to: () => ({ x: pred(0.7).x, y: H * 0.26 + rand(0, 60) }), speed: 300, turn: 5, wait: 1.75, act: 'beam' },
      { to: (en) => ({ x: en.x, y: -100 }), speed: 300, turn: 3 },
    ];
  },
  tetherPlan(e) {
    return [
      ...loopStart(e, e.x < W / 2 ? -1 : 1),
      { to: () => ({ x: clamp(G.player.x, 70, W - 70), y: H * 0.4 }), speed: 230, turn: 4, wait: 2.6, act: 'tether' },
      { to: (en) => ({ x: en.x, y: -100 }), speed: 250, turn: 3 },
    ];
  },
  pincerPlan(e, s) {
    return [
      { to: { x: W / 2 + s * (W / 2 - 40), y: H * 0.3 + rand(-25, 25) }, speed: 310, turn: 4.5 },
      { to: () => ({ x: clamp(G.player.x + s * 45, 20, W - 20), y: G.player.y - 150 }), speed: 350, turn: 3.4, fire: 1, fireGap: 0.15 },
      { to: (en) => ({ x: en.x - s * 140, y: H + 90 }), speed: 370, turn: 2.2 },
    ];
  },
};

// ---------------------------------------------------------------------------
// Taktikausführung (Gruppen)
// ---------------------------------------------------------------------------
const Director = {
  diveT: 0, samples: [], sampleT: 0, profile: { camp: 0, edge: 0, dom: 0 },
  reset() { this.diveT = 2.2; this.samples = []; this.sampleT = 0; },

  updateProfile(dt) {
    this.sampleT -= dt;
    if (this.sampleT > 0) return;
    this.sampleT = 0.25;
    this.samples.push(G.player.x);
    if (this.samples.length > 24) this.samples.shift();
    const n = this.samples.length;
    const mean = this.samples.reduce((a, b) => a + b, 0) / n;
    const sd = Math.sqrt(this.samples.reduce((a, b) => a + (b - mean) ** 2, 0) / n);
    this.profile.camp = n > 8 ? 1 - clamp(sd / 110, 0, 1) : 0;
    this.profile.edge = this.samples.filter((x) => x < 90 || x > W - 90).length / n;
    const acc = G.stats.shots > 20 ? G.stats.hits / G.stats.shots : 0.3;
    this.profile.dom = clamp((G.waveDeaths === 0 ? 0.4 : 0) + acc - 0.3, 0, 1);
  },

  update(dt) {
    this.updateProfile(dt);
    const form = G.enemies.filter((e) => e.state === 'form' && !e.dead);
    const divers = G.enemies.filter((e) => !e.dead && (e.state === 'dive' || e.state === 'escort' || e.state === 'exit' || e.state === 'return')).length;
    const total = G.enemies.length + G.pending;
    const assembled = G.pending === 0 && (form.length >= total * 0.65 || G.waveT > 9);
    if (!assembled || G.player.alive === false) return;
    // Je weniger Gegner übrig sind, desto aggressiver
    const remain = total / Math.max(1, G.waveTotal);
    const aggro = 0.35 + 0.65 * remain;
    const D = G.D;
    // Formationsfeuer
    if (D.formFire > 0 && form.length && Math.random() < dt * D.formFire * 0.5) {
      const shooter = pick(form);
      if (shooter.y < G.player.y - 200) enemyShoot(shooter.x, shooter.y + 10, 1, 0, 0.75);
    }
    this.diveT -= dt;
    if (this.diveT > 0) return;
    const maxD = remain < 0.25 ? D.maxDivers + 3 : D.maxDivers;
    if (divers >= maxD || form.length === 0) { this.diveT = 0.3; return; }
    this.launch(form);
    this.diveT = D.diveEvery * aggro * rand(0.75, 1.25);
  },

  launch(form) {
    const pr = this.profile, w = G.wave;
    const byType = (t) => form.filter((e) => e.type === t);
    const opts = [];
    opts.push({ w: 3, v: 'swoop' });
    if (w >= 2 && byType('commander').length) opts.push({ w: 2.2, v: 'escort' });
    if (w >= 3 && form.filter((e) => e.x < W / 2).length >= 2 && form.filter((e) => e.x >= W / 2).length >= 2) opts.push({ w: 1.6 + pr.camp * 3 + pr.edge * 1.5, v: 'pincer' });
    if (byType('dart').length) opts.push({ w: 1.5 + pr.camp * 2, v: 'strafe' });
    if (byType('weaver').length) opts.push({ w: 1.6, v: 'weave' });
    if (w >= 2 && byType('mite').length) opts.push({ w: 1.0 + pr.dom * 1.5, v: 'kamikaze' });
    if (w >= 6 && byType('mite').length >= 4) opts.push({ w: 1.4 + pr.dom, v: 'swarm' });
    if (byType('guard').length) opts.push({ w: 1.3, v: 'guard' });
    if (byType('bomber').length) opts.push({ w: 1.5 + pr.camp, v: 'bomber' });
    if (byType('lancer').length && !G.hazards.some((h) => h.kind === 'beam')) opts.push({ w: 1.5 + pr.camp * 2.5, v: 'beam' });
    if (byType('warden').length && !G.hazards.some((h) => h.kind === 'tether') && (G.player.weapon > 1 || G.player.drones > 0 || w >= 5)) opts.push({ w: 1.7, v: 'tether' });
    const tactic = weightedPick(opts) || 'swoop';
    this.exec(tactic, form);
  },

  exec(tactic, form) {
    const P = G.player;
    const nearest = (list, x) => list.slice().sort((a, b) => Math.abs(a.x - x) - Math.abs(b.x - x));
    const bottomFirst = (list) => list.slice().sort((a, b) => b.row - a.row);
    const of = (t) => form.filter((e) => e.type === t);
    switch (tactic) {
      case 'swoop': {
        const n = G.wave >= 4 && Math.random() < 0.5 ? 2 : 1;
        const cands = bottomFirst(form).slice(0, 8);
        for (let i = 0; i < n && cands.length; i++) {
          const e = cands.splice(randi(0, cands.length - 1), 1)[0];
          startDive(e, e.type === 'guard' ? TACTICS.guardPlan(e) : TACTICS.swoopPlan(e));
        }
        break;
      }
      case 'kamikaze': {
        const e = nearest(of('mite'), P.x)[0];
        startDive(e, TACTICS.kamikazePlan(e));
        break;
      }
      case 'strafe': {
        const e = pick(of('dart'));
        startDive(e, TACTICS.strafePlan(e));
        if (G.wave >= 6 && of('dart').length > 1) {
          const e2 = of('dart').find((x) => x !== e);
          startDive(e2, TACTICS.strafePlan(e2), 0.6);
        }
        break;
      }
      case 'weave': {
        const e = pick(of('weaver'));
        startDive(e, TACTICS.weavePlan(e));
        break;
      }
      case 'guard': {
        const e = pick(of('guard'));
        startDive(e, TACTICS.guardPlan(e));
        break;
      }
      case 'bomber': {
        const e = pick(of('bomber'));
        startDive(e, TACTICS.bomberPlan(e));
        G.ticker = { text: 'MINENTEPPICH', t: 1.4 };
        break;
      }
      case 'beam': {
        const e = pick(of('lancer'));
        startDive(e, TACTICS.beamPlan(e));
        break;
      }
      case 'tether': {
        const e = pick(of('warden'));
        startDive(e, TACTICS.tetherPlan(e));
        G.ticker = { text: 'WARDEN: TRAKTORKEGEL', t: 1.6 };
        break;
      }
      case 'escort': {
        const L = pick(of('commander'));
        const mates = nearest(form.filter((e) => e !== L && e.type !== 'commander' && e.type !== 'warden'), L.x)
          .filter((e) => Math.abs(e.row - L.row) <= 2).slice(0, G.wave >= 6 ? 3 : 2);
        const plan = TACTICS.swoopPlan(L);
        plan[2].fire = 2; plan[2].n = 3; plan[2].spread = 0.2;
        startDive(L, plan);
        const offs = [{ x: -34, y: -26 }, { x: 34, y: -26 }, { x: 0, y: -50 }];
        mates.forEach((m, i) => {
          m.state = 'escort'; m.leader = L; m.escortOff = offs[i];
          m.queueFire(1, 0, 1, 0, 1); m.fireQ[0].t = 1.6 + i * 0.1;
        });
        G.ticker = { text: 'ESKORTE-ANGRIFF', t: 1.4 };
        break;
      }
      case 'pincer': {
        const n = Math.min(3, 1 + Math.floor(G.wave / 4));
        const left = nearest(form.filter((e) => e.x < W / 2), 0).slice(0, n);
        const right = nearest(form.filter((e) => e.x >= W / 2), W).slice(0, n);
        left.forEach((e, i) => startDive(e, TACTICS.pincerPlan(e, -1), i * 0.18));
        right.forEach((e, i) => startDive(e, TACTICS.pincerPlan(e, 1), i * 0.18));
        G.ticker = { text: 'ZANGENANGRIFF', t: 1.4 };
        break;
      }
      case 'swarm': {
        // Kette: alle fliegen dieselben Wegpunkte, versetzt gestartet
        const mites = bottomFirst(of('mite')).slice(0, Math.min(7, 3 + Math.floor(G.wave / 3)));
        const side = P.x < W / 2 ? 1 : -1;
        const pts = [
          { x: W / 2 + side * (W / 2 - 50), y: H * 0.32 },
          { x: pred(1.2).x, y: H * 0.62 },
          { x: W / 2 - side * (W / 2 - 60), y: H * 0.78 },
          { x: W / 2 - side * (W / 2 + 80), y: H * 0.95 },
        ];
        mites.forEach((e, i) => {
          const plan = pts.map((p, k) => ({ to: p, speed: 320, turn: 4.2, fire: k === 1 && i % 2 === 0 ? 1 : 0, time: 3.2 }));
          startDive(e, plan, i * 0.22);
        });
        G.ticker = { text: 'SCHWARMKETTE', t: 1.4 };
        break;
      }
    }
  },
};

// ---------------------------------------------------------------------------
// Wellenaufbau
// ---------------------------------------------------------------------------
const ENTRY_PATHS = [
  // normalisierte Kontrollpunkte (x: 0..1 * W, y: 0..1 * H); werden für rechts gespiegelt
  [[-0.08, 0.22], [0.25, 0.42], [0.52, 0.6], [0.42, 0.76], [0.26, 0.62], [0.32, 0.44]],
  [[0.42, -0.05], [0.4, 0.26], [0.16, 0.52], [0.24, 0.7], [0.46, 0.56], [0.4, 0.38]],
  [[-0.08, 0.72], [0.28, 0.62], [0.5, 0.42], [0.32, 0.26]],
  [[0.18, -0.05], [0.2, 0.38], [0.48, 0.64], [0.78, 0.44], [0.62, 0.3]],
  [[-0.08, 0.5], [0.3, 0.5], [0.6, 0.35], [0.45, 0.15], [0.3, 0.3]],
];

function catmull(points, step = 6) {
  const out = [];
  const p = [points[0], ...points, points[points.length - 1]];
  for (let i = 1; i < p.length - 2; i++) {
    const p0 = p[i - 1], p1 = p[i], p2 = p[i + 1], p3 = p[i + 2];
    const len = Math.hypot(p2.x - p1.x, p2.y - p1.y);
    const n = Math.max(2, Math.ceil(len / step));
    for (let j = 0; j < n; j++) {
      const t = j / n, t2 = t * t, t3 = t2 * t;
      out.push({
        x: 0.5 * (2 * p1.x + (-p0.x + p2.x) * t + (2 * p0.x - 5 * p1.x + 4 * p2.x - p3.x) * t2 + (-p0.x + 3 * p1.x - 3 * p2.x + p3.x) * t3),
        y: 0.5 * (2 * p1.y + (-p0.y + p2.y) * t + (2 * p0.y - 5 * p1.y + 4 * p2.y - p3.y) * t2 + (-p0.y + 3 * p1.y - 3 * p2.y + p3.y) * t3),
      });
    }
  }
  out.push(points[points.length - 1]);
  return out;
}

function buildRoster(n) {
  const cols = n < 3 ? 8 : 10;
  const rows = [];
  const pickW = (opts) => weightedPick(opts.map(([v, w]) => ({ v, w })));
  // Reihe 0: Kommandanten (Mitte) + Wardens (Flanken)
  const r0 = new Array(cols).fill(null);
  const mid = Math.floor(cols / 2);
  for (let c = mid - 2; c < mid + 2; c++) r0[c] = 'commander';
  if (n >= 3) { r0[mid - 3] = 'warden'; r0[mid + 2] = 'warden'; }
  if (n >= 7) { r0[mid - 4] = 'guard'; r0[mid + 3] = 'guard'; }
  rows.push(r0);
  const row = (fn) => { const r = []; for (let c = 0; c < cols; c++) r.push(fn(c)); return r; };
  rows.push(row(() => pickW([['dart', 5], ['lancer', n >= 5 ? 2 : 0], ['guard', n >= 3 ? 1.4 : 0]])));
  if (n >= 2) rows.push(row(() => pickW([['weaver', 5], ['dart', 1.5], ['guard', n >= 4 ? 1 : 0]])));
  rows.push(row(() => pickW([['mite', 5], ['bomber', n >= 4 ? 1.6 : 0]])));
  rows.push(row(() => 'mite'));
  // symmetrisch machen (sieht besser aus)
  for (const r of rows) for (let c = 0; c < cols / 2; c++) r[cols - 1 - c] = r[c];
  return { cols, rows };
}

function buildWave(n) {
  const roster = buildRoster(n);
  Formation.reset(roster.cols);
  const D = G.D;
  const enemies = [];
  roster.rows.forEach((r, ri) => r.forEach((t, c) => {
    if (!t) return;
    const e = new Enemy(t, c, ri);
    if (Math.random() < D.elite) e.makeElite();
    enemies.push(e);
  }));
  // Gruppen bilden: jeweils linke/rechte Hälfte zweier Reihen
  const groups = [];
  const half = roster.cols / 2;
  const rowIdx = roster.rows.map((_, i) => i);
  const order = [0, 1, 2, 3, 4].filter((i) => i < rowIdx.length);
  let at = 0.6;
  for (let gi = 0; gi < order.length; gi++) {
    const ri = order[gi];
    const L = enemies.filter((e) => e.row === ri && e.col < half);
    const R = enemies.filter((e) => e.row === ri && e.col >= half);
    const pathIdx = (n + gi) % ENTRY_PATHS.length;
    const together = n >= 3 || gi % 2 === 0;
    groups.push({ list: L, path: pathIdx, mirror: false, at });
    groups.push({ list: R, path: pathIdx, mirror: true, at: together ? at : at + D.groupGap * 0.5 });
    at += D.groupGap;
  }
  return { enemies, groups };
}

function spawnFromGroup(e, grp) {
  const s = e.slot();
  const pts = ENTRY_PATHS[grp.path].map(([x, y]) => ({ x: (grp.mirror ? 1 - x : x) * W, y: y * H }));
  pts.push({ x: s.x, y: s.y });
  e.setPath(catmull(pts));
  if (Math.random() < G.D.entryFire) e.entryShot = { at: rand(0.25, 0.6), done: false };
  G.enemies.push(e);
}
