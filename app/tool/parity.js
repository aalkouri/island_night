// Writes test/parity.json: numbers taken from the website's own code, for test/parity_test.dart to compare against. Run: node tool/parity.js (from app/)
const fs = require('fs'), path = require('path'), RC = require('../../public/recipes.js');
const src = fs.readFileSync(path.join(__dirname, '../../server.js'), 'utf8');
const pick = (a, b) => { const i = src.indexOf(a), j = src.indexOf(b, i); if (i < 0 || j < 0) throw new Error('server.js changed: ' + a); return src.slice(i, j); };
const code = 'const R = 3600, WORLD_R = 24000, ISL_GAP = 450;\n' + pick('function seeded(code)', '// outer islands come') + pick('function islandsClash', 'function genIslandsLegacy') + pick('function genIslands(code', 'function islandRes');
const { seeded, genIslands } = new Function('RC', code + 'return { seeded, genIslands };')(RC);
const out = { codes: {}, camp: [], fuel: [], snow: [], biome: [] };
for (const c of ['ABCD', 'WXYZ', 'QRST', 'MNPL', 'ZZZZ', 'HGFE']) { const r = seeded(c + '#1'); out.codes[c] = { rnd: Array.from({ length: 50 }, r), isl: genIslands(c).map(i => [i.x, i.y, i.r, i.b, i.s || 0]) }; }
for (let l = 1; l <= RC.FIRE_MAX; l++) { out.camp.push(RC.camp(l)); out.fuel.push(RC.fuelMax(l)); }
const r = seeded('points'), isl = genIslands('ABCD');
for (let k = 0; k < 2000; k++) { const x = (r() - .5) * 7200, y = (r() - .5) * 7200; out.snow.push([x, y, RC.inSnow(x, y) ? 1 : 0]); }
for (let k = 0; k < 2000; k++) { const n = 1 + Math.floor(r() * (isl.length - 1)), i = isl[n], x = i.x + (r() - .5) * 2 * i.r, y = i.y + (r() - .5) * 2 * i.r; out.biome.push([n, x, y, RC.biomeAt(i.x, i.y, i.r, i.b, x, y), RC.inIsland(i, x, y) ? 1 : 0]); }
fs.writeFileSync(path.join(__dirname, '../test/parity.json'), JSON.stringify(out));
console.log('ok', Object.values(out.codes).map(c => c.isl.length));
