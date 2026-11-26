'use strict';
// ---------------------------------------------------------------------------
// Grundlagen: Konstanten, Farbpalette (PVCOMP Corporate Design), Hilfsfunktionen,
// Sprite-Erzeugung, Partikel und Hintergrund.
// ---------------------------------------------------------------------------

const W = 600, H = 800, TAU = Math.PI * 2, RES = 2;

const PAL = {
  navy: '#005064',     // Primär Dunkelblau
  orange: '#f07c01',   // Primär Orange
  slate: '#253c48',    // Sekundär
  taupe: '#918277',    // Sekundär
  teal: '#027987',     // Sekundär
  cyan: '#46bdcf',     // Sekundär
  white: '#eef7f9',
  // dunklere Abstufungen der Palette für Flächen
  navyDark: '#06303c',
  slateDark: '#141f26',
  deep: '#060f14',
};

const FONT = '"Nunito Sans", "Segoe UI", Calibri, Arial, sans-serif';

const rand = (a, b) => a + Math.random() * (b - a);
const randi = (a, b) => Math.floor(rand(a, b + 1));
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const pick = (arr) => arr[Math.floor(Math.random() * arr.length)];
const d2 = (ax, ay, bx, by) => { const dx = ax - bx, dy = ay - by; return dx * dx + dy * dy; };

function rotToward(cur, target, step) {
  let d = ((target - cur + Math.PI) % TAU + TAU) % TAU - Math.PI;
  if (Math.abs(d) <= step) return target;
  return cur + Math.sign(d) * step;
}
function angDiff(a, b) { return Math.abs(((b - a + Math.PI) % TAU + TAU) % TAU - Math.PI); }

function hexA(hex, a) {
  const n = parseInt(hex.slice(1), 16);
  return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${a})`;
}

function weightedPick(items) { // [{w, v}]
  let sum = 0;
  for (const it of items) sum += Math.max(0, it.w);
  if (sum <= 0) return null;
  let r = Math.random() * sum;
  for (const it of items) { r -= Math.max(0, it.w); if (r <= 0) return it.v; }
  return items[items.length - 1].v;
}

// ---------------------------------------------------------------------------
// Sprites (vorgerendert mit Glow, doppelte Auflösung)
// ---------------------------------------------------------------------------
function makeCanvas(w, h) {
  const c = document.createElement('canvas');
  c.width = Math.ceil(w); c.height = Math.ceil(h);
  return c;
}
function makeSprite(size, draw) {
  const c = makeCanvas(size * RES, size * RES);
  const g = c.getContext('2d');
  g.scale(RES, RES);
  g.translate(size / 2, size / 2);
  g.lineJoin = 'round'; g.lineCap = 'round';
  draw(g);
  c.logical = size;
  return c;
}
function flashOf(spr) {
  const c = makeCanvas(spr.width, spr.height);
  const g = c.getContext('2d');
  g.drawImage(spr, 0, 0);
  g.globalCompositeOperation = 'source-atop';
  g.fillStyle = 'rgba(255,255,255,0.9)';
  g.fillRect(0, 0, c.width, c.height);
  c.logical = spr.logical;
  return c;
}
function drawSpr(ctx, spr, x, y, rot = 0, sc = 1, alpha = 1) {
  const s = spr.logical * sc;
  ctx.save();
  ctx.translate(x, y);
  if (rot) ctx.rotate(rot);
  if (alpha !== 1) ctx.globalAlpha *= alpha;
  ctx.drawImage(spr, -s / 2, -s / 2, s, s);
  ctx.restore();
}
function poly(g, pts) {
  g.beginPath();
  g.moveTo(pts[0], pts[1]);
  for (let i = 2; i < pts.length; i += 2) g.lineTo(pts[i], pts[i + 1]);
  g.closePath();
}
function neon(g, fill, stroke, blur = 10, lw = 1.6) {
  g.shadowColor = stroke; g.shadowBlur = blur;
  if (fill) { g.fillStyle = fill; g.fill(); }
  g.strokeStyle = stroke; g.lineWidth = lw; g.stroke();
  g.shadowBlur = 0;
}
function circle(g, x, y, r) { g.beginPath(); g.arc(x, y, r, 0, TAU); }

const SPR = {};   // SPR[type] = [frame0, frame1]
const SPRF = {};  // weisse Treffer-Versionen
const DOT = {};   // Glow-Punkte je Farbe

// Alle Sprites schauen nach OBEN (-y). Rotation beim Zeichnen = heading + PI/2.
const SPRITE_DRAW = {
  player(g) {
    poly(g, [0, -21, 5, -9, 7, 1, 19, 10, 19, 15, 7, 12, 4, 17, -4, 17, -7, 12, -19, 15, -19, 10, -7, 1, -5, -9]);
    const gr = g.createLinearGradient(0, -21, 0, 17);
    gr.addColorStop(0, PAL.white); gr.addColorStop(0.35, PAL.orange); gr.addColorStop(1, '#6b3700');
    g.fillStyle = gr; g.shadowColor = PAL.orange; g.shadowBlur = 14; g.fill();
    g.shadowBlur = 0; g.globalAlpha = 0.7; g.strokeStyle = PAL.white; g.lineWidth = 1; g.stroke(); g.globalAlpha = 1;
    g.strokeStyle = PAL.cyan; g.lineWidth = 2; g.shadowColor = PAL.cyan; g.shadowBlur = 8;
    g.beginPath(); g.moveTo(9, 6); g.lineTo(17, 11); g.moveTo(-9, 6); g.lineTo(-17, 11); g.stroke();
    g.fillStyle = PAL.cyan; g.beginPath(); g.ellipse(0, -5, 2.6, 6, 0, 0, TAU); g.fill();
    g.shadowBlur = 0;
  },
  drone(g) {
    poly(g, [0, -9, 6, 4, 0, 1, -6, 4]);
    neon(g, PAL.navyDark, PAL.cyan, 8, 1.5);
    circle(g, 0, -1, 2); g.fillStyle = PAL.orange; g.fill();
  },
  mite(g, f) {
    const s = f ? 1 : 0.7;
    g.beginPath();
    g.moveTo(-5, -2); g.lineTo(-6 - 12 * s, -9); g.lineTo(-4 - 11 * s, 6); g.lineTo(-5, 5); g.closePath();
    g.moveTo(5, -2); g.lineTo(6 + 12 * s, -9); g.lineTo(4 + 11 * s, 6); g.lineTo(5, 5); g.closePath();
    neon(g, PAL.navyDark, PAL.cyan, 9, 1.5);
    g.beginPath();
    for (let i = 0; i < 6; i++) { const a = i / 6 * TAU + Math.PI / 6; g.lineTo(Math.cos(a) * 8, Math.sin(a) * 8); }
    g.closePath();
    neon(g, PAL.slate, PAL.cyan, 10, 1.6);
    circle(g, 0, 0, 3); g.fillStyle = PAL.orange; g.shadowColor = PAL.orange; g.shadowBlur = 8; g.fill(); g.shadowBlur = 0;
  },
  dart(g, f) {
    poly(g, [0, -17, 11, 11, 0, 4, -11, 11]);
    neon(g, '#2a1600', PAL.orange, 12, 1.8);
    g.strokeStyle = PAL.cyan; g.lineWidth = 1.4; g.shadowColor = PAL.cyan; g.shadowBlur = 6;
    g.beginPath(); g.moveTo(0, -10); g.lineTo(0, 1); g.stroke();
    g.shadowBlur = 0;
    if (f) { circle(g, 0, 8, 2.5); g.fillStyle = PAL.white; g.fill(); }
  },
  weaver(g, f) {
    g.beginPath(); g.arc(0, 0, 9, 0, TAU);
    neon(g, PAL.navyDark, PAL.teal, 10, 2.5);
    const a0 = f ? 0.4 : -0.1;
    g.beginPath();
    for (const sd of [-1, 1]) {
      g.moveTo(sd * 8, -3);
      g.quadraticCurveTo(sd * 20, -10 + a0 * 10, sd * 16, 9);
      g.quadraticCurveTo(sd * 14, 2, sd * 8, 3);
    }
    neon(g, PAL.teal, PAL.cyan, 10, 1.3);
    circle(g, 0, 0, 3.5); g.fillStyle = PAL.cyan; g.shadowColor = PAL.cyan; g.shadowBlur = 10; g.fill(); g.shadowBlur = 0;
  },
  guard(g, f) {
    poly(g, [-14, -10, 14, -10, 13, 5, 0, 15, -13, 5]);
    neon(g, PAL.slate, PAL.taupe, 10, 2.2);
    poly(g, [-8, -5, 8, -5, 7, 3, 0, 9, -7, 3]);
    neon(g, PAL.navyDark, PAL.cyan, 6, 1.2);
    g.fillStyle = f ? PAL.orange : PAL.cyan;
    g.fillRect(-2, -3, 4, 6);
  },
  bomber(g, f) {
    g.beginPath(); g.ellipse(0, 0, 16, 9, 0, 0, TAU);
    neon(g, PAL.navyDark, PAL.teal, 10, 2);
    for (const sd of [-1, 1]) {
      circle(g, sd * 13, 5, 4.5);
      neon(g, '#3a1d00', PAL.orange, 10, 1.5);
    }
    g.beginPath(); g.moveTo(-8, -2); g.lineTo(8, -2);
    g.strokeStyle = f ? PAL.orange : PAL.cyan; g.lineWidth = 2; g.stroke();
  },
  lancer(g, f) {
    poly(g, [0, -21, 4, -2, 9, 8, 3, 6, 3, 14, -3, 14, -3, 6, -9, 8, -4, -2]);
    neon(g, PAL.navyDark, PAL.cyan, 10, 1.6);
    circle(g, 0, -15, f ? 3.5 : 2.5);
    g.fillStyle = PAL.orange; g.shadowColor = PAL.orange; g.shadowBlur = 12; g.fill(); g.shadowBlur = 0;
  },
  warden(g, f) {
    poly(g, [0, -18, 17, 0, 0, 18, -17, 0]);
    neon(g, PAL.slateDark, PAL.orange, 12, 2);
    g.beginPath(); g.arc(0, 0, 8, 0, TAU);
    neon(g, null, PAL.teal, 8, 2.2);
    const r = f ? 13 : 11;
    for (let i = 0; i < 4; i++) {
      const a = i / 4 * TAU + Math.PI / 4;
      circle(g, Math.cos(a) * r, Math.sin(a) * r, 2.2);
      g.fillStyle = PAL.cyan; g.fill();
    }
    circle(g, 0, 0, 3); g.fillStyle = PAL.white; g.fill();
  },
  commander(g, f) {
    const t = f ? 2 : 0;
    poly(g, [-19, 5, -13 - t, -11, -6, -4, 0, -15, 6, -4, 13 + t, -11, 19, 5, 8, 13, -8, 13]);
    neon(g, PAL.navy, PAL.orange, 12, 2);
    poly(g, [-6, 2, 0, -7, 6, 2, 0, 8]);
    neon(g, PAL.slateDark, PAL.cyan, 8, 1.4);
    circle(g, 0, 1, 2.5); g.fillStyle = PAL.white; g.fill();
  },
  bossTurret(g) {
    circle(g, 0, 0, 14);
    neon(g, PAL.slate, PAL.taupe, 10, 2);
    g.fillStyle = PAL.navyDark; g.fillRect(-3, 4, 6, 14);
    g.strokeStyle = PAL.orange; g.lineWidth = 1.5; g.strokeRect(-3, 4, 6, 14);
    circle(g, 0, 0, 5); g.fillStyle = PAL.orange; g.fill();
  },
};

function buildBossSprite() {
  return makeSprite(260, (g) => {
    // Hauptrumpf
    poly(g, [0, -48, 30, -40, 58, -20, 108, -6, 120, 14, 92, 22, 60, 18, 40, 40, 14, 50, -14, 50, -40, 40, -60, 18, -92, 22, -120, 14, -108, -6, -58, -20, -30, -40]);
    const gr = g.createLinearGradient(0, -48, 0, 50);
    gr.addColorStop(0, PAL.slate); gr.addColorStop(1, PAL.navyDark);
    g.fillStyle = gr; g.shadowColor = PAL.cyan; g.shadowBlur = 18; g.fill();
    g.strokeStyle = PAL.cyan; g.lineWidth = 2.2; g.stroke(); g.shadowBlur = 0;
    // Panzerplatten
    g.strokeStyle = PAL.teal; g.lineWidth = 1.4;
    g.beginPath();
    g.moveTo(-58, -20); g.lineTo(-40, 20); g.lineTo(40, 20); g.lineTo(58, -20);
    g.moveTo(-108, -6); g.lineTo(-70, 8); g.moveTo(108, -6); g.lineTo(70, 8);
    g.stroke();
    // Orange Akzente
    g.strokeStyle = PAL.orange; g.lineWidth = 2.5; g.shadowColor = PAL.orange; g.shadowBlur = 10;
    g.beginPath();
    g.moveTo(-118, 12); g.lineTo(-94, 18); g.moveTo(118, 12); g.lineTo(94, 18);
    g.moveTo(-14, 46); g.lineTo(14, 46);
    g.stroke(); g.shadowBlur = 0;
    // Kernfassung
    circle(g, 0, 4, 22);
    neon(g, PAL.slateDark, PAL.taupe, 8, 3);
  });
}

function makeDot(color, size = 32) {
  const c = makeCanvas(size, size);
  const g = c.getContext('2d');
  const gr = g.createRadialGradient(size / 2, size / 2, 0, size / 2, size / 2, size / 2);
  gr.addColorStop(0, 'rgba(255,255,255,1)');
  gr.addColorStop(0.22, hexA(color, 0.95));
  gr.addColorStop(0.5, hexA(color, 0.35));
  gr.addColorStop(1, hexA(color, 0));
  g.fillStyle = gr; g.fillRect(0, 0, size, size);
  return c;
}
function drawDot(ctx, dot, x, y, r) { ctx.drawImage(dot, x - r, y - r, r * 2, r * 2); }

function makeBolt(color) {
  const c = makeCanvas(16 * RES, 40 * RES);
  const g = c.getContext('2d');
  g.scale(RES, RES);
  g.shadowColor = color; g.shadowBlur = 8;
  g.fillStyle = color;
  g.beginPath(); g.ellipse(8, 20, 3.4, 14, 0, 0, TAU); g.fill();
  g.shadowBlur = 0;
  g.fillStyle = PAL.white;
  g.beginPath(); g.ellipse(8, 18, 1.4, 9, 0, 0, TAU); g.fill();
  return c;
}

const BOLT = {};
let BOSS_SPR = null;

function buildSprites() {
  for (const k of Object.keys(SPRITE_DRAW)) {
    const size = k === 'player' ? 56 : 64;
    SPR[k] = [makeSprite(size, (g) => SPRITE_DRAW[k](g, 0)), makeSprite(size, (g) => SPRITE_DRAW[k](g, 1))];
    SPRF[k] = SPR[k].map(flashOf);
  }
  for (const [k, v] of Object.entries(PAL)) DOT[k] = makeDot(v);
  BOLT.cyan = makeBolt(PAL.cyan);
  BOLT.orange = makeBolt(PAL.orange);
  BOSS_SPR = buildBossSprite();
}

// ---------------------------------------------------------------------------
// Partikel & Effekte
// ---------------------------------------------------------------------------
const FX = {
  parts: [], rings: [], sparks: [],
  clear() { this.parts.length = 0; this.rings.length = 0; this.sparks.length = 0; },
  burst(x, y, color, n = 16, spd = 180, life = 0.6, size = 3) {
    const dot = DOT[color] || DOT.cyan;
    for (let i = 0; i < n; i++) {
      const a = Math.random() * TAU, s = spd * (0.25 + Math.random() * 0.9);
      this.parts.push({ x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s, life: life * rand(0.6, 1.2), max: life, size: size * rand(0.6, 1.4), dot });
    }
  },
  spark(x, y, color, n = 8, spd = 260, dir = null, spread = TAU) {
    for (let i = 0; i < n; i++) {
      const a = dir === null ? Math.random() * TAU : dir + rand(-spread / 2, spread / 2);
      const s = spd * rand(0.4, 1.1);
      this.sparks.push({ x, y, vx: Math.cos(a) * s, vy: Math.sin(a) * s, life: rand(0.15, 0.4), max: 0.4, color });
    }
  },
  ring(x, y, color, r = 40, life = 0.35, w = 3) { this.rings.push({ x, y, color, r, life, max: life, w }); },
  explode(x, y, color, big = false) {
    this.burst(x, y, color, big ? 46 : 20, big ? 300 : 200, big ? 0.9 : 0.55, big ? 4.5 : 3);
    this.burst(x, y, 'white', big ? 14 : 6, big ? 140 : 90, 0.3, big ? 6 : 4);
    this.spark(x, y, color, big ? 22 : 10, big ? 420 : 300);
    this.ring(x, y, color, big ? 110 : 44, big ? 0.6 : 0.3, big ? 5 : 3);
  },
  update(dt) {
    for (const p of this.parts) { p.life -= dt; p.x += p.vx * dt; p.y += p.vy * dt; p.vx *= 1 - 2.2 * dt; p.vy *= 1 - 2.2 * dt; }
    for (const s of this.sparks) { s.life -= dt; s.x += s.vx * dt; s.y += s.vy * dt; s.vx *= 1 - 3 * dt; s.vy *= 1 - 3 * dt; }
    for (const r of this.rings) r.life -= dt;
    this.parts = this.parts.filter((p) => p.life > 0);
    this.sparks = this.sparks.filter((p) => p.life > 0);
    this.rings = this.rings.filter((p) => p.life > 0);
    if (this.parts.length > 900) this.parts.splice(0, this.parts.length - 900);
  },
  draw(ctx) {
    ctx.save();
    ctx.globalCompositeOperation = 'lighter';
    for (const p of this.parts) {
      const k = clamp(p.life / p.max, 0, 1);
      ctx.globalAlpha = k;
      drawDot(ctx, p.dot, p.x, p.y, p.size * (0.5 + k) * 2);
    }
    ctx.lineCap = 'round';
    for (const s of this.sparks) {
      const k = clamp(s.life / s.max, 0, 1);
      ctx.globalAlpha = k;
      ctx.strokeStyle = PAL[s.color] || s.color;
      ctx.lineWidth = 1.6;
      ctx.beginPath(); ctx.moveTo(s.x, s.y); ctx.lineTo(s.x - s.vx * 0.04, s.y - s.vy * 0.04); ctx.stroke();
    }
    for (const r of this.rings) {
      const k = 1 - r.life / r.max;
      ctx.globalAlpha = (1 - k) * 0.9;
      ctx.strokeStyle = PAL[r.color] || r.color;
      ctx.lineWidth = r.w * (1 - k) + 0.5;
      ctx.beginPath(); ctx.arc(r.x, r.y, r.r * (0.2 + k * 0.8), 0, TAU); ctx.stroke();
    }
    ctx.restore();
  },
};

// ---------------------------------------------------------------------------
// Hintergrund: Nebel, Parallax-Sterne, Warp
// ---------------------------------------------------------------------------
const BG = {
  stars: [], nebula: null, vignette: null, scroll: 0, warp: 0, NH: 1600,
  init() {
    this.stars = [];
    const layers = [[70, 14, 0.8], [45, 34, 1.3], [22, 75, 2]];
    layers.forEach(([n, sp, sz], li) => {
      for (let i = 0; i < n; i++) {
        this.stars.push({ x: Math.random() * W, y: Math.random() * H, sp: sp * rand(0.8, 1.2), sz: sz * rand(0.7, 1.2), tw: Math.random() * TAU, li,
          col: Math.random() < 0.15 ? PAL.cyan : Math.random() < 0.06 ? PAL.orange : PAL.white });
      }
    });
    const c = makeCanvas(W, this.NH);
    const g = c.getContext('2d');
    g.fillStyle = PAL.deep; g.fillRect(0, 0, W, this.NH);
    const cols = [[PAL.navy, 0.55], [PAL.teal, 0.28], [PAL.slate, 0.6], [PAL.cyan, 0.08], [PAL.orange, 0.06], [PAL.navy, 0.4]];
    for (let i = 0; i < 18; i++) {
      const [col, a] = cols[i % cols.length];
      const x = Math.random() * W, y = Math.random() * this.NH, r = rand(120, 320);
      for (const oy of [-this.NH, 0, this.NH]) {
        const gr = g.createRadialGradient(x, y + oy, 0, x, y + oy, r);
        gr.addColorStop(0, hexA(col, a)); gr.addColorStop(1, hexA(col, 0));
        g.fillStyle = gr; g.fillRect(x - r, y + oy - r, r * 2, r * 2);
      }
    }
    this.nebula = c;
    const v = makeCanvas(W, H);
    const vg = v.getContext('2d');
    const gr = vg.createRadialGradient(W / 2, H / 2, H * 0.25, W / 2, H / 2, H * 0.75);
    gr.addColorStop(0, 'rgba(0,0,0,0)'); gr.addColorStop(1, 'rgba(0,0,0,0.65)');
    vg.fillStyle = gr; vg.fillRect(0, 0, W, H);
    this.vignette = v;
  },
  update(dt) {
    const mul = 1 + this.warp * 16;
    this.scroll = (this.scroll + dt * 9 * (1 + this.warp * 6)) % this.NH;
    for (const s of this.stars) {
      s.y += s.sp * mul * dt; s.tw += dt * 3;
      if (s.y > H + 20) { s.y -= H + 40; s.x = Math.random() * W; }
    }
  },
  draw(ctx) {
    const y = this.scroll;
    ctx.drawImage(this.nebula, 0, y - this.NH);
    ctx.drawImage(this.nebula, 0, y);
    ctx.save();
    for (const s of this.stars) {
      const a = 0.45 + 0.4 * Math.sin(s.tw) * (s.li === 0 ? 1 : 0.4);
      ctx.globalAlpha = clamp(a + s.li * 0.15, 0.1, 1);
      ctx.fillStyle = s.col;
      if (this.warp > 0.05) {
        const len = s.sp * this.warp * 0.25 * (1 + s.li);
        ctx.fillRect(s.x, s.y - len, s.sz * 0.8, len + s.sz);
      } else {
        ctx.fillRect(s.x, s.y, s.sz, s.sz);
      }
    }
    ctx.restore();
  },
  drawVignette(ctx) { ctx.drawImage(this.vignette, 0, 0); },
};
