'use strict';
// ---------------------------------------------------------------------------
// Hauptprogramm: Zustand, Eingabe, Spiellogik, Kollisionen, HUD, Screens
// ---------------------------------------------------------------------------

const canvas = document.getElementById('game');
const ctx = canvas.getContext('2d');
const QS = new URLSearchParams(location.search);
const DEBUG = {
  wave: parseInt(QS.get('wave') || '1', 10) || 1,
  god: QS.has('god'), bot: QS.has('bot'), autostart: QS.has('autostart'),
  speed: clamp(parseInt(QS.get('speed') || '1', 10) || 1, 1, 8),
};

let scale = 1, dpr = 1;
function resize() {
  dpr = Math.min(window.devicePixelRatio || 1, 2);
  scale = Math.min(window.innerWidth / W, window.innerHeight / H);
  canvas.style.width = Math.floor(W * scale) + 'px';
  canvas.style.height = Math.floor(H * scale) + 'px';
  canvas.width = Math.round(W * scale * dpr);
  canvas.height = Math.round(H * scale * dpr);
}
window.addEventListener('resize', resize);

function loadHi() { try { return parseInt(localStorage.getItem('novaswarm.hi') || '0', 10) || 0; } catch (e) { return 0; } }
function saveHi(v) { try { localStorage.setItem('novaswarm.hi', String(v)); } catch (e) { /* ignorieren */ } }

const G = {
  state: 'title', phase: 'wave', t: 0, score: 0, hi: loadHi(), lives: 3, wave: 0,
  player: null, enemies: [], pBullets: [], eBullets: [], hazards: [], powerups: [], popups: [],
  groups: [], pending: 0, waveTotal: 1, waveT: 0, waveDeaths: 0,
  boss: null, shake: 0, flash: 0, D: difficulty(1), banner: null, ticker: null,
  chain: 0, chainT: 0, od: 0, odT: 0, nextLife: 30000, respawnT: 0, overT: 0, clearT: 0,
  stats: { shots: 0, hits: 0, kills: 0 }, waveShots0: 0, waveHits0: 0, god: DEBUG.god, newHi: false,
  autofire: false,
};
window.__G = G; // für automatisierte Tests

// ---------------------------------------------------------------------------
// Eingabe
// ---------------------------------------------------------------------------
const keys = {}, pressed = {};
const inp = { left: false, right: false, up: false, down: false, fire: false, dash: false, bomb: false, tx: null, ty: null };
const touch = { id: null, sx: 0, sy: 0, px: 0, py: 0, lastTap: 0, active: false };

window.addEventListener('keydown', (e) => {
  Sfx.init();
  if (['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', 'Space'].includes(e.code)) e.preventDefault();
  if (!keys[e.code]) pressed[e.code] = true;
  keys[e.code] = true;
});
window.addEventListener('keyup', (e) => { keys[e.code] = false; });
window.addEventListener('blur', () => { for (const k in keys) keys[k] = false; if (G.state === 'play') G.state = 'paused'; });
document.addEventListener('visibilitychange', () => { if (document.hidden && G.state === 'play') G.state = 'paused'; });

function toLogical(t) {
  const r = canvas.getBoundingClientRect();
  return { x: (t.clientX - r.left) / r.width * W, y: (t.clientY - r.top) / r.height * H };
}
canvas.addEventListener('touchstart', (e) => {
  e.preventDefault(); Sfx.init();
  for (const t of e.changedTouches) {
    const p = toLogical(t);
    if (G.state !== 'play') { pressed.Tap = true; continue; }
    if (p.x > W - 64 && p.y < 60) { pressed.KeyP = true; continue; }
    if (touch.id === null) {
      touch.id = t.identifier; touch.sx = p.x; touch.sy = p.y;
      touch.px = G.player ? G.player.x : W / 2; touch.py = G.player ? G.player.y : H - 90;
      touch.active = true;
      const now = performance.now();
      if (now - touch.lastTap < 260) pressed.Dash = true;
      touch.lastTap = now;
    } else {
      pressed.KeyX = true; // zweiter Finger: Nova-Bombe
    }
  }
}, { passive: false });
canvas.addEventListener('touchmove', (e) => {
  e.preventDefault();
  for (const t of e.changedTouches) {
    if (t.identifier !== touch.id) continue;
    const p = toLogical(t);
    inp.tx = clamp(touch.px + (p.x - touch.sx) * 1.4, 0, W);
    inp.ty = clamp(touch.py + (p.y - touch.sy) * 1.4, 0, H);
  }
}, { passive: false });
const endTouch = (e) => {
  for (const t of e.changedTouches) if (t.identifier === touch.id) { touch.id = null; touch.active = false; inp.tx = null; inp.ty = null; }
};
canvas.addEventListener('touchend', endTouch);
canvas.addEventListener('touchcancel', endTouch);
canvas.addEventListener('mousedown', () => { Sfx.init(); if (G.state !== 'play') pressed.Tap = true; });

function readInput() {
  const k = (...c) => c.some((x) => keys[x]);
  const p = (...c) => c.some((x) => pressed[x]);
  inp.left = k('ArrowLeft', 'KeyA'); inp.right = k('ArrowRight', 'KeyD');
  inp.up = k('ArrowUp', 'KeyW'); inp.down = k('ArrowDown', 'KeyS');
  inp.fire = k('Space', 'KeyJ') || touch.active || G.autofire;
  inp.dash = p('ShiftLeft', 'ShiftRight', 'KeyK', 'Dash');
  inp.bomb = p('KeyX', 'KeyB');
  if (DEBUG.bot && G.player) botInput();
}

// Einfacher Autopilot nur für automatisierte Tests (?bot)
function botInput() {
  const P = G.player;
  let target = W / 2;
  const divers = G.enemies.filter((e) => e.state !== 'form' && e.y > 0 && e.y < P.y);
  const list = divers.length ? divers : G.enemies;
  if (list.length) target = list.reduce((a, b) => (Math.abs(b.x - P.x) < Math.abs(a.x - P.x) ? b : a)).x;
  if (G.boss) target = G.boss.x;
  let dodge = 0;
  for (const b of G.eBullets) {
    if (b.y < P.y && b.y > P.y - 140 && Math.abs(b.x - P.x) < 26) dodge += b.x < P.x ? 1 : -1;
  }
  inp.tx = null;
  if (dodge) { inp.left = dodge < 0; inp.right = dodge > 0; }
  else { inp.left = target < P.x - 8; inp.right = target > P.x + 8; }
  inp.up = false; inp.down = P.y < H - 80;
  inp.fire = true;
}

// ---------------------------------------------------------------------------
// Spielablauf
// ---------------------------------------------------------------------------
function newGame() {
  G.score = 0; G.lives = 3; G.nextLife = 30000; G.newHi = false;
  G.stats = { shots: 0, hits: 0, kills: 0 };
  G.player = new Player();
  G.enemies = []; G.pBullets = []; G.eBullets = []; G.hazards = []; G.powerups = []; G.popups = [];
  G.chain = 0; G.chainT = 0; G.od = 0; G.odT = 0; G.boss = null;
  FX.clear();
  G.state = 'play';
  startWave(DEBUG.wave);
  Sfx.startMusic();
}

const INTRO = {
  2: 'NEU: WEAVER – Zickzack-Sturzflug',
  3: 'NEU: WARDEN & GUARD – Vorsicht Traktorkegel!',
  4: 'NEU: BOMBER – Splitterminen',
  5: 'WARNUNG: KOLOSS IM ANFLUG',
  6: 'NEU: LANCER & SCHWARMKETTEN',
  7: 'Gegner weichen jetzt aus',
};

function startWave(n) {
  G.wave = n; G.D = difficulty(n); G.waveT = 0; G.waveDeaths = 0; G.phase = 'wave';
  G.waveShots0 = G.stats.shots; G.waveHits0 = G.stats.hits;
  G.hazards = []; G.groups = []; G.pending = 0;
  Director.reset();
  if (n % 5 === 0) {
    G.boss = new Boss(n / 5);
    Formation.reset(10);
    G.waveTotal = 1;
    G.banner = { title: `WELLE ${n}`, sub: n === 5 ? INTRO[5] : 'WARNUNG: KOLOSS IM ANFLUG', t: 0, dur: 3 };
    Sfx.setMode('boss'); Sfx.warn();
  } else {
    G.boss = null;
    const w = buildWave(n);
    G.groups = w.groups.map((g) => ({ ...g, idx: 0, nextT: g.at }));
    G.pending = w.enemies.length; G.waveTotal = G.pending;
    G.banner = { title: `WELLE ${n}`, sub: INTRO[n] || (n % 5 === 4 ? 'Nächste Welle: KOLOSS' : 'Bereit machen'), t: 0, dur: 2.6 };
    Sfx.setMode('normal');
  }
  Sfx.setTempo(112 + Math.min(n, 20) * 2.2);
}

function addScore(v) {
  G.score += v;
  if (G.score >= G.nextLife) {
    G.lives++; G.nextLife += G.nextLife < 50000 ? 50000 : 80000;
    popup(G.player.x, G.player.y - 40, 'EXTRA-LEBEN!', 'cyan', 18);
    Sfx.extraLife();
  }
}
function popup(x, y, text, color = 'white', size = 13) { G.popups.push({ x, y, text, color, size, t: 0 }); }

function addPBullet(x, y, ang, small = false) {
  G.pBullets.push({ x, y, vx: Math.sin(ang) * 920, vy: -Math.cos(ang) * 920, r: small ? 3 : 4, pierce: G.odT > 0 ? 1 : 0, hit: null, small, ang });
  G.stats.shots++;
}

const WEAPON_PATTERNS = [
  null,
  [[0, 0]],
  [[-6, 0], [6, 0]],
  [[-6, 0], [6, 0], [-11, -0.13], [11, 0.13]],
  [[0, 0], [-9, 0], [9, 0], [-12, -0.14], [12, 0.14]],
  [[0, 0], [-9, 0], [9, 0], [-12, -0.12], [12, 0.12], [-15, -0.27], [15, 0.27]],
];
const WEAPON_CD = [0, 0.17, 0.155, 0.14, 0.13, 0.12];

function playerFire() {
  const P = G.player;
  if (!P.alive || P.jam > 0) return;
  const od = G.odT > 0;
  if (P.fireCd <= 0) {
    P.fireCd = WEAPON_CD[P.weapon] * (od ? 0.55 : 1);
    for (const [dx, a] of WEAPON_PATTERNS[P.weapon]) addPBullet(P.x + dx, P.y - 16, a);
    Sfx.shoot();
  }
  if (P.drones > 0 && P.droneCd <= 0) {
    P.droneCd = 0.3 * (od ? 0.6 : 1);
    for (let i = 0; i < P.drones; i++) addPBullet(P.dpos[i].x, P.dpos[i].y - 8, 0, true);
  }
}

function useBomb() {
  const P = G.player;
  if (!P.alive || P.bombs <= 0) return;
  P.bombs--;
  Sfx.bomb();
  G.flash = 0.35; G.shake = Math.max(G.shake, 12);
  FX.ring(P.x, P.y, 'cyan', 700, 0.7, 10);
  FX.ring(P.x, P.y, 'white', 450, 0.5, 6);
  for (const b of G.eBullets) FX.spark(b.x, b.y, 'cyan', 2, 120);
  G.eBullets = [];
  for (const h of G.hazards) if (h.owner && h.owner.endAct) h.owner.endAct();
  for (const e of G.enemies) if (!e.dead && e.y > -10 && e.y < H) damageEnemy(e, 3, true);
  if (G.boss && !G.boss.entering && G.boss.dying <= 0) {
    for (const tu of G.boss.turrets) if (tu.hp > 0) damageTurret(tu, tu.max * 0.4);
    damageBoss(G.boss.maxHp * 0.06);
  }
  P.inv = Math.max(P.inv, 0.6);
}

function hitPlayer() {
  const P = G.player;
  if (!P.alive || P.invulnerable || G.god) return;
  if (P.shield > 0) {
    P.shield = 0; P.inv = 1.2;
    FX.ring(P.x, P.y, 'cyan', 70, 0.4, 4); FX.spark(P.x, P.y, 'cyan', 14, 260);
    Sfx.armor(); popup(P.x, P.y - 30, 'SCHILD WEG', 'cyan');
    return;
  }
  P.alive = false;
  G.lives--; G.waveDeaths++;
  FX.explode(P.x, P.y, 'orange', true); FX.explode(P.x, P.y, 'cyan', false);
  Sfx.playerDie();
  G.shake = 16; G.flash = 0.15;
  P.drones = 0; P.weapon = Math.max(1, P.weapon - 1);
  G.odT = 0; G.od = 0; G.chain = 0;
  G.respawnT = 2.0;
  if (G.lives <= 0) { G.overT = 2.6; }
}

function damageEnemy(e, dmg, byBomb = false) {
  if (e.dead) return;
  e.hp -= dmg;
  e.flash = 0.08;
  if (e.hp <= 0) killEnemy(e, byBomb);
  else { Sfx.armor(); FX.spark(e.x, e.y, ETYPES[e.type].color, 4, 160); }
}

function killEnemy(e, byBomb = false) {
  e.dead = true;
  e.endAct();
  const diving = e.state !== 'form' && e.state !== 'enter' && e.state !== 'settle';
  let base = diving ? e.def.dive : e.def.score;
  if (e.elite) base = Math.round(base * 1.5);
  G.chain++; G.chainT = 2.2;
  const mult = Math.min(8, 1 + Math.floor(G.chain / 5));
  let pts = base * mult;
  if (e.type === 'commander' && diving) {
    const esc = G.enemies.filter((x) => x.leader === e && x.state === 'escort').length;
    if (esc > 0) { pts += 400 * esc; popup(e.x, e.y - 22, 'ESKORTE GESPRENGT', 'orange', 12); }
  }
  addScore(pts);
  popup(e.x, e.y, String(pts), mult > 1 ? 'orange' : 'white', mult > 1 ? 14 : 12);
  FX.explode(e.x, e.y, ETYPES[e.type].color, e.type === 'warden' || e.type === 'commander');
  Sfx.explode(false);
  G.shake = Math.max(G.shake, 2.5);
  G.stats.kills++;
  if (G.odT <= 0) {
    G.od = Math.min(1, G.od + (diving ? 0.06 : 0.035));
    if (G.od >= 1) { G.odT = 7; Sfx.overdrive(); G.ticker = { text: 'OVERDRIVE!', t: 1.5 }; FX.ring(G.player.x, G.player.y, 'orange', 120, 0.5, 6); }
  }
  // Beute zurückholen
  if (e.loot.length) {
    for (const l of e.loot) spawnPowerup(e.x + rand(-20, 20), e.y, l);
    addScore(1000 * e.loot.length);
    popup(e.x, e.y - 24, `ZURÜCKGEHOLT! +${1000 * e.loot.length}`, 'cyan', 14);
    Sfx.regain();
  } else if (!e.noSlot) {
    const chance = (e.elite ? 0.22 : 0.04) + (diving ? 0.02 : 0) + (e.type === 'warden' ? 0.12 : 0);
    if (Math.random() < chance) spawnPowerup(e.x, e.y);
  }
}

function damageTurret(tu, dmg) {
  tu.hp -= dmg; tu.flash = 0.08;
  const b = G.boss;
  if (tu.hp <= 0) {
    FX.explode(b.x + tu.dx, b.y + tu.dy, 'orange', true); Sfx.explode(true);
    addScore(1500); popup(b.x + tu.dx, b.y + tu.dy, '1500', 'orange', 15);
    G.shake = 8;
    if (b.turretsAlive === 0) G.ticker = { text: 'KERNSCHILD AUSGEFALLEN', t: 1.6 };
  }
}
function damageBoss(dmg) {
  const b = G.boss;
  if (b.dying > 0 || b.dead) return;
  const shielded = b.turretsAlive > 0;
  b.hp -= shielded ? dmg * 0.5 : dmg;
  b.flash = 0.06;
  if (b.hp <= 0) {
    b.hp = 0; b.dying = 2.2;
    for (const h of G.hazards) h.dead = true;
    const pts = 5000 * b.level;
    addScore(pts);
    popup(b.x, b.y - 60, `KOLOSS VERNICHTET +${pts}`, 'orange', 18);
    for (const e of G.enemies) if (!e.dead) { e.dead = true; FX.explode(e.x, e.y, 'cyan'); }
    G.eBullets = [];
    spawnPowerup(b.x - 30, b.y, 'W'); spawnPowerup(b.x + 30, b.y, pick(['S', 'D', 'B']));
  }
}

// ---------------------------------------------------------------------------
// Power-ups
// ---------------------------------------------------------------------------
const PU = {
  W: { color: 'orange', label: 'W', name: 'WAFFE+' },
  S: { color: 'cyan', label: 'S', name: 'SCHILD' },
  D: { color: 'teal', label: 'D', name: 'DROHNE' },
  B: { color: 'taupe', label: 'B', name: 'NOVA-BOMBE' },
};
function spawnPowerup(x, y, type) {
  if (!type) type = weightedPick([{ w: 40, v: 'W' }, { w: 22, v: 'S' }, { w: 18, v: 'D' }, { w: 16, v: 'B' }]);
  G.powerups.push({ x, y, type, t: 0, vy: 75 });
}
function collectPowerup(p) {
  const P = G.player;
  let msg = PU[p.type].name;
  if (p.type === 'W') { if (P.weapon < 5) P.weapon++; else { addScore(2500); msg = '+2500'; } }
  if (p.type === 'S') P.shield = 1;
  if (p.type === 'D') { if (P.drones < 2) P.drones++; else { addScore(2500); msg = '+2500'; } }
  if (p.type === 'B') { if (P.bombs < 3) P.bombs++; else { addScore(2500); msg = '+2500'; } }
  popup(P.x, P.y - 34, msg, PU[p.type].color, 14);
  FX.ring(P.x, P.y, PU[p.type].color, 50, 0.35, 3);
  Sfx.powerup();
}

// ---------------------------------------------------------------------------
// Gefahrenzonen (Strahlen, Traktorkegel, Boss-Laser)
// ---------------------------------------------------------------------------
function updateHazards(dt) {
  const P = G.player;
  for (const h of G.hazards) {
    if (h.dead) continue;
    h.t += dt;
    if (h.kind === 'beam') {
      const o = h.owner;
      if (o.dead) { h.dead = true; continue; }
      h.x = o.x; h.y0 = o.y + 14;
      if (h.t >= h.charge && !h.fired) { h.fired = true; Sfx.beam(); G.shake = Math.max(G.shake, 4); }
      if (h.fired && h.t < h.dur - 0.05 && P.alive && P.y > h.y0 && Math.abs(P.x - h.x) < 10 + P.r) hitPlayer();
      if (h.t >= h.dur) h.dead = true;
    } else if (h.kind === 'tether') {
      const o = h.owner;
      if (o.dead) { h.dead = true; continue; }
      h.x = o.x; h.y0 = o.y + 12;
      if (h.t > 0.45 && !h.done && P.alive && !P.invulnerable) {
        const half = 10 + (P.y - h.y0) * 0.17;
        if (P.y > h.y0 && Math.abs(P.x - h.x) < half) {
          h.exposure += dt;
          P.x = lerp(P.x, h.x, Math.min(1, dt * 1.2)); // leichter Sog
          if (h.exposure > 0.42) steal(h, o);
        }
      }
      if (h.t >= h.dur) h.dead = true;
    } else if (h.kind === 'sweep') {
      const b = h.owner;
      if (b.dead || b.dying > 0) { h.dead = true; continue; }
      h.ox = b.x; h.oy = b.y + 10;
      const k = clamp((h.t - h.charge) / h.dur, 0, 1);
      h.a = h.t < h.charge ? h.a0 : lerp(h.a0, h.a1, k * k * (3 - 2 * k));
      if (h.t >= h.charge && !h.fired) { h.fired = true; Sfx.beam(); }
      if (h.fired && P.alive) {
        const dx = P.x - h.ox, dy = P.y - h.oy;
        const along = dx * Math.cos(h.a) + dy * Math.sin(h.a);
        const perp = Math.abs(-dx * Math.sin(h.a) + dy * Math.cos(h.a));
        if (along > 0 && perp < 9 + P.r) hitPlayer();
      }
      if (h.t >= h.charge + h.dur) h.dead = true;
    }
  }
  G.hazards = G.hazards.filter((h) => !h.dead);
}

function steal(h, o) {
  const P = G.player;
  h.done = true; h.t = Math.max(h.t, h.dur - 0.25);
  if (P.weapon > 1) { P.weapon--; o.loot.push('W'); popup(P.x, P.y - 36, 'WAFFE GESTOHLEN!', 'orange', 15); }
  else if (P.drones > 0) { P.drones--; o.loot.push('D'); popup(P.x, P.y - 36, 'DROHNE GESTOHLEN!', 'orange', 15); }
  else if (P.shield > 0) { P.shield = 0; o.loot.push('S'); popup(P.x, P.y - 36, 'SCHILD GESTOHLEN!', 'orange', 15); }
  else { P.jam = 2.2; popup(P.x, P.y - 36, 'WAFFEN GESTÖRT!', 'orange', 15); }
  Sfx.steal();
  FX.spark(P.x, P.y, 'orange', 14, 260);
  if (o.loot.length) G.ticker = { text: 'WARDEN ABSCHIESSEN = BEUTE ZURÜCK', t: 2.2 };
}

// ---------------------------------------------------------------------------
// Update
// ---------------------------------------------------------------------------
function update(dt) {
  G.t += dt;
  BG.update(dt);
  FX.update(dt);
  G.shake = Math.max(0, G.shake - dt * 30);
  G.flash = Math.max(0, G.flash - dt);
  for (const p of G.popups) p.t += dt;
  G.popups = G.popups.filter((p) => p.t < 1.1);
  if (G.ticker) { G.ticker.t -= dt; if (G.ticker.t <= 0) G.ticker = null; }
  if (G.banner) { G.banner.t += dt; if (G.banner.t > G.banner.dur) G.banner = null; }

  if (G.state === 'title') {
    if (pressed.Enter || pressed.Space || pressed.Tap || DEBUG.autostart) { DEBUG.autostart = false; Sfx.select(); newGame(); }
    return;
  }
  if (G.state === 'over') {
    G.overT += dt;
    if (G.overT > 1.2 && (pressed.Enter || pressed.Space || pressed.Tap)) { Sfx.select(); newGame(); }
    return;
  }
  if (G.state === 'paused') {
    if (pressed.KeyP || pressed.Escape || pressed.Tap || pressed.Enter) G.state = 'play';
    return;
  }
  // --- play ---
  if (pressed.KeyP || pressed.Escape) { G.state = 'paused'; return; }
  if (pressed.KeyF) { G.autofire = !G.autofire; G.ticker = { text: G.autofire ? 'AUTOFEUER AN' : 'AUTOFEUER AUS', t: 1 }; }
  G.waveT += dt;
  const P = G.player;

  if (P.alive) {
    P.update(dt, inp);
    if (inp.fire) playerFire();
    if (inp.bomb) useBomb();
  } else {
    G.respawnT -= dt;
    if (G.lives <= 0) {
      G.overT -= dt;
      if (G.overT <= 0) gameOver();
    } else if (G.respawnT <= 0) {
      P.reset();
      G.eBullets = [];
      for (const h of G.hazards) if (h.owner && h.owner.endAct) h.owner.endAct();
    }
  }
  if (G.odT > 0) { G.odT -= dt; G.od = Math.max(0, G.odT / 7); if (G.odT <= 0) G.od = 0; }
  if (G.chainT > 0) { G.chainT -= dt; if (G.chainT <= 0) G.chain = 0; }

  // Gruppen einfliegen lassen
  for (const g of G.groups) {
    while (g.idx < g.list.length && G.waveT >= g.nextT) {
      spawnFromGroup(g.list[g.idx], g);
      g.idx++; g.nextT += 0.12; G.pending--;
    }
  }
  G.groups = G.groups.filter((g) => g.idx < g.list.length);

  const assembled = G.pending === 0 && G.enemies.every((e) => e.state !== 'enter' && e.state !== 'settle');
  Formation.update(dt, assembled);
  if (G.phase === 'wave') Director.update(dt);
  for (const e of G.enemies) e.update(dt);
  if (G.boss) G.boss.update(dt);

  // Ausweichen (ab Welle 5)
  const D = G.D;
  if (D.dodge > 0) {
    for (const e of G.enemies) {
      if (e.dead || e.jukeCd > 0 || (e.state !== 'dive' && e.state !== 'escort')) continue;
      for (const b of G.pBullets) {
        if (b.y > e.y && b.y - e.y < 110 && Math.abs(b.x - e.x) < 22) {
          e.jukeCd = 0.55;
          if (Math.random() < D.dodge) e.jukeV = (b.x < e.x ? 1 : -1) * rand(230, 310);
          break;
        }
      }
    }
  }

  // Geschosse
  for (const b of G.pBullets) { b.x += b.vx * dt; b.y += b.vy * dt; }
  G.pBullets = G.pBullets.filter((b) => b.y > -30 && b.x > -20 && b.x < W + 20 && !b.dead);
  for (const b of G.eBullets) {
    b.t += dt; b.x += b.vx * dt; b.y += b.vy * dt;
    if (b.kind === 'mine') {
      b.vx *= 1 - dt; b.vy = lerp(b.vy, 30, dt);
      if (P.alive && d2(b.x, b.y, P.x, P.y) < 85 * 85) b.fuse = Math.min(b.fuse, b.t + 0.25);
      if (b.t >= b.fuse) { b.dead = true; burstMine(b); }
    }
  }
  G.eBullets = G.eBullets.filter((b) => !b.dead && b.y < H + 20 && b.y > -40 && b.x > -30 && b.x < W + 30);

  updateHazards(dt);
  collisions();

  // Power-ups
  for (const p of G.powerups) {
    p.t += dt; p.y += p.vy * dt; p.x += Math.sin(p.t * 2.5) * 30 * dt;
    if (P.alive && d2(p.x, p.y, P.x, P.y) < 26 * 26) { p.dead = true; collectPowerup(p); }
  }
  G.powerups = G.powerups.filter((p) => !p.dead && p.y < H + 30);
  G.enemies = G.enemies.filter((e) => !e.dead);

  // Wellenende
  if (G.phase === 'wave') {
    const bossDone = G.boss ? G.boss.dead : true;
    if (bossDone && G.pending === 0 && G.enemies.length === 0 && G.lives > 0) waveCleared();
  } else if (G.phase === 'clear') {
    G.clearT -= dt;
    BG.warp = G.clearT < 2.2 ? clamp((2.2 - G.clearT) / 0.8, 0, 1) : 0;
    if (G.clearT <= 0) { G.boss = null; startWave(G.wave + 1); }
  }
  if (G.phase === 'wave' && BG.warp > 0) BG.warp = Math.max(0, BG.warp - dt * 0.9);
}

function waveCleared() {
  G.phase = 'clear'; G.clearT = 3.6;
  const shots = G.stats.shots - G.waveShots0, hits = G.stats.hits - G.waveHits0;
  const acc = shots > 0 ? hits / shots : 0;
  const accBonus = Math.round(acc * 20) * 100;
  let sub = `TREFFERQUOTE ${Math.round(acc * 100)}%  +${accBonus}`;
  addScore(accBonus);
  if (G.waveDeaths === 0) { addScore(2000); sub += '   UNVERSEHRT +2000'; }
  G.banner = { title: G.boss ? 'KOLOSS BESIEGT' : 'WELLE GESCHAFFT', sub, t: 0, dur: 2.4 };
  G.eBullets = [];
  Sfx.waveClear();
}

function gameOver() {
  G.state = 'over'; G.overT = 0;
  if (G.score > G.hi) { G.hi = G.score; G.newHi = true; saveHi(G.hi); }
  Sfx.stopMusic();
}

function collisions() {
  const P = G.player;
  // Spielerschüsse
  for (const b of G.pBullets) {
    if (b.dead) continue;
    for (const e of G.enemies) {
      if (e.dead || e.y < -20 || (b.hit && b.hit.has(e))) continue;
      const rr = e.r + b.r;
      if (d2(b.x, b.y, e.x, e.y) < rr * rr) {
        G.stats.hits++;
        damageEnemy(e, 1);
        FX.spark(b.x, b.y, 'cyan', 3, 150, Math.PI / 2, 1.6);
        if (b.pierce > 0) { b.pierce--; (b.hit = b.hit || new Set()).add(e); }
        else { b.dead = true; break; }
      }
    }
    if (b.dead) continue;
    for (const m of G.eBullets) {
      if (m.kind !== 'mine' || m.dead) continue;
      if (d2(b.x, b.y, m.x, m.y) < (m.r + b.r) ** 2) {
        m.dead = true; b.dead = true; G.stats.hits++;
        addScore(30); FX.explode(m.x, m.y, 'orange'); Sfx.hit();
        break;
      }
    }
    if (b.dead) continue;
    const boss = G.boss;
    if (boss && !boss.entering && boss.dying <= 0 && !boss.dead) {
      const h = boss.hitTest(b);
      if (h) {
        b.dead = true; G.stats.hits++;
        if (h === 'core') { damageBoss(1); FX.spark(b.x, b.y, boss.turretsAlive ? 'cyan' : 'orange', 3, 160); Sfx.hit(); }
        else if (h === 'hull') { FX.spark(b.x, b.y, 'taupe', 2, 120); G.stats.hits--; }
        else { damageTurret(h, 1); FX.spark(b.x, b.y, 'orange', 3, 160); Sfx.hit(); }
      }
    }
  }
  if (!P.alive) return;
  // Gegnerschüsse
  for (const b of G.eBullets) {
    if (b.dead) continue;
    if (d2(b.x, b.y, P.x, P.y) < (b.r + P.r) ** 2) {
      if (!P.invulnerable && !G.god) { b.dead = true; hitPlayer(); if (!P.alive) return; }
    }
  }
  // Rammen
  for (const e of G.enemies) {
    if (e.dead || e.state === 'form') continue;
    const rr = e.r * 0.75 + P.r + 4;
    if (d2(e.x, e.y, P.x, P.y) < rr * rr && !P.invulnerable && !G.god) {
      killEnemy(e);
      hitPlayer();
      if (!P.alive) return;
    }
  }
}

// ---------------------------------------------------------------------------
// Zeichnen
// ---------------------------------------------------------------------------
function txt(s, x, y, size, color = PAL.white, align = 'center', weight = 800, glow = 0) {
  ctx.font = `${weight} ${size}px ${FONT}`;
  ctx.textAlign = align; ctx.textBaseline = 'middle';
  ctx.fillStyle = color;
  if (glow) { ctx.shadowColor = color; ctx.shadowBlur = glow; }
  ctx.fillText(s, x, y);
  ctx.shadowBlur = 0;
}

function drawHazards() {
  ctx.save();
  ctx.globalCompositeOperation = 'lighter';
  for (const h of G.hazards) {
    if (h.kind === 'beam' && h.x !== undefined) {
      if (h.t < h.charge) {
        const k = h.t / h.charge;
        ctx.globalAlpha = 0.25 + 0.6 * k * (0.6 + 0.4 * Math.sin(G.t * 40));
        ctx.strokeStyle = PAL.orange; ctx.lineWidth = 1 + k * 1.5;
        ctx.setLineDash([10, 8]); ctx.lineDashOffset = -G.t * 120;
        ctx.beginPath(); ctx.moveTo(h.x, h.y0); ctx.lineTo(h.x, H); ctx.stroke();
        ctx.setLineDash([]);
        ctx.globalAlpha = 1;
        drawDot(ctx, DOT.orange, h.x, h.y0, 6 + k * 14);
      } else {
        const fade = clamp((h.dur - h.t) / 0.15, 0, 1);
        const wob = 1 + 0.15 * Math.sin(G.t * 60);
        ctx.globalAlpha = 0.35 * fade;
        ctx.fillStyle = PAL.cyan; ctx.fillRect(h.x - 16 * wob, h.y0, 32 * wob, H - h.y0);
        ctx.globalAlpha = 0.9 * fade;
        ctx.fillStyle = PAL.white; ctx.fillRect(h.x - 4 * wob, h.y0, 8 * wob, H - h.y0);
        drawDot(ctx, DOT.cyan, h.x, h.y0, 26);
      }
    } else if (h.kind === 'tether' && h.x !== undefined) {
      const on = h.t > 0.45;
      const half = (y) => 10 + (y - h.y0) * 0.17;
      const fade = clamp((h.dur - h.t) / 0.25, 0, 1) * clamp(h.t / 0.45, 0, 1);
      const gr = ctx.createLinearGradient(0, h.y0, 0, H);
      gr.addColorStop(0, hexA(PAL.teal, on ? 0.45 : 0.15)); gr.addColorStop(1, hexA(PAL.teal, 0));
      ctx.globalAlpha = fade;
      ctx.fillStyle = gr;
      ctx.beginPath(); ctx.moveTo(h.x - 10, h.y0); ctx.lineTo(h.x + 10, h.y0); ctx.lineTo(h.x + half(H), H); ctx.lineTo(h.x - half(H), H); ctx.closePath(); ctx.fill();
      if (on) {
        for (let i = 0; i < 6; i++) {
          const y = h.y0 + ((G.t * 160 + i * 90) % (H - h.y0));
          ctx.strokeStyle = i % 2 ? PAL.orange : PAL.cyan;
          ctx.globalAlpha = fade * 0.7 * (1 - (y - h.y0) / (H - h.y0));
          ctx.lineWidth = 2;
          ctx.beginPath(); ctx.ellipse(h.x, y, half(y), 4 + (y - h.y0) * 0.02, 0, 0, TAU); ctx.stroke();
        }
      }
    } else if (h.kind === 'sweep' && h.ox !== undefined) {
      const len = 1100;
      const ex = h.ox + Math.cos(h.a) * len, ey = h.oy + Math.sin(h.a) * len;
      if (h.t < h.charge) {
        ctx.globalAlpha = 0.3 + 0.5 * Math.abs(Math.sin(G.t * 20));
        ctx.strokeStyle = PAL.orange; ctx.lineWidth = 2;
        ctx.setLineDash([12, 8]);
        ctx.beginPath(); ctx.moveTo(h.ox, h.oy); ctx.lineTo(ex, ey); ctx.stroke();
        ctx.setLineDash([]);
      } else {
        ctx.lineCap = 'round';
        ctx.globalAlpha = 0.35; ctx.strokeStyle = PAL.cyan; ctx.lineWidth = 30;
        ctx.beginPath(); ctx.moveTo(h.ox, h.oy); ctx.lineTo(ex, ey); ctx.stroke();
        ctx.globalAlpha = 0.95; ctx.strokeStyle = PAL.white; ctx.lineWidth = 7;
        ctx.beginPath(); ctx.moveTo(h.ox, h.oy); ctx.lineTo(ex, ey); ctx.stroke();
        ctx.globalAlpha = 1;
        drawDot(ctx, DOT.cyan, h.ox, h.oy, 34);
      }
    }
  }
  ctx.restore();
}

function drawPowerups() {
  for (const p of G.powerups) {
    const c = PAL[PU[p.type].color];
    ctx.save();
    ctx.translate(p.x, p.y);
    ctx.globalCompositeOperation = 'lighter';
    ctx.globalAlpha = 0.5 + 0.2 * Math.sin(p.t * 6);
    drawDot(ctx, DOT[PU[p.type].color], 0, 0, 26);
    ctx.globalCompositeOperation = 'source-over';
    ctx.globalAlpha = 1;
    ctx.rotate(p.t * 1.5);
    ctx.beginPath();
    for (let i = 0; i < 6; i++) { const a = i / 6 * TAU; ctx.lineTo(Math.cos(a) * 13, Math.sin(a) * 13); }
    ctx.closePath();
    ctx.fillStyle = hexA(PAL.slateDark, 0.85); ctx.fill();
    ctx.strokeStyle = c; ctx.lineWidth = 2; ctx.shadowColor = c; ctx.shadowBlur = 10; ctx.stroke();
    ctx.rotate(-p.t * 1.5);
    ctx.shadowBlur = 0;
    txt(PU[p.type].label, 0, 1, 14, PAL.white, 'center', 900);
    ctx.restore();
  }
}

function drawBullets() {
  ctx.save();
  ctx.globalCompositeOperation = 'lighter';
  const bolt = G.odT > 0 ? BOLT.orange : BOLT.cyan;
  for (const b of G.pBullets) {
    ctx.save();
    ctx.translate(b.x, b.y);
    if (b.ang) ctx.rotate(b.ang);
    const s = b.small ? 0.7 : 1;
    ctx.drawImage(bolt, -8 * s, -20 * s, 16 * s, 40 * s);
    ctx.restore();
  }
  for (const b of G.eBullets) {
    if (b.kind === 'mine') {
      const blink = b.fuse - b.t < 0.5 ? Math.sin(G.t * 50) > 0 : Math.sin(G.t * 10) > 0;
      drawDot(ctx, blink ? DOT.orange : DOT.taupe, b.x, b.y, 14);
      ctx.strokeStyle = PAL.orange; ctx.lineWidth = 1.5;
      ctx.beginPath(); ctx.arc(b.x, b.y, 7 + Math.sin(G.t * 12) * 1.5, 0, TAU); ctx.stroke();
    } else if (b.kind === 'ring') {
      drawDot(ctx, DOT.cyan, b.x, b.y, 10);
      drawDot(ctx, DOT.white, b.x, b.y, 4);
    } else {
      drawDot(ctx, DOT.orange, b.x, b.y, 11);
      drawDot(ctx, DOT.white, b.x, b.y, 4);
    }
  }
  ctx.restore();
}

function drawPopups() {
  for (const p of G.popups) {
    ctx.globalAlpha = clamp(1.2 - p.t, 0, 1);
    txt(p.text, p.x, p.y - p.t * 34, p.size, PAL[p.color] || PAL.white, 'center', 900, 6);
  }
  ctx.globalAlpha = 1;
}

function drawHUD() {
  const P = G.player;
  // obere Leiste
  const gr = ctx.createLinearGradient(0, 0, 0, 60);
  gr.addColorStop(0, hexA(PAL.deep, 0.85)); gr.addColorStop(1, hexA(PAL.deep, 0));
  ctx.fillStyle = gr; ctx.fillRect(0, 0, W, 60);
  txt('PUNKTE', 16, 14, 10, PAL.cyan, 'left', 800);
  txt(G.score.toLocaleString('de-CH'), 16, 32, 20, PAL.white, 'left', 900);
  txt('REKORD', W / 2, 14, 10, PAL.cyan, 'center', 800);
  txt(Math.max(G.hi, G.score).toLocaleString('de-CH'), W / 2, 32, 16, PAL.orange, 'center', 900);
  txt('WELLE', W - 16, 14, 10, PAL.cyan, 'right', 800);
  txt(String(G.wave), W - 16, 32, 20, PAL.white, 'right', 900);
  // Kette
  if (G.chain >= 5) {
    const mult = Math.min(8, 1 + Math.floor(G.chain / 5));
    ctx.globalAlpha = clamp(G.chainT, 0, 1);
    txt(`x${mult}  KETTE ${G.chain}`, 16, 52, 12, PAL.orange, 'left', 900, 8);
    ctx.globalAlpha = 1;
  }
  // Boss-Lebensbalken
  const b = G.boss;
  if (b && !b.dead) {
    const bw = 360, bx = (W - bw) / 2, by = 54;
    txt('KOLOSS', W / 2, by - 2, 10, PAL.orange, 'center', 900);
    ctx.fillStyle = hexA(PAL.slate, 0.9); ctx.fillRect(bx, by + 6, bw, 6);
    ctx.fillStyle = b.turretsAlive ? PAL.cyan : PAL.orange;
    ctx.fillRect(bx, by + 6, bw * (b.hp / b.maxHp), 6);
  }
  // untere Leiste
  const by2 = H - 22;
  for (let i = 0; i < Math.min(G.lives, 7); i++) drawSpr(ctx, SPR.player[0], 22 + i * 24, by2, 0, 0.5);
  let x = 22 + Math.min(G.lives, 7) * 24 + 8;
  for (let i = 0; i < P.bombs; i++) {
    ctx.beginPath(); ctx.arc(x + i * 18, by2, 6, 0, TAU);
    ctx.fillStyle = PAL.slate; ctx.fill(); ctx.strokeStyle = PAL.taupe; ctx.lineWidth = 2; ctx.stroke();
    txt('B', x + i * 18, by2 + 0.5, 8, PAL.white, 'center', 900);
  }
  x += P.bombs * 18 + 10;
  const dashReady = P.dashCd <= 0;
  txt('DASH', x, by2, 10, dashReady ? PAL.cyan : hexA(PAL.taupe, 0.6), 'left', 900, dashReady ? 6 : 0);
  // Waffenstufe
  txt('WAFFE', W - 160, by2 - 8, 9, PAL.cyan, 'left', 800);
  for (let i = 0; i < 5; i++) {
    ctx.fillStyle = i < P.weapon ? PAL.orange : hexA(PAL.slate, 0.9);
    ctx.fillRect(W - 160 + i * 9, by2, 7, 6);
  }
  // Overdrive
  const ox = W - 105, ow = 90;
  txt('OVERDRIVE', ox, by2 - 8, 9, G.odT > 0 ? PAL.orange : PAL.cyan, 'left', 800);
  ctx.fillStyle = hexA(PAL.slate, 0.9); ctx.fillRect(ox, by2, ow, 6);
  ctx.fillStyle = G.odT > 0 ? (Math.sin(G.t * 20) > 0 ? PAL.orange : PAL.white) : PAL.orange;
  ctx.fillRect(ox, by2, ow * G.od, 6);
  // Ticker
  if (G.ticker) {
    ctx.globalAlpha = clamp(G.ticker.t * 2, 0, 1);
    txt(G.ticker.text, W / 2, b ? 92 : 78, 14, PAL.orange, 'center', 900, 10);
    ctx.globalAlpha = 1;
  }
  // Pause-Knopf (Touch)
  if (touch.lastTap) {
    ctx.strokeStyle = hexA(PAL.cyan, 0.6); ctx.lineWidth = 2;
    ctx.strokeRect(W - 46, 50, 30, 30);
    ctx.fillStyle = hexA(PAL.cyan, 0.6); ctx.fillRect(W - 38, 57, 5, 16); ctx.fillRect(W - 29, 57, 5, 16);
  }
}

function drawBanner() {
  const bn = G.banner;
  if (!bn) return;
  const k = bn.t < 0.3 ? bn.t / 0.3 : bn.t > bn.dur - 0.4 ? (bn.dur - bn.t) / 0.4 : 1;
  ctx.save();
  ctx.globalAlpha = clamp(k, 0, 1);
  const y = H * 0.42;
  ctx.fillStyle = hexA(PAL.deep, 0.55);
  ctx.fillRect(0, y - 46, W, 92);
  ctx.fillStyle = PAL.orange; ctx.fillRect(0, y - 46, W * k, 2); ctx.fillRect(W * (1 - k), y + 44, W * k, 2);
  txt(bn.title, W / 2 + (1 - k) * 40, y - 10, 38, PAL.white, 'center', 900, 16);
  txt(bn.sub, W / 2, y + 26, 14, PAL.cyan, 'center', 800);
  ctx.restore();
}

function drawLogo(y) {
  ctx.save();
  const pulse = 0.85 + 0.15 * Math.sin(G.t * 2);
  txt('NOVA', W / 2, y - 30, 64, PAL.white, 'center', 900, 20 * pulse);
  txt('SWARM', W / 2, y + 30, 64, PAL.orange, 'center', 900, 24 * pulse);
  ctx.fillStyle = PAL.cyan;
  ctx.fillRect(W / 2 - 150, y + 70, 300, 2);
  txt('ARCADE-SHOOTER  ·  ADAPTIVE SCHWARM-KI', W / 2, y + 86, 12, PAL.cyan, 'center', 800);
  ctx.restore();
}

function drawTitle() {
  drawLogo(150);
  const types = Object.keys(ETYPES);
  const x0 = 70, y0 = 300;
  types.forEach((t, i) => {
    const cx = x0 + (i % 2) * 245, cy = y0 + Math.floor(i / 2) * 52;
    drawSpr(ctx, SPR[t][Math.floor(G.t * 3) % 2], cx, cy, Math.PI, 0.9);
    txt(ETYPES[t].name, cx + 28, cy - 8, 13, PAL[ETYPES[t].color], 'left', 900);
    txt(ETYPES[t].desc, cx + 28, cy + 9, 11, hexA(PAL.white, 0.75), 'left', 700);
  });
  const cy = 535;
  ctx.fillStyle = hexA(PAL.slate, 0.55);
  ctx.fillRect(60, cy - 14, W - 120, 150);
  ctx.strokeStyle = hexA(PAL.cyan, 0.4); ctx.lineWidth = 1; ctx.strokeRect(60, cy - 14, W - 120, 150);
  const rows = [
    ['PFEILE / WASD', 'Bewegen'], ['LEERTASTE', 'Feuer (F = Autofeuer)'], ['SHIFT', 'Dash – kurz unverwundbar'],
    ['X', 'Nova-Bombe'], ['P / M', 'Pause / Ton'], ['TOUCH', 'Ziehen · Doppeltipp Dash · 2. Finger Bombe'],
  ];
  rows.forEach(([k, v], i) => {
    txt(k, 80, cy + 6 + i * 22, 12, PAL.orange, 'left', 900);
    txt(v, 220, cy + 6 + i * 22, 12, PAL.white, 'left', 700);
  });
  if (Math.floor(G.t * 2) % 2 === 0) txt('ENTER / TIPPEN ZUM START', W / 2, 716, 18, PAL.white, 'center', 900, 12);
  txt(`REKORD  ${G.hi.toLocaleString('de-CH')}`, W / 2, 756, 13, PAL.cyan, 'center', 800);
  txt(Sfx.muted ? 'TON AUS (M)' : 'TON AN (M)', W - 16, H - 16, 10, hexA(PAL.white, 0.5), 'right', 700);
}

function drawOver() {
  ctx.fillStyle = hexA(PAL.deep, 0.7); ctx.fillRect(0, 0, W, H);
  txt('SPIEL VORBEI', W / 2, 250, 48, PAL.orange, 'center', 900, 20);
  txt(G.score.toLocaleString('de-CH'), W / 2, 330, 40, PAL.white, 'center', 900, 10);
  if (G.newHi && Math.floor(G.t * 3) % 2 === 0) txt('NEUER REKORD!', W / 2, 375, 18, PAL.cyan, 'center', 900, 10);
  const acc = G.stats.shots ? Math.round(G.stats.hits / G.stats.shots * 100) : 0;
  const lines = [['ERREICHTE WELLE', G.wave], ['ABSCHÜSSE', G.stats.kills], ['TREFFERQUOTE', acc + '%']];
  lines.forEach(([a, v], i) => {
    txt(a, W / 2 - 120, 430 + i * 30, 14, PAL.cyan, 'left', 800);
    txt(String(v), W / 2 + 120, 430 + i * 30, 14, PAL.white, 'right', 900);
  });
  if (G.overT > 1.2 && Math.floor(G.t * 2) % 2 === 0) txt('ENTER / TIPPEN FÜR NEUSTART', W / 2, 600, 18, PAL.white, 'center', 900, 12);
}

function render() {
  const k = scale * dpr;
  ctx.setTransform(k, 0, 0, k, 0, 0);
  ctx.globalAlpha = 1; ctx.globalCompositeOperation = 'source-over';
  ctx.save();
  if (G.shake > 0) ctx.translate(rand(-G.shake, G.shake) * 0.5, rand(-G.shake, G.shake) * 0.5);
  BG.draw(ctx);
  if (G.state !== 'title') {
    drawHazards();
    drawPowerups();
    for (const e of G.enemies) e.draw(ctx);
    if (G.boss && !G.boss.dead) G.boss.draw(ctx);
    drawBullets();
    if (G.player && G.player.alive) G.player.draw(ctx, G.t);
  }
  FX.draw(ctx);
  drawPopups();
  ctx.restore();
  BG.drawVignette(ctx);
  if (G.flash > 0) { ctx.fillStyle = `rgba(255,255,255,${clamp(G.flash, 0, 0.6)})`; ctx.fillRect(0, 0, W, H); }
  if (G.state === 'title') drawTitle();
  else {
    drawHUD();
    drawBanner();
    if (G.state === 'paused') {
      ctx.fillStyle = hexA(PAL.deep, 0.6); ctx.fillRect(0, 0, W, H);
      txt('PAUSE', W / 2, H / 2 - 10, 44, PAL.white, 'center', 900, 14);
      txt('P / ENTER / TIPPEN ZUM FORTSETZEN', W / 2, H / 2 + 34, 13, PAL.cyan, 'center', 800);
    }
    if (G.state === 'over') drawOver();
  }
}

// ---------------------------------------------------------------------------
// Hauptschleife
// ---------------------------------------------------------------------------
let lastT = performance.now();
function frame(now) {
  let dt = Math.min(0.05, (now - lastT) / 1000);
  lastT = now;
  readInput();
  if (pressed.KeyM) Sfx.toggleMute();
  for (let s = 0; s < DEBUG.speed; s++) {
    const n = Math.max(1, Math.ceil(dt / 0.0125));
    for (let i = 0; i < n; i++) {
      update(dt / n);
      if (i === 0 && s === 0) { inp.dash = false; inp.bomb = false; for (const key in pressed) delete pressed[key]; }
    }
  }
  render();
  requestAnimationFrame(frame);
}

function boot() {
  resize();
  buildSprites();
  BG.init();
  requestAnimationFrame((t) => { lastT = t; requestAnimationFrame(frame); });
}
if (document.fonts && document.fonts.load) {
  Promise.race([document.fonts.load(`900 20px "Nunito Sans"`), new Promise((r) => setTimeout(r, 1500))]).finally(boot);
} else boot();
