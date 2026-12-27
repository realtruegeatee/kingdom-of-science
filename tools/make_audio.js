// Procedurally synthesises the soundtrack and sound effects into assets/audio/*.wav.
// Run: node tools/make_audio.js
const fs = require("fs");
const path = require("path");
const SR = 22050;
const OUT = path.join(__dirname, "..", "assets", "audio");
fs.mkdirSync(OUT, { recursive: true });

const mtof = (m) => 440 * Math.pow(2, (m - 69) / 12);
function rng(seed) {
  return () => {
    seed |= 0; seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const saw = (p) => 2 * (p - Math.floor(p + 0.5));
const tri = (p) => 4 * Math.abs(p - Math.floor(p + 0.75) + 0.25) - 1;
const sq = (p) => (p % 1 < 0.5 ? 1 : -1);

class Buf {
  constructor(sec) { this.n = Math.floor(sec * SR); this.d = new Float32Array(this.n); }
  add(t0, dur, fn, gain = 1, wrap = false) {
    const s = Math.floor(t0 * SR), len = Math.floor(dur * SR);
    for (let i = 0; i < len; i++) {
      let idx = s + i;
      if (idx >= this.n) { if (!wrap) break; idx %= this.n; }
      this.d[idx] += fn(i / SR, i / len) * gain;
    }
  }
}

const inst = {
  pluck: (m, dec = 0.5) => { const f = mtof(m); return (t, k) => { const e = Math.min(1, t / 0.004) * Math.exp(-t / dec); return (tri(f * t) * 0.7 + Math.sin(2 * Math.PI * f * 2 * t) * 0.25) * e; }; },
  bell: (m, dec = 1.0) => { const f = mtof(m); return (t) => { const e = Math.min(1, t / 0.005) * Math.exp(-t / dec); return (Math.sin(2 * Math.PI * f * t) + 0.4 * Math.sin(2 * Math.PI * f * 2.01 * t) * Math.exp(-t * 3) + 0.15 * Math.sin(2 * Math.PI * f * 3.5 * t) * Math.exp(-t * 6)) * e * 0.6; }; },
  pad: (m, dur, bright = 0.3) => { const f = mtof(m); return (t) => { const a = Math.min(1, t / 0.6), r = Math.min(1, Math.max(0, (dur - t) / 0.6)); const p1 = f * t, p2 = f * 1.004 * t; return ((saw(p1) + saw(p2)) * 0.25 * bright + (Math.sin(2 * Math.PI * p1) + Math.sin(2 * Math.PI * p2 * 0.5)) * 0.35) * a * r; }; },
  bass: (m, dec = 0.45) => { const f = mtof(m); return (t) => { const e = Math.min(1, t / 0.01) * Math.exp(-t / dec); return (Math.sin(2 * Math.PI * f * t) + 0.35 * saw(f * t) * Math.exp(-t * 6)) * e; }; },
  kick: () => (t) => Math.sin(2 * Math.PI * (45 * t + 75 * (1 - Math.exp(-t * 28)) / 28)) * Math.exp(-t * 18),
  hat: (r) => { let last = 0; return (t) => { const x = r() * 2 - 1; const y = x - last; last = x; return y * Math.exp(-t * 90) * 0.5; }; },
  lead: (m, dec = 0.35) => { const f = mtof(m); let lp = 0; return (t) => { const e = Math.min(1, t / 0.005) * Math.exp(-t / dec); lp += 0.35 * (sq(f * t) * 0.6 + saw(f * t) * 0.4 - lp); return lp * e; }; },
};

function reverb(b, mix = 0.3) {
  const delays = [0.0297, 0.0371, 0.0411, 0.0437, 0.0533].map((d) => Math.floor(d * SR));
  const out = new Float32Array(b.n);
  for (const d of delays) {
    const y = new Float32Array(b.n);
    for (let pass = 0; pass < 3; pass++) {
      for (let i = 0; i < b.n; i++) y[i] = b.d[i] + 0.62 * y[(i - d + b.n) % b.n];
    }
    for (let i = 0; i < b.n; i++) out[i] += y[i] / delays.length;
  }
  for (let i = 0; i < b.n; i++) b.d[i] = b.d[i] * (1 - mix) + out[i] * mix * 0.55;
}

function lowpass(b, a) { let y = 0; for (let i = 0; i < b.n; i++) { y += a * (b.d[i] - y); b.d[i] = y; } }

function writeWav(name, b, peak = 0.85) {
  let max = 0;
  for (let i = 0; i < b.n; i++) max = Math.max(max, Math.abs(b.d[i]));
  const g = max > 0 ? peak / max : 1;
  const buf = Buffer.alloc(44 + b.n * 2);
  buf.write("RIFF", 0); buf.writeUInt32LE(36 + b.n * 2, 4); buf.write("WAVEfmt ", 8);
  buf.writeUInt32LE(16, 16); buf.writeUInt16LE(1, 20); buf.writeUInt16LE(1, 22);
  buf.writeUInt32LE(SR, 24); buf.writeUInt32LE(SR * 2, 28); buf.writeUInt16LE(2, 32); buf.writeUInt16LE(16, 34);
  buf.write("data", 36); buf.writeUInt32LE(b.n * 2, 40);
  for (let i = 0; i < b.n; i++) buf.writeInt16LE(Math.max(-32767, Math.min(32767, Math.round(b.d[i] * g * 32767))), 44 + i * 2);
  fs.writeFileSync(path.join(OUT, name), buf);
  console.log(name, (buf.length / 1024).toFixed(0) + " KB");
}

// ---------- music ----------
const CHORDS = [[57, 60, 64], [53, 57, 60], [48, 55, 64], [55, 59, 62]]; // Am F C G
const PENTA = [57, 60, 62, 64, 67, 69, 72, 74, 76];

function track(name, { bpm, bars, seed, drums, bass, arp, lead, padBright, rev }) {
  const beat = 60 / bpm, barLen = beat * 4, r = rng(seed);
  const b = new Buf(barLen * bars);
  for (let bar = 0; bar < bars; bar++) {
    const ch = CHORDS[bar % 4], t0 = bar * barLen;
    for (const m of ch) b.add(t0, barLen + 0.5, inst.pad(m, barLen + 0.5, padBright), 0.16, true);
    if (bass) {
      const root = ch[0] - 12;
      for (let i = 0; i < 4; i++) if (bass === 1 ? i % 2 === 0 : true) b.add(t0 + i * beat, beat * 1.2, inst.bass(root + (i === 3 && bass === 2 ? 7 : 0)), 0.32, true);
    }
    if (arp) {
      const step = arp === 2 ? beat / 4 : beat / 2, count = Math.round(barLen / step);
      for (let i = 0; i < count; i++) {
        const m = ch[[0, 1, 2, 1][i % 4]] + 12 + (i % 8 >= 4 ? 12 : 0);
        const fn = arp === 2 ? inst.lead(m, 0.18) : inst.pluck(m, 0.45);
        b.add(t0 + i * step, step * 3, fn, arp === 2 ? 0.12 : 0.17, true);
      }
    }
    if (drums) {
      for (let i = 0; i < 4; i++) {
        if (i % 2 === 0 || drums === 2) b.add(t0 + i * beat, 0.3, inst.kick(), 0.5, true);
        b.add(t0 + i * beat + beat / 2, 0.08, inst.hat(r), 0.18, true);
      }
    }
    if (lead && bar % 4 !== 3 || (lead && r() < 0.5)) {
      let pos = 0;
      while (pos < 8) {
        if (r() < 0.55) {
          const near = ch.map((m) => m + 12).concat(PENTA);
          const m = pos === 0 ? ch[Math.floor(r() * 3)] + 12 : PENTA[Math.floor(r() * PENTA.length)];
          const len = r() < 0.3 ? 2 : 1;
          b.add(t0 + pos * beat / 2, beat * len, lead === 2 ? inst.lead(m, 0.5) : inst.bell(m, 1.1), lead === 2 ? 0.2 : 0.3, true);
          pos += len;
        } else pos += 1;
      }
    }
  }
  reverb(b, rev);
  lowpass(b, 0.55);
  writeWav(name, b, 0.8);
}

track("music_dawn.wav", { bpm: 76, bars: 16, seed: 11, drums: 0, bass: 0, arp: 1, lead: 1, padBright: 0.2, rev: 0.45 });
track("music_craft.wav", { bpm: 98, bars: 16, seed: 23, drums: 1, bass: 1, arp: 1, lead: 1, padBright: 0.35, rev: 0.35 });
track("music_future.wav", { bpm: 112, bars: 16, seed: 37, drums: 2, bass: 2, arp: 2, lead: 2, padBright: 0.6, rev: 0.4 });

// ---------- sfx ----------
function sfx(name, sec, build, peak = 0.8) { const b = new Buf(sec); build(b); writeWav(name, b, peak); }
const noise = (r) => () => r() * 2 - 1;

sfx("sfx_hit.wav", 0.25, (b) => {
  const r = rng(5);
  let lp = 0;
  b.add(0, 0.08, (t) => { lp += 0.25 * ((r() * 2 - 1) - lp); return lp * Math.exp(-t * 55); }, 1.2);
  b.add(0, 0.2, (t) => Math.sin(2 * Math.PI * (70 + 90 * Math.exp(-t * 30)) * t) * Math.exp(-t * 22), 1);
});
sfx("sfx_pop.wav", 0.18, (b) => b.add(0, 0.18, (t) => Math.sin(2 * Math.PI * (500 + 900 * t * 5) * t) * Math.exp(-t * 20), 1));
sfx("sfx_build.wav", 0.9, (b) => {
  const r = rng(9);
  for (let i = 0; i < 3; i++) {
    b.add(i * 0.13, 0.12, (t) => (r() * 2 - 1) * Math.exp(-t * 80) * 0.6 + Math.sin(2 * Math.PI * 190 * t) * Math.exp(-t * 35), 1);
  }
  b.add(0.42, 0.45, inst.bell(76, 0.3), 0.5);
  b.add(0.52, 0.45, inst.bell(81, 0.3), 0.5);
});
sfx("sfx_research.wav", 1.4, (b) => [72, 76, 79, 84].forEach((m, i) => b.add(i * 0.11, 1.0, inst.bell(m, 0.5), 0.6)));
sfx("sfx_event.wav", 1.0, (b) => { b.add(0, 0.8, inst.bell(67, 0.4), 0.7); b.add(0.18, 0.8, inst.bell(74, 0.5), 0.7); });
sfx("sfx_click.wav", 0.05, (b) => b.add(0, 0.05, (t) => tri(900 * t) * Math.exp(-t * 90), 1));
sfx("sfx_fail.wav", 0.25, (b) => b.add(0, 0.25, (t) => sq(140 * t - 30 * t * t) * Math.exp(-t * 14) * 0.5, 1));
sfx("sfx_victory.wav", 3.5, (b) => {
  [60, 64, 67, 72, 76, 79, 84].forEach((m, i) => { b.add(i * 0.2, 2.2, inst.bell(m, 0.9), 0.5); });
  [48, 55, 60].forEach((m) => b.add(1.4, 2.0, inst.pad(m, 2.0, 0.3), 0.25));
});
