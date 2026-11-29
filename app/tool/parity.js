// Writes test/parity.json: numbers taken from the website's own code, for test/parity_test.dart to compare against. Run: node tool/parity.js (from app/)
const fs = require('fs'), path = require('path'), RC = require('../../public/recipes.js');
const src = fs.readFileSync(path.join(__dirname, '../../server.js'), 'utf8');
const pick = (a, b) => { const i = src.indexOf(a), j = src.indexOf(b, i); if (i < 0 || j < 0) throw new Error('server.js changed: ' + a); return src.slice(i, j); };
const code = "const CAMP_CLEAR = RC.camp(RC.FIRE_MAX) + 30, GOLD_P = .01, HP = {};" + 'const R = 3600, WORLD_R = 24000, ISL_GAP = 450;\n' + pick('function seeded(code)', '// outer islands come') + pick('function islandsClash', 'function genIslandsLegacy') + pick('function genIslands(code', '// end-of-run payout') + pick('function genLoot(', '// ---------- cabins in the forest') + pick('function genLava(', '// villages:') + pick('function genVillages(', 'const SLOTS') + pick('const CAB_WALL', '// lava pools:');
// Node versions sort with a random comparison in different ways (so may a server and this PC); the app always does it like this
function shuffled4(rnd) { const a = [0, 1, 2, 3]; for (let s = 1; s < 4; s++) { let l = 0, r = s; const v = a[s]; while (l < r) { const m = l + ((r - l) >> 1); if (rnd() - .5 < 0) r = m; else l = m + 1; } a.splice(s, 1); a.splice(l, 0, v); } return a; }
const { seeded, genIslands, islandRes, genLoot, genLava, genVillages, genCabins, cabinSegments } = new Function('RC', code.replace('[0, 1, 2, 3].sort(() => rnd() - .5)', 'shuffled4(rnd)') + shuffled4 + 'return { seeded, genIslands, islandRes, genLoot, genLava, genVillages, genCabins, cabinSegments };')(RC);
const out = { codes: {}, camp: [], fuel: [], snow: [], biome: [] };
for (const c of ['ABCD', 'WXYZ', 'QRST', 'MNPL', 'ZZZZ', 'HGFE']) { const r = seeded(c + '#1'); out.codes[c] = { rnd: Array.from({ length: 50 }, r), isl: genIslands(c).map(i => [i.x, i.y, i.r, i.b, i.s || 0]) }; }
out.places = {};
for (const c of ['ABCD', 'WXYZ']) {   // resources (counts per island, and all of island 5), loot spots, lava pools
  const isl = genIslands(c), loot = genLoot(isl, c), res = isl.map((i, k) => k ? islandRes(i, k, c) : []);
  const lava = genLava(isl, c, loot), cb = genCabins(isl, c, loot);
  out.places[c] = { villages: genVillages(isl, c, loot, lava).map(v => [v.id, v.isl, v.x, v.y, v.seed, v.cult || 0]),
    cabins: cb.cabins.map(b => [b.id, b.isl, b.x, b.y, b.w, b.h, b.doors.map(d => [d.side, d.pos]), b.divs, b.decor, cabinSegments(b).map(s => [s.x, s.y, s.len, s.rot, s.r])]), cabLoot: cb.loot.map(l => [l.id, l.isl, l.seed, l.tier, l.cx, l.cy, l.cab, l.kind]), n: res.map(r => r.length), five: res[5].map(r => [r.k, r.x, r.y]), loot: loot.map(l => [l.id, l.isl, l.x, l.y, l.b, l.seed, l.tier, l.cx, l.cy, l.trader, l.tx, l.ty, l.tw || 0]), lava: genLava(isl, c, loot).map(l => [l.isl, l.x, l.y, l.r]) };
}
for (let l = 1; l <= RC.FIRE_MAX; l++) { out.camp.push(RC.camp(l)); out.fuel.push(RC.fuelMax(l)); }
const r = seeded('points'), isl = genIslands('ABCD');
for (let k = 0; k < 2000; k++) { const x = (r() - .5) * 7200, y = (r() - .5) * 7200; out.snow.push([x, y, RC.inSnow(x, y) ? 1 : 0]); }
for (let k = 0; k < 2000; k++) { const n = 1 + Math.floor(r() * (isl.length - 1)), i = isl[n], x = i.x + (r() - .5) * 2 * i.r, y = i.y + (r() - .5) * 2 * i.r; out.biome.push([n, x, y, RC.biomeAt(i.x, i.y, i.r, i.b, x, y), RC.inIsland(i, x, y) ? 1 : 0]); }
fs.writeFileSync(path.join(__dirname, '../test/parity.json'), JSON.stringify(out));
console.log('ok', Object.values(out.codes).map(c => c.isl.length));
