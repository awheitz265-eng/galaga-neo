'use strict';
// ---------------------------------------------------------------------------
// Synthetisierter Sound (WebAudio) – keine externen Audiodateien.
// ---------------------------------------------------------------------------
const Sfx = (() => {
  let ac = null, master = null, sfx = null, mus = null, noiseBuf = null;
  let muted = false;
  try { muted = localStorage.getItem('novaswarm.muted') === '1'; } catch (e) { /* ignorieren */ }
  let musicOn = false, nextT = 0, step = 0, tempo = 118, mode = 'normal', schedId = null;
  const last = {};

  function init() {
    if (ac) { if (ac.state === 'suspended') ac.resume(); return; }
    const AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return;
    try { ac = new AC(); } catch (e) { ac = null; return; }
    master = ac.createGain();
    master.gain.value = muted ? 0 : 0.55;
    const comp = ac.createDynamicsCompressor();
    comp.threshold.value = -14; comp.ratio.value = 4;
    master.connect(comp); comp.connect(ac.destination);
    sfx = ac.createGain(); sfx.gain.value = 0.7; sfx.connect(master);
    mus = ac.createGain(); mus.gain.value = 0.3; mus.connect(master);
    noiseBuf = ac.createBuffer(1, ac.sampleRate, ac.sampleRate);
    const d = noiseBuf.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  }

  function limit(key, gap) {
    if (!ac) return false;
    const t = ac.currentTime;
    if (last[key] && t - last[key] < gap) return false;
    last[key] = t;
    return true;
  }

  function tone(o, when) {
    if (!ac) return;
    const t = (when !== undefined ? when : ac.currentTime) + (o.delay || 0);
    const osc = ac.createOscillator(), g = ac.createGain();
    osc.type = o.type || 'square';
    osc.frequency.setValueAtTime(o.f, t);
    if (o.f2) osc.frequency.exponentialRampToValueAtTime(Math.max(20, o.f2), t + o.dur);
    g.gain.setValueAtTime(0.0001, t);
    g.gain.exponentialRampToValueAtTime(o.vol || 0.2, t + (o.a || 0.005));
    g.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
    let node = osc;
    if (o.lp) {
      const f = ac.createBiquadFilter(); f.type = 'lowpass';
      f.frequency.setValueAtTime(o.lp, t);
      if (o.lp2) f.frequency.exponentialRampToValueAtTime(o.lp2, t + o.dur);
      f.Q.value = o.q || 4;
      osc.connect(f); node = f;
    }
    node.connect(g); g.connect(o.dest || sfx);
    osc.start(t); osc.stop(t + o.dur + 0.03);
  }

  function noise(o, when) {
    if (!ac) return;
    const t = (when !== undefined ? when : ac.currentTime) + (o.delay || 0);
    const src = ac.createBufferSource();
    src.buffer = noiseBuf; src.loop = true;
    const f = ac.createBiquadFilter();
    f.type = o.ft || 'lowpass';
    f.frequency.setValueAtTime(o.f || 2000, t);
    if (o.f2) f.frequency.exponentialRampToValueAtTime(o.f2, t + o.dur);
    f.Q.value = o.q || 1;
    const g = ac.createGain();
    g.gain.setValueAtTime(o.vol || 0.3, t);
    g.gain.exponentialRampToValueAtTime(0.0001, t + o.dur);
    src.connect(f); f.connect(g); g.connect(o.dest || sfx);
    src.start(t, Math.random() * 0.5); src.stop(t + o.dur + 0.03);
  }

  // --- Musik-Sequencer -----------------------------------------------------
  const midi = (n) => 440 * Math.pow(2, (n - 69) / 12);
  const PROG = {
    normal: { roots: [45, 41, 48, 43], chords: [[0, 3, 7, 12], [0, 4, 7, 12], [0, 4, 7, 11], [0, 4, 7, 12]] },
    boss: { roots: [45, 46, 45, 40], chords: [[0, 3, 7, 12], [0, 4, 7, 12], [0, 3, 7, 10], [0, 4, 7, 11]] },
  };
  function scheduleStep(t, s) {
    const p = PROG[mode];
    const bar = Math.floor(s / 16) % 4, i = s % 16;
    const root = p.roots[bar];
    if (i % 2 === 0) {
      const pat = [0, 0, 12, 0, 0, 12, 7, 12];
      tone({ type: 'sawtooth', f: midi(root + pat[(i / 2) % 8]), dur: 0.16, vol: 0.22, lp: 900, lp2: 180, q: 6, dest: mus }, t);
    }
    if (i % 4 === 0) tone({ type: 'sine', f: 150, f2: 42, dur: 0.2, vol: 0.55, dest: mus }, t);
    if (i % 8 === 4) noise({ ft: 'highpass', f: 1400, dur: 0.13, vol: 0.18, dest: mus }, t);
    if (i % 2 === 1) noise({ ft: 'highpass', f: 7000, dur: 0.03, vol: 0.06, dest: mus }, t);
    const ch = p.chords[bar];
    tone({ type: 'triangle', f: midi(root + 24 + ch[(s * 3) % 4]), dur: 0.09, vol: 0.07, dest: mus }, t);
    if (i === 0) tone({ type: 'sawtooth', f: midi(root + 36 + ch[1]), dur: 0.9, vol: 0.03, a: 0.2, lp: 1800, dest: mus }, t);
  }
  function sched() {
    if (!ac || !musicOn) return;
    const spb = 60 / tempo / 4;
    if (nextT < ac.currentTime - 0.2) nextT = ac.currentTime + 0.05;
    while (nextT < ac.currentTime + 0.12) { scheduleStep(nextT, step); nextT += spb; step++; }
  }

  return {
    init,
    get muted() { return muted; },
    toggleMute() {
      muted = !muted;
      try { localStorage.setItem('novaswarm.muted', muted ? '1' : '0'); } catch (e) { /* ignorieren */ }
      if (master) master.gain.setTargetAtTime(muted ? 0 : 0.55, ac.currentTime, 0.02);
    },
    startMusic() {
      if (!ac) return;
      musicOn = true; nextT = ac.currentTime + 0.05; step = 0;
      if (!schedId) schedId = setInterval(sched, 25);
    },
    stopMusic() { musicOn = false; },
    setTempo(b) { tempo = b; },
    setMode(m) { if (PROG[m]) mode = m; },

    shoot() { if (limit('shoot', 0.06)) tone({ type: 'square', f: 1100, f2: 420, dur: 0.07, vol: 0.07 }); },
    enemyShoot() { if (limit('eshoot', 0.05)) tone({ type: 'sawtooth', f: 520, f2: 180, dur: 0.12, vol: 0.06 }); },
    hit() { if (limit('hit', 0.03)) tone({ type: 'square', f: 300, f2: 160, dur: 0.05, vol: 0.08 }); },
    armor() { if (limit('armor', 0.04)) tone({ type: 'triangle', f: 1500, f2: 1100, dur: 0.05, vol: 0.08 }); },
    explode(big) {
      if (!limit(big ? 'xbig' : 'x', big ? 0.08 : 0.025)) return;
      noise({ f: big ? 1800 : 2600, f2: 80, dur: big ? 0.9 : 0.35, vol: big ? 0.5 : 0.28 });
      tone({ type: 'sine', f: big ? 120 : 200, f2: 35, dur: big ? 0.6 : 0.25, vol: big ? 0.45 : 0.2 });
    },
    playerDie() {
      noise({ f: 3000, f2: 60, dur: 1.4, vol: 0.55 });
      tone({ type: 'sawtooth', f: 600, f2: 40, dur: 1.2, vol: 0.25 });
    },
    powerup() { [0, 4, 7, 12].forEach((n, i) => tone({ type: 'square', f: midi(72 + n), dur: 0.09, vol: 0.09, delay: i * 0.055 })); },
    steal() { tone({ type: 'sawtooth', f: 900, f2: 120, dur: 0.6, vol: 0.18 }); },
    regain() { [0, 7, 12, 19].forEach((n, i) => tone({ type: 'triangle', f: midi(76 + n), dur: 0.14, vol: 0.12, delay: i * 0.06 })); },
    bomb() {
      noise({ f: 400, f2: 4000, dur: 0.5, vol: 0.4, ft: 'bandpass', q: 2 });
      tone({ type: 'sine', f: 80, f2: 30, dur: 1, vol: 0.6 });
    },
    dash() { noise({ ft: 'bandpass', f: 600, f2: 3000, dur: 0.18, vol: 0.18, q: 3 }); },
    charge() { tone({ type: 'sawtooth', f: 150, f2: 900, dur: 0.85, vol: 0.06, lp: 600, lp2: 3000 }); },
    beam() { noise({ ft: 'bandpass', f: 900, dur: 0.5, vol: 0.25, q: 4 }); tone({ type: 'square', f: 90, dur: 0.5, vol: 0.12 }); },
    tether() { tone({ type: 'sine', f: 220, f2: 330, dur: 1.6, vol: 0.12, a: 0.2 }); tone({ type: 'sine', f: 223, f2: 334, dur: 1.6, vol: 0.12, a: 0.2 }); },
    waveClear() { [0, 3, 7, 10, 12].forEach((n, i) => tone({ type: 'triangle', f: midi(69 + n), dur: 0.2, vol: 0.12, delay: i * 0.09 })); },
    extraLife() { [0, 4, 7, 12, 16, 19].forEach((n, i) => tone({ type: 'square', f: midi(72 + n), dur: 0.1, vol: 0.08, delay: i * 0.07 })); },
    warn() { for (let i = 0; i < 3; i++) tone({ type: 'square', f: 440, f2: 330, dur: 0.35, vol: 0.12, delay: i * 0.5 }); },
    overdrive() { tone({ type: 'sawtooth', f: 200, f2: 1600, dur: 0.5, vol: 0.14, lp: 800, lp2: 6000 }); },
    select() { tone({ type: 'square', f: 880, f2: 1320, dur: 0.08, vol: 0.08 }); },
  };
})();
