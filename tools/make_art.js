// Procedural pixel-art atlas. Run: node tools/make_art.js
// Writes assets/town.png (192x176, 16px tiles) - original art, same layout the game expects.
const fs = require("fs");
const zlib = require("zlib");
const path = require("path");

const AW = 192, AH = 176;
const atlas = Buffer.alloc(AW * AH * 4);

const OUT = "#2a1c2e";
const hexRGB = (h) => [parseInt(h.slice(1, 3), 16), parseInt(h.slice(3, 5), 16), parseInt(h.slice(5, 7), 16)];
const fract = (v) => v - Math.floor(v);
const noise = (x, y, s = 0) => fract(Math.sin(x * 127.1 + y * 311.7 + s * 74.7) * 43758.5453);

class Layer {
	constructor(w, h) { this.w = w; this.h = h; this.p = new Array(w * h).fill(null); }
	set(x, y, c) { x = Math.round(x); y = Math.round(y); if (x >= 0 && y >= 0 && x < this.w && y < this.h) this.p[y * this.w + x] = c; }
	get(x, y) { return (x < 0 || y < 0 || x >= this.w || y >= this.h) ? null : this.p[y * this.w + x]; }
	rect(x, y, w, h, c) { for (let j = 0; j < h; j++) for (let i = 0; i < w; i++) this.set(x + i, y + j, c); }
	disc(cx, cy, r, c) { for (let j = -r - 1; j <= r + 1; j++) for (let i = -r - 1; i <= r + 1; i++) if (i * i + j * j <= r * r + 0.5) this.set(cx + i, cy + j, c); }
	line(x0, y0, x1, y1, c, th = 1) {
		const n = Math.max(Math.abs(x1 - x0), Math.abs(y1 - y0)) * 2 + 1;
		for (let i = 0; i <= n; i++) {
			const x = x0 + (x1 - x0) * i / n, y = y0 + (y1 - y0) * i / n;
			for (let a = 0; a < th; a++) for (let b = 0; b < th; b++) this.set(x + a, y + b, c);
		}
	}
	outline(c) {
		const add = [];
		for (let y = -1; y <= this.h; y++) for (let x = -1; x <= this.w; x++) {
			if (this.get(x, y)) continue;
			if (this.get(x + 1, y) || this.get(x - 1, y) || this.get(x, y + 1) || this.get(x, y - 1)) add.push([x, y]);
		}
		for (const [x, y] of add) this.set(x, y, c);
	}
	blit(tx, ty) { // tile coords on the atlas
		for (let y = 0; y < this.h; y++) for (let x = 0; x < this.w; x++) {
			const c = this.p[y * this.w + x];
			if (!c) continue;
			const ax = tx * 16 + x, ay = ty * 16 + y;
			if (ax >= AW || ay >= AH) continue;
			const [r, g, b] = hexRGB(c);
			const o = (ay * AW + ax) * 4;
			atlas[o] = r; atlas[o + 1] = g; atlas[o + 2] = b; atlas[o + 3] = 255;
		}
	}
}

// shaded blob: mask(x,y)->bool; palette [dark, mid, light, highlight]
function shadeMask(L, mask, pal, light = [-0.6, -0.8], seed = 1) {
	const pts = [];
	for (let y = 0; y < L.h; y++) for (let x = 0; x < L.w; x++) if (mask(x, y)) pts.push([x, y]);
	if (!pts.length) return;
	const cx = pts.reduce((a, p) => a + p[0], 0) / pts.length, cy = pts.reduce((a, p) => a + p[1], 0) / pts.length;
	for (const [x, y] of pts) {
		let v = ((x - cx) * light[0] + (y - cy) * light[1]) * 0.18 + (noise(x, y, seed) - 0.5) * 0.55;
		let i = v > 0.62 ? 3 : v > 0.18 ? 2 : v > -0.3 ? 1 : 0;
		L.set(x, y, pal[i]);
	}
}

// ---------------- terrain ----------------
const GR = ["#3f7a35", "#5a9a44", "#74b552", "#95cf6a"];
const DT = ["#8e5a3b", "#b27a4c", "#c8925e", "#dcae7c"];

function grassTile(variant) {
	const L = new Layer(16, 16);
	for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
		const n = noise(x, y, 11 + variant);
		L.set(x, y, n > 0.96 ? GR[3] : n > 0.86 ? GR[2] : n < 0.06 ? GR[0] : GR[1]);
	}
	const blades = [[3, 4], [11, 9], [7, 13], [13, 3]];
	for (const [bx, by] of blades.slice(0, variant === 2 ? 4 : 2)) {
		L.set(bx, by, GR[0]); L.set(bx, by - 1, GR[3]); L.set(bx + 1, by, GR[2]);
	}
	if (variant === 1) { // flowers
		for (const [fx, fy, c] of [[4, 6, "#fff3c4"], [11, 11, "#ffd24a"]]) {
			L.set(fx, fy, c); L.set(fx - 1, fy, "#ffffff"); L.set(fx + 1, fy, "#ffffff"); L.set(fx, fy - 1, "#ffffff"); L.set(fx, fy + 1, "#ffffff"); L.set(fx, fy, "#e8a020");
		}
	}
	return L;
}

function dirtTile(c, r) {
	const gTop = r === 1, gBot = r === 3, gL = c === 0, gR = c === 2;
	const L = new Layer(16, 16);
	for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
		let d = 99, edge = false;
		const wob = (k) => noise(k, c * 3 + r, 5) * 2;
		if (gTop) d = Math.min(d, y - wob(x));
		if (gBot) d = Math.min(d, 15 - y - wob(x + 7));
		if (gL) d = Math.min(d, x - wob(y + 3));
		if (gR) d = Math.min(d, 15 - x - wob(y + 11));
		if (gTop && gL) d = Math.min(d, Math.hypot(x, y) - 5);
		if (gTop && gR) d = Math.min(d, Math.hypot(15 - x, y) - 5);
		if (gBot && gL) d = Math.min(d, Math.hypot(x, 15 - y) - 5);
		if (gBot && gR) d = Math.min(d, Math.hypot(15 - x, 15 - y) - 5);
		const n = noise(x, y, 23);
		if (d < 2.4) {
			// grass rim: darker where it meets dirt
			const rim = d > 1.2;
			L.set(x, y, rim ? GR[0] : (n > 0.85 ? GR[3] : n > 0.5 ? GR[2] : GR[1]));
		} else if (d < 3.6) {
			L.set(x, y, DT[0]); // soft shadow under the grass lip
		} else {
			L.set(x, y, n > 0.94 ? DT[3] : n > 0.78 ? DT[2] : n < 0.12 ? DT[0] : DT[1]);
		}
	}
	return L;
}

// ---------------- vegetation ----------------
const LEAF_G = ["#2f6a3a", "#3f8a43", "#5cac4f", "#86cf68"];
const LEAF_A = ["#a8441e", "#d06a22", "#eb9330", "#ffc65a"];
const BARK = ["#3e2a2a", "#5c3c33", "#7a5440", "#98705a"];

function trunk(L, x, y0, y1, w = 2) {
	for (let y = y0; y <= y1; y++) {
		for (let i = 0; i < w; i++) L.set(x + i, y, i === 0 ? BARK[2] : BARK[1]);
		if (y > y1 - 2) { L.set(x - 1, y, BARK[1]); L.set(x + w, y, BARK[0]); }
	}
}

function roundTree(h, pal, seed) {
	const L = new Layer(16, h);
	const cy = h === 32 ? 12 : 6, r = h === 32 ? 8 : 5;
	trunk(L, 7, cy + r - 2, h - 2, 2);
	const blobs = [[8, cy, r], [5, cy + 2, r - 2], [11, cy + 2, r - 2], [8, cy - 3, r - 3]];
	shadeMask(L, (x, y) => blobs.some(([bx, by, br]) => (x - bx) ** 2 + (y - by) ** 2 <= br * br), pal, [-0.7, -0.9], seed);
	L.outline(OUT);
	return L;
}

function pineTree(h, seed) {
	const L = new Layer(16, h);
	const big = h === 32;
	const tiers = big ? [[1, 11, 5.5], [8, 19, 7], [15, 26, 7.8]] : [[0, 6, 4.5], [4, 12, 6.5]];
	trunk(L, 7, big ? 24 : 11, h - 2, 2);
	shadeMask(L, (x, y) => tiers.some(([a, b, hw]) => y >= a && y <= b && Math.abs(x - 7.5) <= 0.8 + (y - a) / (b - a) * hw), LEAF_G, [-0.7, -0.9], seed);
	// snow-free but add darker undersides per tier
	for (const [, b] of tiers) for (let x = 0; x < 16; x++) if (L.get(x, b) && L.get(x, b) !== OUT) L.set(x, b, LEAF_G[0]);
	L.outline(OUT);
	return L;
}

function bush() {
	const L = new Layer(16, 16);
	const blobs = [[5, 9, 4.6], [10, 9, 5], [8, 6.5, 4.8]];
	shadeMask(L, (x, y) => blobs.some(([bx, by, br]) => (x - bx) ** 2 + (y - by) ** 2 <= br * br) && y < 14, LEAF_G, [-0.7, -0.9], 4);
	L.outline(OUT);
	return L;
}

function tuft() {
	const L = new Layer(16, 16);
	const blades = [[4, 5, -1], [6, 8, 0], [8, 6, 1], [10, 9, 1], [12, 5, 2], [7, 4, -2]];
	for (const [x, h, lean] of blades) {
		for (let i = 0; i < h; i++) {
			const bx = x + Math.round(lean * i / h * 1.5);
			const y = 14 - i;
			L.set(bx, y, i === h - 1 ? LEAF_G[3] : (i > h / 2 ? LEAF_G[2] : LEAF_G[1]));
			L.set(bx + 1, y, LEAF_G[0]);
		}
	}
	return L;
}

// ---------------- buildings ----------------
const BLUE = { roof: ["#2e3f66", "#44609a", "#6485c4", "#8caae0"], wall: ["#a08a6a", "#c9b48f", "#e6d5b0", "#f6ecd0"] };
const RED = { roof: ["#6e2a2a", "#a8432f", "#d0613d", "#f08a5c"], wall: ["#7c5a44", "#a67c5a", "#c79c74", "#e0bd94"] };

function roofTile(kind, pal) { // 16x32; kind 0 left, 1 mid, 2 right
	const L = new Layer(16, 32);
	for (let y = 0; y < 32; y++) for (let x = 0; x < 16; x++) {
		let c;
		if (y < 24) {
			const row = Math.floor(y / 4), off = (row % 2) * 4;
			const sx = (x + off) % 8, sy = y % 4;
			c = sy === 3 ? pal.roof[0] : sx === 7 ? pal.roof[1] : (sy === 0 ? pal.roof[3] : (noise(x, y, 7) > 0.8 ? pal.roof[3] : pal.roof[2]));
			if (y < 2) c = pal.roof[3];
		} else if (y < 28) { // eave
			c = y === 24 ? OUT : (y === 27 ? pal.roof[0] : pal.roof[1]);
		} else { // upper wall under eave: shadowed
			c = y === 28 ? "#00000000" : (noise(x, y, 3) > 0.85 ? pal.wall[1] : pal.wall[2]);
			if (y === 28) c = pal.wall[0];
		}
		L.set(x, y, c);
	}
	if (kind === 0) { for (let y = 0; y < 32; y++) L.set(0, y, OUT); for (let y = 24; y < 28; y++) L.set(1, y, pal.roof[0]); }
	if (kind === 2) { for (let y = 0; y < 32; y++) L.set(15, y, OUT); for (let y = 24; y < 28; y++) L.set(14, y, pal.roof[0]); }
	for (let x = 0; x < 16; x++) L.set(x, 0, OUT);
	return L;
}

function wallBase(pal, seed) {
	const L = new Layer(16, 16);
	for (let y = 0; y < 16; y++) for (let x = 0; x < 16; x++) {
		const n = noise(x, y, seed);
		L.set(x, y, n > 0.9 ? pal.wall[3] : n < 0.15 ? pal.wall[1] : pal.wall[2]);
		if (y === 15) L.set(x, y, pal.wall[0]);
	}
	return L;
}

function windowTile(pal) {
	const L = wallBase(pal, 31);
	L.rect(3, 2, 10, 11, OUT);
	L.rect(4, 3, 8, 9, "#7fb7e8");
	L.rect(4, 3, 8, 3, "#a8d6f5");
	L.rect(7, 3, 2, 9, BARK[2]);
	L.rect(4, 7, 8, 1, BARK[2]);
	L.rect(2, 12, 12, 2, BARK[2]); L.rect(2, 14, 12, 1, BARK[0]);
	L.set(5, 4, "#ffffff"); L.set(6, 4, "#ffffff");
	return L;
}

function doorTile(pal) {
	const L = wallBase(pal, 41);
	L.rect(3, 1, 10, 15, OUT);
	L.rect(4, 2, 8, 14, BARK[2]);
	for (let x = 4; x < 12; x += 2) L.rect(x, 2, 1, 14, BARK[1]);
	L.rect(4, 2, 8, 1, BARK[3]);
	L.set(10, 9, "#ffd24a"); L.set(10, 10, "#c9962a");
	L.set(3, 1, "#00000000");
	L.set(3, 1, pal.wall[2]); L.set(12, 1, pal.wall[2]);
	return L;
}

const ST = ["#4c4f69", "#6e7290", "#929ab8", "#b9c1d8"];
function stoneWall(L, y0, y1, seed) {
	for (let y = y0; y < y1; y++) for (let x = 0; x < 16; x++) {
		const row = Math.floor(y / 4), off = (row % 2) * 4;
		const sx = (x + off) % 8, sy = y % 4;
		const n = noise(x, y, seed);
		let c = n > 0.88 ? ST[3] : n < 0.2 ? ST[1] : ST[2];
		if (sy === 3) c = ST[0];
		else if (sx === 7) c = ST[1];
		else if (sy === 0 && n > 0.3) c = ST[3];
		L.set(x, y, c);
	}
}

function stoneTop() {
	const L = new Layer(16, 16);
	stoneWall(L, 6, 16, 51);
	for (let x = 0; x < 16; x++) for (let y = 0; y < 6; y++) {
		if ((x % 8) < 5) L.set(x, y, y === 0 ? ST[3] : (x % 8 === 4 ? ST[1] : ST[2]));
	}
	for (let x = 0; x < 16; x++) L.set(x, 6, ST[0]);
	return L;
}

function stoneMid() { const L = new Layer(16, 16); stoneWall(L, 0, 16, 52); return L; }

function stoneBottom(door) {
	const L = new Layer(16, 16);
	stoneWall(L, 0, 16, 53);
	for (let x = 0; x < 16; x++) { L.set(x, 14, ST[1]); L.set(x, 15, ST[0]); }
	if (door) {
		L.rect(3, 3, 10, 13, OUT);
		L.rect(4, 4, 8, 12, BARK[2]);
		for (let x = 5; x < 12; x += 3) L.rect(x, 4, 1, 12, BARK[1]);
		L.rect(4, 4, 8, 1, BARK[3]);
		for (const [x, y] of [[3, 3], [12, 3]]) L.set(x, y, ST[2]);
		L.set(10, 10, "#ffd24a");
	} else {
		L.rect(6, 3, 4, 7, OUT);
		L.rect(7, 4, 2, 5, "#1a1424");
	}
	return L;
}

// ---------------- emblems ----------------
const METAL = ["#4a5068", "#7c849e", "#aab3cc", "#dde4f2"];
function iconLayer() { return new Layer(16, 16); }
function finish(L) { L.outline(OUT); return L; }

const icons = {
	axe() { const L = iconLayer(); L.line(4, 14, 11, 4, BARK[2], 2); L.rect(8, 2, 5, 6, METAL[2]); L.rect(10, 2, 3, 6, METAL[1]); L.rect(8, 2, 2, 2, METAL[3]); L.rect(13, 3, 1, 4, METAL[3]); return finish(L); },
	pick() { const L = iconLayer(); L.line(8, 5, 8, 14, BARK[2], 2); L.line(2, 7, 8, 3, METAL[2], 2); L.line(14, 7, 8, 3, METAL[2], 2); L.line(8, 3, 8, 4, METAL[3], 2); L.set(2, 6, METAL[3]); L.set(3, 5, METAL[3]); return finish(L); },
	pot() { const L = iconLayer(); shadeMask(L, (x, y) => ((x - 8) ** 2 / 36 + (y - 9) ** 2 / 20) <= 1, ["#8c4a2a", "#b8643c", "#d98a56", "#f2b07a"], [-0.7, -0.9], 9); L.rect(4, 4, 8, 2, "#d98a56"); L.rect(5, 5, 6, 1, "#3a2020"); return finish(L); },
	flame() { const L = iconLayer(); shadeMask(L, (x, y) => { const dy = (y - 3) / 11; return y >= 2 && y <= 14 && Math.abs(x - 8) <= (Math.sin(Math.min(1, dy) * Math.PI * 0.9) * 4.6 + 0.2); }, ["#d63a1c", "#f2641c", "#ffa028", "#ffe066"], [0, -1], 6); L.disc(8, 11, 2, "#fff2a8"); return finish(L); },
	anvil() { const L = iconLayer(); L.rect(2, 4, 12, 4, METAL[2]); L.rect(2, 4, 12, 1, METAL[3]); L.rect(1, 5, 2, 2, METAL[2]); L.rect(5, 8, 6, 3, METAL[1]); L.rect(3, 11, 10, 3, METAL[0]); L.rect(4, 3, 4, 1, "#ff9a3c"); return finish(L); },
	coin() { const L = iconLayer(); L.disc(8, 8, 6, "#c9962a"); L.disc(8, 8, 5, "#f2c14a"); L.rect(5, 4, 3, 2, "#fff0a0"); L.rect(7, 5, 2, 7, "#c9962a"); L.rect(6, 6, 4, 1, "#c9962a"); L.rect(6, 10, 4, 1, "#c9962a"); return finish(L); },
	book() { const L = iconLayer(); L.rect(2, 4, 6, 9, "#f4ecd2"); L.rect(8, 4, 6, 9, "#e2d6b4"); L.rect(7, 3, 2, 11, "#7a2e3a"); L.rect(2, 13, 12, 1, "#7a2e3a"); for (let y = 6; y < 12; y += 2) { L.rect(3, y, 3, 1, "#a89c80"); L.rect(10, y, 3, 1, "#a89c80"); } return finish(L); },
	cap() { const L = iconLayer(); L.line(2, 7, 8, 3, "#3b3f5e", 2); L.line(13, 7, 8, 3, "#3b3f5e", 2); L.line(2, 7, 8, 11, "#3b3f5e", 2); L.line(13, 7, 8, 11, "#3b3f5e", 2); L.rect(3, 7, 10, 2, "#555b86"); L.rect(4, 10, 8, 3, "#3b3f5e"); L.line(12, 8, 12, 12, "#f2c14a", 1); L.rect(11, 12, 3, 2, "#f2c14a"); return finish(L); },
	gear() { const L = iconLayer(); for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4; L.disc(8 + Math.cos(a) * 6, 8 + Math.sin(a) * 6, 1.5, METAL[2]); } L.disc(8, 8, 5, METAL[2]); L.disc(8, 8, 4, METAL[1]); L.rect(5, 5, 3, 2, METAL[3]); L.disc(8, 8, 2, "#1a1424"); return finish(L); },
	flask() { const L = iconLayer(); L.rect(6, 2, 4, 5, "#cfe7f5"); L.rect(5, 2, 6, 1, "#ffffff"); shadeMask(L, (x, y) => y >= 7 && y <= 14 && Math.abs(x - 8) <= (y - 6) * 0.85, ["#2e9a62", "#46c27c", "#7de8a4", "#c4ffd8"], [-0.5, -0.9], 3); L.rect(7, 3, 1, 4, "#ffffff"); return finish(L); },
	sprout() { const L = iconLayer(); L.rect(7, 7, 2, 7, "#3f8a43"); L.rect(5, 13, 6, 2, BARK[2]); shadeMask(L, (x, y) => ((x - 4) ** 2 / 12 + (y - 6) ** 2 / 5) <= 1, LEAF_G, [-0.6, -0.8], 12); shadeMask(L, (x, y) => ((x - 12) ** 2 / 12 + (y - 5) ** 2 / 5) <= 1, LEAF_G, [-0.6, -0.8], 13); return finish(L); },
};

// ---------------- compose ----------------
[1, 0, 2].forEach((variant, col) => grassTile(variant).blit(col, 0));
for (let r = 1; r <= 3; r++) for (let c = 0; c < 3; c++) dirtTile(c, r).blit(c, r);

roundTree(32, LEAF_A, 3).blit(3, 0);
pineTree(32, 5).blit(4, 0);
roundTree(16, LEAF_A, 8).blit(3, 2);
pineTree(16, 9).blit(4, 2);
bush().blit(5, 0);
tuft().blit(5, 1);

for (const [c0, pal] of [[0, BLUE], [4, RED]]) {
	for (let i = 0; i < 3; i++) roofTile(i, pal).blit(c0 + i, 4);
	windowTile(pal).blit(c0, 7);
	doorTile(pal).blit(c0 + 1, 7);
}
for (let c = 0; c < 3; c++) { stoneTop().blit(c, 8); stoneMid().blit(c, 9); stoneBottom(c === 1).blit(c, 10); }

const em = { "9,10": "axe", "7,9": "pick", "8,10": "pot", "10,10": "flame", "9,8": "anvil", "10,7": "coin", "9,7": "book", "11,7": "cap", "9,9": "gear", "11,10": "flask", "8,9": "sprout" };
for (const [k, name] of Object.entries(em)) { const [c, r] = k.split(",").map(Number); icons[name]().blit(c, r); }

// ---------------- PNG ----------------
function crc32(buf) {
	let c, crc = 0xffffffff;
	for (let n = 0; n < buf.length; n++) { c = (crc ^ buf[n]) & 0xff; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; crc = (crc >>> 8) ^ c; }
	return (crc ^ 0xffffffff) >>> 0;
}
function chunk(type, data) {
	const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
	const td = Buffer.concat([Buffer.from(type), data]);
	const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
	return Buffer.concat([len, td, crc]);
}
const raw = Buffer.alloc((AW * 4 + 1) * AH);
for (let y = 0; y < AH; y++) { raw[y * (AW * 4 + 1)] = 0; atlas.copy(raw, y * (AW * 4 + 1) + 1, y * AW * 4, (y + 1) * AW * 4); }
const ihdr = Buffer.alloc(13); ihdr.writeUInt32BE(AW, 0); ihdr.writeUInt32BE(AH, 4); ihdr[8] = 8; ihdr[9] = 6;
const png = Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
const outPath = path.join(__dirname, "..", "assets", "town.png");
fs.writeFileSync(outPath, png);
console.log("wrote", outPath);
