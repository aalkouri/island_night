#!/usr/bin/env node
'use strict';
// Builds the game for the web portals (itch.io, Game Jolt, Newgrounds, Playgama, CrazyGames, ...) as a folder and a zip in dist/:
// public/ at the root, index.html on top, PixiJS inside (no CDN), window.PORTAL=1 (guests first, email sign-in optional, no Google/Apple) and window.GAME_BASE = the live server.
//   node deploy/portal-zip.js               -> dist/island-night-portal/ + .zip, with the Playgama Bridge v2 SDK as the first script in <head>
//   node deploy/portal-zip.js --no-bridge   -> dist/island-night-portal-nobridge/ + .zip, no Bridge script and no Bridge config (CrazyGames and the rest)
// With Bridge, a small loader starts Bridge and reads Bridge storage (at most 8 s) before any game script loads, as Playgama's required startup order says.
const fs = require('fs'), path = require('path'), { execFileSync } = require('child_process');
const ROOT = path.join(__dirname, '..'), PUB = path.join(ROOT, 'public'), DIST = path.join(ROOT, 'dist');
const bridge = !process.argv.includes('--no-bridge'), base = process.env.GAME_BASE || 'https://island.alkouri.com';
const BRIDGE_SDK = 'https://bridge.playgama.com/v2/stable/playgama-bridge.js', PIXI = 'https://cdn.jsdelivr.net/npm/pixi.js@7.4.2/dist/pixi.min.js';
const name = 'island-night-portal' + (bridge ? '' : '-nobridge'), out = path.join(DIST, name), zip = out + '.zip';

(async () => {
  fs.rmSync(out, { recursive: true, force: true }); fs.rmSync(zip, { force: true }); fs.mkdirSync(out, { recursive: true });
  fs.cpSync(PUB, out, { recursive: true });
  for (const f of ['code.html', 'delete-account.html'].concat(bridge ? [] : ['playgama-bridge-config.json'])) fs.rmSync(path.join(out, f), { force: true });   // website-only pages

  const pixiCache = path.join(DIST, '.cache', 'pixi-7.4.2.min.js');   // fetched once, then reused
  if (!fs.existsSync(pixiCache)) { const r = await fetch(PIXI); if (!r.ok) throw new Error('PixiJS download failed: ' + r.status); fs.mkdirSync(path.dirname(pixiCache), { recursive: true }); fs.writeFileSync(pixiCache, Buffer.from(await r.arrayBuffer())); }
  const pixi = fs.readFileSync(pixiCache, 'utf8'); if (!/pixi\.js - v7\.4\.2/.test(pixi.slice(0, 400))) throw new Error('the cached PixiJS is not v7.4.2: delete ' + pixiCache);
  fs.writeFileSync(path.join(out, 'pixi.min.js'), pixi);

  let html = fs.readFileSync(path.join(PUB, 'index.html'), 'utf8');
  const srcs = []; html = html.replace(/<script src="([^"]+)"><\/script>\s*/g, (m, s) => { srcs.push(s === PIXI ? 'pixi.min.js' : s); return ''; });
  if (!srcs.includes('pixi.min.js') || !srcs.includes('game.js')) throw new Error('index.html scripts not as expected: ' + srcs.join(', '));
  const bad = srcs.filter(s => /^(https?:)?\/\//.test(s)); if (bad.length) throw new Error('external scripts left: ' + bad.join(', '));
  const keys = JSON.parse(fs.readFileSync(path.join(PUB, 'store.js'), 'utf8').match(/L\.KEYS = (\[[^\]]*\])/)[1].replace(/'/g, '"'));
  const head = (bridge ? '<script src="' + BRIDGE_SDK + '"></script>\n' : '') + '<script>window.PORTAL=1;window.GAME_BASE=' + JSON.stringify(base) + ';</script>\n';
  const loader = `<script>(function(){var L=${JSON.stringify(srcs)},K=${JSON.stringify(keys)},b=window.bridge,T=function(ms){return new Promise(function(r){setTimeout(r,ms)})};
function go(i){if(i>=L.length)return;var s=document.createElement('script');s.src=L[i];s.async=false;s.onload=s.onerror=function(){go(i+1)};document.body.appendChild(s)}
var p=Promise.resolve();if(b&&b.initialize){var late=false;p=Promise.race([Promise.resolve().then(function(){return b.initialize()}),T(8000)]).then(function(){if(!b.isInitialized||!b.storage)return;return Promise.race([b.storage.get(K,false).then(function(v){if(late)return;var o={};for(var i=0;i<K.length;i++)if(v&&v[i]!=null&&v[i]!=='')o[K[i]]=String(v[i]);window.PSTORE=o}),T(4000).then(function(){late=true})])}).catch(function(e){console.warn('Playgama Bridge did not start',e)})}
p.then(function(){go(0)})})();</script>\n`;
  if (!/<head>/.test(html) || !/<\/body>/.test(html)) throw new Error('index.html has no <head> or </body>');
  html = html.replace('<head>', '<head>\n' + head).replace('</body>', loader + '</body>');
  fs.writeFileSync(path.join(out, 'index.html'), html);

  const files = fs.readdirSync(out);
  const tar = 'C:\\Windows\\System32\\tar.exe';   // Windows' bsdtar writes proper zips (forward slashes); elsewhere use zip
  if (fs.existsSync(tar)) execFileSync(tar, ['-a', '-cf', zip, ...files], { cwd: out }); else execFileSync('zip', ['-qr', zip, '.'], { cwd: out });
  let n = 0; (function walk(d) { for (const f of fs.readdirSync(d, { withFileTypes: true })) f.isDirectory() ? walk(path.join(d, f.name)) : n++; })(out);
  console.log('built', path.relative(ROOT, zip), Math.round(fs.statSync(zip).size / 1024) + ' KB,', n, 'files, Bridge ' + (bridge ? 'v2' : 'off') + ', GAME_BASE ' + base);
})().catch(e => { console.error(e.message || e); process.exit(1); });
