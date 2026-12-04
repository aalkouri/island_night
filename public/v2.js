'use strict';
// What the phone app added to the game, on the page: the crafting menu's pictures, the campfire recording, turret heads, the aim line of a gun,
// ACT dragging, the guide for new players, daily quests, and boats seen from three sides with riders at their seats.
// (guideOpen, actStick, QDAY and the other state these use are declared at the top of game.js, which reads them)
const TOUCH = (() => { try { return matchMedia('(pointer: coarse)').matches; } catch (e) { return false; } })();
function wsSend(o) { if (ws && ws.readyState === 1) ws.send(JSON.stringify(o)); }
Object.assign(SDEF, { gun: { tex: T_TURRET, ay: .85, base: .9, sh: 1.5, hy: 12 }, flame: { tex: T_TURRET, ay: .85, base: .9, sh: 1.5, hy: 12 }, dish: { tex: T_TURRET, ay: .85, base: 1.1, sh: 2.4, hy: 14 } });   // (code-drawn stand-ins; the pictures are in sprites.js)

// ---- the crafting menu's pictures
const CRAFT_PIC = { bench: 'bench', axe: 'axe', pick: 'pick', spear: 'spear', chest: 'chest', pot: 'pot', smelter: 'smelter', boat: 'boat', spike: 'spike_trap', campfire: 'campfire', wall: 'wall', gate: 'gate', rockwall: 'rock_wall', rockgate: 'rock_gate', metalwall: 'metal_wall', metalgate: 'metal_gate', gunturret: 'turret_base', flameturret: 'turret_base', dish: 'dish' };
function craftPic(r) {
  const n = CRAFT_PIC[r.id]; if (!n) return r.e;
  const im = '<img src="sprites/' + n + '.webp" alt="" style="width:38px;height:38px;object-fit:contain;display:block">';
  return r.kind === 'gun' || r.kind === 'flame' ? '<span style="position:relative;display:block">' + im + '<span style="position:absolute;right:-5px;bottom:-5px;font-size:15px">' + r.e + '</span></span>' : im;
}
function inFireLight(x, y) {
  if (!S) return false; if (S.f[0] > 0 && Math.hypot(x, y) < S.f[3]) return true;
  for (const c of S.cf || []) if (c[3] > 0 && Math.hypot(x - c[1], y - c[2]) < c[6]) return true; return false;
}

// ---- a real crackling fire (sound/fire.ogg) in place of the generated one, once the browser lets it play
// It plays through Web Audio (SFX.fire), so its loudness follows how near the fire is on every device: a phone (iPhone, iPad) ignores
// an <audio> element's volume, which kept the fire at full loudness everywhere. Only if Web Audio cannot decode it is the element used,
// and then it is stopped outright away from a fire (its own loudness is tracked here, never read back from the element).
function fireVol(v) {
  const tgt = SFX.isMuted() ? 0 : Math.max(0, Math.min(1, v));
  if (SFX.fire(tgt)) { fireOn = true; if (fireOgg && !fireOgg.paused) { fireOgg.pause(); fireOgg._try = 0; } return; }
  if (fireOgg === null) { try { fireOgg = new Audio('sound/fire.ogg'); fireOgg.loop = true; fireOgg.volume = 0; fireOgg._v = 0; } catch (e) { fireOgg = false; } }
  if (!fireOgg) return;
  fireOgg._v = Math.max(0, Math.min(1, fireOgg._v + (tgt - fireOgg._v) * .15)); try { fireOgg.volume = fireOgg._v; } catch (e) { }
  if (tgt > .01 && fireOgg.paused && !fireOgg._try) { fireOgg._try = 1; try { const p = fireOgg.play(); if (p && p.then) p.then(() => { fireOn = true; }).catch(() => { setTimeout(() => { fireOgg._try = 0; }, 1500); }); } catch (e) { } }
  if (tgt <= .01 && fireOgg._v < .03 && !fireOgg.paused) { fireOgg.pause(); fireOgg._try = 0; }
}

// ---- turrets: the head turns to what it shoots at; the aim line of a gun; the merchant's lantern
const T_GUNHEAD = tex(64, 28, g => { g.fillStyle = '#2f3338'; g.fillRect(26, 10, 34, 8); g.fillStyle = '#1c1f22'; g.fillRect(56, 9, 6, 10); g.fillStyle = '#5b6068'; circ(g, 20, 14, 12); g.fillStyle = '#7d848d'; circ(g, 18, 12, 6); g.fillStyle = '#d32f2f'; circ(g, 20, 14, 3); });
const T_FLAMEHEAD = tex(64, 28, g => { g.fillStyle = '#4a3a2a'; g.fillRect(26, 9, 26, 10); g.fillStyle = '#222222'; g.fillRect(50, 7, 10, 14); g.fillStyle = '#c0561f'; circ(g, 20, 14, 12); g.fillStyle = '#e8873a'; circ(g, 18, 12, 6); g.fillStyle = '#ffd54f'; circ(g, 20, 14, 3); });
function v2Step(dt, me) {
  for (const id in structE) {
    const e = structE[id]; if (e.k !== 'gun' && e.k !== 'flame') continue;
    if (!e.head) { const h = e.head = new PIXI.Sprite(e.k === 'gun' ? T_GUNHEAD : T_FLAMEHEAD); h.anchor.set(20 / 64, .5); h.y = -32; e.c.addChild(h); e.ha = e.tang || 0; }
    e.ha = angLerp(e.ha, e.tang || 0, Math.min(1, dt * 12)); e.head.rotation = e.ha; e.head.scale.set(.8, Math.cos(e.ha) < 0 ? -.8 : .8); e.head.tint = e.spr.tint; e.head.alpha = e.spr.alpha;
    const mx = e.x + Math.cos(e.ha) * 34, my = e.y - 32 + Math.sin(e.ha) * 34;
    if (e.k === 'gun') { if (e.fr && !e.frWas) { burst(mx, my, 4, 0xffe9a0, 120, true, .09); const d = Math.hypot(e.x - me.x, e.y - me.y); if (d < 900) SFX.pop(d, e.x - me.x); } }
    else if (e.fr) { e.ft = (e.ft || 0) - dt; while (e.ft <= 0) { e.ft += .03; const a = e.ha + rnd(-.4, .4), v = rnd(260, 420); emit(overL, T_GLOW, mx, my, Math.cos(a) * v, Math.sin(a) * v, rnd(.3, .45), .1, .35, Math.random() < .5 ? 0xff7a1e : 0xffc04a, .9, true, 0); } }
    e.frWas = e.fr;
  }
  for (const k in ents2) {   // a gun being aimed: a short thin dashed line that fills up until the shot
    const e = ents2[k]; if (e.kind !== 'p') continue; const pr = e.d[38] || 0;
    if (!pr || e.d[10]) { if (e.aimG) e.aimG.visible = false; continue; }
    if (!e.aimG) { e.aimG = new PIXI.Graphics(); e.c.addChild(e.aimG); }
    const g = e.aimG, a = (e.d[39] || 0) / 100, f = pr / 100, ca = Math.cos(a), sa = Math.sin(a); g.visible = true; g.clear();
    for (let i = 0; i < 6; i++) { const r0 = 26 + i * 13, r1 = r0 + 7, on = (i + 1) / 6 <= f; g.lineStyle(1.5, on ? 0xffd000 : 0xffffff, on ? .95 : .55); g.moveTo(ca * r0, sa * r0 - 8); g.lineTo(ca * r1, sa * r1 - 8); }
  }
  if (VENDOR) {
    if (!VENDOR.lamp) { const l = VENDOR.lamp = new PIXI.Sprite(T_GLOW); l.anchor.set(.5); l.blendMode = BM.ADD; l.tint = 0xffc266; l.position.set(13, -8); VENDOR.c.addChild(l); }
    VENDOR.lamp.scale.set(.42 + Math.sin(T * 9) * .03); VENDOR.lamp.alpha = .3 + .55 * darkness(S.c) / .74;
  }
  let fv = S.f[0] > 0 ? clamp(1 - Math.hypot(me.x, me.y) / 520, 0, 1) : 0;
  for (const c of S.cf || []) if (c[3] > 0) fv = Math.max(fv, clamp(1 - Math.hypot(me.x - c[1], me.y - c[2]) / 520, 0, 1));
  fireVol(fv * .48);   // (was .8: too loud next to the fire)
}
function v2Snap(m) {
  const mp = m.p.find(p => p[0] === myId); if (!mp) return;
  const hb = $('hit'), lab = mp[33] > 0 ? 'AIM' : 'ATTACK'; if (hb.textContent !== lab) { hb.textContent = lab; hb.style.fontSize = lab === 'AIM' ? '13px' : ''; }
  if ((guideTick = (guideTick + 1) % 8) === 0) guideCheck(m, mp);
}
function v2Msg(m) {
  const me = ents2['p' + myId];
  if (m.t === 'qp') { QDAY = m.day || QDAY; PF.q = m.q; questLobby(); return; }   // how far today's quests have come
  if (m.t === 'quest') { setDia(m.d); SFX.coin(); popup('✅ Quest done: ' + m.text + '   +' + m.gems + ' 💎'); if (me) floatText(me.x, me.y - 30, '+' + m.gems + ' 💎 quest', 0x7fe9ff); }
  else if (m.t === 'dish') { notice('📡 The satellite dish is up: the map now shows everything around it.'); SFX.levelup(); }
  else if (m.t === 'gasUsed') { SFX.feed && SFX.feed(0, 0); if (me) burst(me.x, me.y - 10, 10, 0x7fd0ff, 120, true, .12); }
  else if (m.t === 'revived') { if (me) floatText(me.x, me.y - 26, 'Back on your feet!', 0xb9f6ca); }
}
(function () {   // ACT can be dragged toward the tree or rock you want to work on (touch)
  const b = $('act'); if (!b) return;
  b.addEventListener('pointerdown', e => { if (e.pointerType === 'mouse') return; const r = b.getBoundingClientRect(); actStick = { id: e.pointerId, ox: r.left + r.width / 2, oy: r.top + r.height / 2, x: e.clientX, y: e.clientY }; });
  b.addEventListener('pointermove', e => { if (!actStick || actStick.id !== e.pointerId) return; actStick.x = e.clientX; actStick.y = e.clientY; let dx = actStick.x - actStick.ox, dy = actStick.y - actStick.oy; const d = Math.hypot(dx, dy); if (d > 40) { dx *= 40 / d; dy *= 40 / d; } b.style.transform = 'translate(' + dx + 'px,' + dy + 'px) scale(.92)'; });
  const end = e => { if (actStick && actStick.id === e.pointerId) actStick = null; }; b.addEventListener('pointerup', end); b.addEventListener('pointercancel', end);
})();

// ---- the guide for new players: each page comes up once, when it first matters, and the game waits while it is read
const GUIDE = {
  welcome: ['🏝️', 'Welcome to Island Night', [['🎯', 'Survive as many nights as you can. Aliens come when it gets dark.'], TOUCH ? ['👆', 'Drag anywhere on the left side to walk. Push past the ring to run.'] : ['⌨️', 'Walk with W A S D or the arrow keys. Hold Shift to run.'], ['🔥', 'The campfire is your home. Its light heals you, and aliens do not like it.'], ['⏳', 'You start in the morning. Gather wood and stone while it is light.']]],
  gather: ['🪓', 'Gathering', [['🌲', 'Stand next to a tree, rock or berry bush and hold ACT' + (TOUCH ? '.' : ' (Space or E).')], ['🪵', 'Walk over what falls on the ground to pick it up. The top of the screen shows what you carry.']].concat(TOUCH ? [['↗️', 'Drag ACT to choose which tree or rock to hit.']] : [])],
  fire: ['🔥', 'Feed the fire', [['🪵', 'Stand at the campfire and press ACT to burn your wood. The bar at the top shows how much is left.'], ['⚠️', 'If it goes out at night, nothing keeps the aliens away.'], ['🪨', 'When it is full, ACT uses rocks to level it up (gold from level 10): a wider circle that holds more wood.']]],
  bench: ['🛠️', 'Build a Crafting Bench', [['✅', 'You have enough for one: 10 wood and 5 rocks.'], ['🛠️', 'Inside the circle of the fire, press ACT (it says BUILD) and choose Crafting Bench.'], ['📍', 'Turn to a free spot and press PLACE.']]],
  craft: ['⚒️', 'Now you can craft', [['🪓', 'A Stone Axe and a Stone Pickaxe make gathering faster. A Wooden Spear hits harder.'], ['🍲', 'A Cooking Pot turns berries and meat into food that heals you.'], ['🚧', 'Walls and gates keep aliens out while you build up your camp.']]],
  tired: ['💨', 'Stamina', [['🟡', 'The bar next to you is stamina. Running, chopping and swinging use it up.'], ['😮‍💨', 'Stop for a moment to get it back. It comes back much faster by the fire.']]],
  hurt: ['❤️', 'You are hurt', [['🔥', 'Stand by a burning campfire to heal slowly.'], ['🧃', 'Cook food in a Cooking Pot, then tap it in your item slots to heal right away.'], ['🏃', 'Run away if you have to. If you go down, a friend can help you up. If everyone is down, the game is over.']]],
  dusk: ['🌇', 'It is getting dark', [['🏃', 'Go back to the campfire now.'], ['🪵', 'Fill the fire with wood. It burns faster at night.'], ['👾', 'Aliens come from the sea in 30 seconds.']]],
  fight: ['⚔️', 'Fight', [['⚔️', (TOUCH ? 'Hold ATTACK' : 'Hold the mouse button (or Q)') + ' to keep hitting. It goes for the nearest enemy.'], TOUCH ? ['↗️', 'Drag ATTACK to choose the direction yourself.'] : ['🖱️', 'You hit toward the crosshair.'], ['🌅', 'Aliens burn when the sun comes up. Hold out until then.']]],
  day2: ['🌅', 'You survived the night', [['💎', 'Each day you survive earns diamonds. Use them for new characters.'], ['👾', 'Every night is harder. On every fifth night villagers raid the camp.'], ['🧭', 'Explore: cabins and chests hold metal scrap, and other islands have traders. Craft a Boat to get there.'], ['🗺️', 'Tap 🗺️ for the map. It fills in as you explore.']]],
  cabin: ['🏚️', 'A cabin', [['🚪', 'Press ACT at the door to open or close it.'], ['📦', 'Press ACT at chests and furniture inside to search them.'], ['👾', 'Aliens can smash the door, so it is not safe for long.']]],
  trader: ['🧳', 'A trader', [['🤝', 'Press ACT next to a trader to see what they sell.'], ['🎒', 'You pay with what you carry: scrap, gold ore, pelts and so on.']]],
  boat: ['⛵', 'Your boat', [['🌊', 'Walk to the shore, face the sea, tap the boat in your item slots and press PLACE.'], ['🧭', 'Press ACT to get in and steer the way you walk. ACT near land gets you out.'], ['🦈', 'Watch for shark fins, and do not be at sea at night: storms wear the boat out.']]],
  gun: ['🔫', 'Your first gun', [['🎯', 'Press AIM and the gun fires after 2 seconds.' + (TOUCH ? ' Drag it to aim.' : ' It shoots toward the crosshair.')], ['🔁', TOUCH ? 'Tap the weapon button to change weapon.' : 'X changes weapon, V reloads.']]],
};
function guideCheck(m, mp) {
  if (!PF.h || guideOpen) return;
  const me = ents2['p' + myId]; if (!me || mp[10] || m.o) return;
  if (craftOpen || chestId !== null || potOpen || smeltId !== null || trOpen || fishOpen || placingId || mapOpen || $('pauseMenu').style.display !== 'none' || $('questPop')) return;
  const now = performance.now(), near = (x, y, d) => Math.hypot(me.x - x, me.y - y) < d, day = m.ph === 0, built = (m.st || []).some(t => t[1] === 'bench');
  const due = {
    welcome: () => now - gameAt > 800, gather: () => day && resNodes.some(r => r.hp > 0 && near(r.x, r.y, 85)), fire: () => mp[7] >= 5,
    bench: () => !built && mp[7] >= 10 && mp[8] >= 5, craft: () => built, tired: () => mp[17] < (mp[32] || 100) * .4, hurt: () => mp[5] < mp[6] * .6, dusk: () => m.ph === 1,
    fight: () => (m.a || []).some(a => a[3] > 0 && near(a[1], a[2], 420)), day2: () => m.n > 1 && day,
    cabin: () => CABINS.some(c => near(c.x, c.y, c.w / 2 + c.h / 2 + 60)), trader: () => LOOT.some(l => l.trader > 0 && near(l.tx, l.ty, 260)),
    boat: () => (mp[19] || []).some(k => RC.BOATS[k]), gun: () => mp[33] > 0,
  };
  for (let i = 0; i < QC.HINTS.length; i++) {
    const h = QC.HINTS[i], urgent = h === 'dusk' || h === 'fight' || h === 'hurt';
    if (PF.h.includes(h) || hintShown.has(h) || (now < guideWait && !urgent) || !GUIDE[h] || !due[h] || !due[h]()) continue;
    hintShown.add(h); wsSend({ t: 'guide', i }); guideWait = now + 5000; showGuide(h); return;
  }
}
function showGuide(h) {
  const G = GUIDE[h]; guideOpen = true; clearInput();
  const ov = document.createElement('div'); ov.id = 'guidePage'; ov.style.cssText = 'position:fixed;inset:0;z-index:70;background:#000000b3;display:flex;align-items:center;justify-content:center;padding:16px;box-sizing:border-box';
  ov.innerHTML = '<div style="max-width:440px;width:100%;max-height:86vh;overflow:auto;background:#10243a;border:2px solid #ffd000;border-radius:18px;padding:18px;box-sizing:border-box">' +
    '<div style="text-align:center;font-size:46px;line-height:1.1">' + G[0] + '</div><div style="text-align:center;font-size:22px;font-weight:800;color:#ffd000;margin:4px 0 12px">' + G[1] + '</div>' +
    G[2].map(l => '<div style="display:flex;align-items:flex-start;margin-bottom:11px"><div style="width:38px;font-size:21px;flex:none">' + l[0] + '</div><div style="font-size:15px;line-height:1.35;font-weight:600">' + l[1] + '</div></div>').join('') +
    '<button class="mini" id="gdOk" style="display:block;width:100%;padding:13px;font-size:18px;margin-top:4px">Got it</button><div id="gdOff" class="link" style="text-align:center;padding:14px 8px 2px;font-size:13px;text-decoration:none;cursor:pointer">Turn the guide off</div></div>';
  document.body.appendChild(ov);
  const key = e => { e.stopPropagation(); if (e.key === 'Enter' || e.key === 'Escape') { e.preventDefault(); close(); } };   // (no key reaches the game while a page is open)
  const close = () => { ov.remove(); guideOpen = false; removeEventListener('keydown', key, true); clearInput(); };
  addEventListener('keydown', key, true);
  ov.querySelector('#gdOk').onclick = close; ov.querySelector('#gdOff').onclick = () => { wsSend({ t: 'guide', on: 0 }); PF.h = null; close(); };
}

// ---- daily quests: three a day, the same for everyone; the room counts them and pays the diamonds
function questState() { const list = QC.questsOf(QDAY), q = PF.q, n = q && q.day === QDAY && Array.isArray(q.n) ? q.n : [0, 0, 0]; return { list, n }; }
function questRows(big) {
  const { list, n } = questState();
  return list.map((d, i) => {
    const have = Math.min(d.n, n[i] || 0), done = have >= d.n;
    return '<div style="display:flex;align-items:center;gap:8px;margin-top:' + (big ? 12 : 9) + 'px;text-align:left"><div style="width:' + (big ? 34 : 22) + 'px;font-size:' + (big ? 24 : 16) + 'px;flex:none">' + (done ? '✅' : d.e) + '</div>' +
      '<div style="flex:1;min-width:0"><div style="font-weight:700;font-size:' + (big ? 15 : 12) + 'px;line-height:1.2' + (done ? ';color:#9fe8b0' : '') + '">' + d.text + '</div>' +
      '<div style="display:flex;align-items:center;gap:5px;margin-top:3px"><div style="flex:1;height:7px;background:#0006;border-radius:4px;overflow:hidden"><div style="height:100%;width:' + Math.round(have / d.n * 100) + '%;background:' + (done ? '#5fd07f' : '#ffd000') + '"></div></div><span style="font-size:11px;font-weight:700">' + have + '/' + d.n + '</span></div></div>' +
      '<div style="font-weight:800;color:#7fe9ff;font-size:' + (big ? 17 : 12) + 'px;flex:none">💎 ' + d.gems + '</div></div>';
  }).join('');
}
function showQuests(first) {
  if ($('questPop') || !QC.questsOf(QDAY).length) return;
  const ov = document.createElement('div'); ov.id = 'questPop'; ov.style.cssText = 'position:fixed;inset:0;z-index:65;background:#06101ccc;display:flex;align-items:center;justify-content:center;padding:16px;box-sizing:border-box';
  ov.innerHTML = '<div style="max-width:400px;width:100%;background:#10243a;border:2px solid #ffd000;border-radius:18px;padding:18px;box-sizing:border-box;text-align:center"><div style="font-size:22px;font-weight:800;color:#ffd000">📜 Daily quests</div><div style="font-size:13px;opacity:.8;margin-top:4px">Three new quests every day. They count in every game you play today.</div>' + questRows(true) + '<button class="mini" id="qpOk" style="display:block;width:100%;padding:12px;font-size:17px;margin-top:16px">OK</button></div>';
  document.body.appendChild(ov);
  const close = () => { if (!ov.parentNode) return; ov.remove(); };
  ov.querySelector('#qpOk').onclick = close; ov.addEventListener('pointerdown', e => { if (e.target === ov) close(); });
}
function questLobby() {   // the title screen: today's quests, in a box on the left (wide screens) or behind a button
  const box = $('questBox'), btn = $('questBtn'); if (!QDAY || !box || !btn) return;
  const { list, n } = questState(); if (!list.length) return;
  const sig = QDAY + '|' + n.join(','); if (box._sig === sig) return;
  box._sig = sig; box.innerHTML = '<div style="font-weight:800;font-size:14px;color:#ffd000;text-align:center">📜 Daily quests</div>' + questRows(false); box.classList.add('on'); box.onclick = () => showQuests();
  btn.textContent = '📜 Daily quests ' + list.filter((d, i) => (n[i] || 0) >= d.n).length + '/' + list.length; btn.classList.add('on'); btn.onclick = () => showQuests();
}
questLobby();

// ---- boats as in the phone app: riders sit inside (the near side of the hull is drawn over them), the rowing boat's oars move on both
// sides, and the boat you are in shows its wear as a bar beside you
// the rowing boat's oars, back and front, in the side picture's own pixels (288 wide): where the oar picture goes and the point it turns around
const OARS = [[102, 79, 115, 100], [195, 89, 209, 111]], FAR_OARS = [[112, 12], [194, 30]], FAR_K = .8, OAR_K = 106 / 288, BOAT_LEN = { boat: 106, sloop: 132, galleon: 166 };
function boatOars(e) {   // the oar sprites for the picture now showing (rowing boat only)
  for (const c of [e.bo, e.oc]) for (const ch of c.removeChildren()) ch.destroy({ children: true });
  e.oars = []; if (e.bk !== 'boat') return;
  const mk = (i, far, sg, x, y, sx, sy, ax, ay) => { const A = new PIXI.Container(), B = new PIXI.Container(), s = new PIXI.Sprite(PIXI.Texture.EMPTY); s.anchor.set(ax, ay); s.scale.set(OAR_K); s.position.set(sx, sy); B.addChild(s); A.addChild(B); A.position.set(x, y); (far ? e.bo : e.oc).addChild(A); e.oars.push({ A, B, s, i, far, sg, pic: sg ? 'oar1' : 'oar' + i }); };
  if (e.view === 0) for (const far of [true, false]) OARS.forEach((o, i) => mk(i, far, 0, ((far ? FAR_OARS[i][0] : o[2]) - 144) * OAR_K, ((far ? FAR_OARS[i][1] : o[3]) - 96.5) * OAR_K, (o[0] - o[2]) * OAR_K, (o[1] - o[3]) * OAR_K, 0, 0));
  else (e.view === 1 ? [[.13, .36], [.05, .56]] : [[.13, .28], [.05, .47]]).forEach((q, i) => { for (const sg of [-1, 1]) mk(i, false, sg, -(q[0] - .5) * e.bw * sg, (q[1] - e.bay) * e.bh, 0, 0, .5, .2); });
}
function boatExtras(id, e, bl, dt) {
  const v0 = dt > 0 && e.lx !== undefined ? Math.hypot(e.x - e.lx, e.y - e.ly) / dt : 0; e.lx = e.x; e.ly = e.y; e.spd = (e.spd || 0) + (v0 - (e.spd || 0)) * Math.min(1, dt * 6);
  const rid = S.p.filter(p => p[20] == id).sort((a, b) => (b[0] === e.drv ? 1 : 0) - (a[0] === e.drv ? 1 : 0)), both = rid.length > 1, on = e.bk === 'boat' && rid.length > 0 && e.spd > 20;
  e.rowing = (e.rowing || 0) + ((on ? 1 : 0) - (e.rowing || 0)) * Math.min(1, dt * 6); if (on) e.row = ((e.row || 0) + dt * 5.2 * clamp(e.spd / 190, .6, 1.2)) % TAU;
  const mine = rid.some(p => p[0] === myId), len = BOAT_LEN[e.bk] || 106;
  if (e.bar) { e.bar.visible = !mine; if (e.view) e.bar.position.set(0, len * .35); else e.bar.position.set(-Math.cos(e.ang) * len * .55, -Math.sin(e.ang) * len * .55 + 4); }   // (the boat you are in shows its bar beside you instead)
  if (mine && e.bb) {
    const m = e, g = clamp((e.lf == null ? 100 : e.lf) / 100, 0, 1);
    if (m.bbv !== Math.round(g * 100)) { m.bbv = Math.round(g * 100); m.bb.clear(); m.bb.beginFill(0x000000, .55); m.bb.drawRoundedRect(40, -36, 7, 44, 3.5); m.bb.endFill(); m.bb.beginFill(g > .6 ? 0x66bb6a : g > .3 ? 0xffee58 : 0xff5252); m.bb.drawRoundedRect(41.5, 6.5 - 41 * g, 4, Math.max(1, 41 * g), 2); m.bb.endFill(); }
  }
  if (!bl) return;
  const { L, t, k, fx, w, h } = bl, at = o => [(o[0] - .5) * w, (o[1] - L[2]) * h];
  if (!e.fc) {   // what is drawn over the riders: the near side of the hull and the near oars
    e.fc = new PIXI.Container(); e.fl = new PIXI.Container(); e.fs = new PIXI.Sprite(t); e.fm = new PIXI.Graphics(); e.fs.mask = e.fm; e.fl.addChild(e.fs, e.fm); e.oc = new PIXI.Container(); e.fc.addChild(e.fl, e.oc); ents.addChild(e.fc);
    e.bo = new PIXI.Container(); e.c.addChildAt(e.bo, 1);   // the far oars, behind the hull
    e.bb = new PIXI.Graphics(); const bt = new PIXI.Text('⛵', { fontSize: 12 }); bt.anchor.set(.5, 1); bt.position.set(43.5, -37); bt.resolution = 2; e.bb.addChild(bt); e.fc.addChild(e.bb);   // the boat's wear, beside you while you are in it (drawn over the hull)
  }
  e.fc.position.copyFrom(e.c.position); e.fc.zIndex = e.c.zIndex + 2; e.fc.rotation = e.sp.rotation;
  if (e.fk !== L[0]) {
    e.fk = L[0]; e.bw = w; e.bh = h; e.bay = L[2]; e.fs.texture = t; e.fs.anchor.set(.5, L[2]);
    e.fm.clear(); e.fm.beginFill(0xffffff); e.fm.drawPolygon(L[3].concat([[1, 1.02], [0, 1.02]]).flatMap(at)); e.fm.endFill(); boatOars(e);
  }
  e.fs.scale.set(k); e.fl.scale.x = fx; e.fs.tint = e.sp.tint; e.fl.visible = rid.length > 0; e.bb.visible = mine; e.bo.scale.x = fx; e.oc.scale.x = e.view ? 1 : fx;
  rid.slice(0, L[4].length).forEach((p, i) => {   // each rider sits at a seat
    const r = ents2['p' + p[0]]; if (!r) return; const o = at(L[4][i]);
    if (p[0] === myId) e.bb.position.set(o[0] * fx, o[1] - 10);
    r.c.position.set(e.c.x + o[0] * fx, e.c.y + o[1] - 10); r.c.zIndex = e.c.zIndex + 1 + (o[1] + h) / (4 * h);
  });
  const ph = e.row || 0;
  for (const q of e.oars || []) {
    const tx = SPR.get(q.pic); if (tx && q.s.texture !== tx) q.s.texture = tx;
    const k2 = q.i === 0 && !both ? 0 : e.rowing;   // one person moves the front oars, two move both
    if (q.sg) { q.A.scale.set(q.sg, 1); q.A.rotation = (-1.15 - Math.sin(ph) * .5 * k2 * (e.view === 1 ? -1 : 1)) * q.sg; }   // out to the side, forward and back through the water
    else { q.A.scale.set(1, q.far ? -FAR_K : 1); q.A.rotation = Math.sin(ph) * .5 * k2 * (q.far ? -1 : 1); }
    q.B.scale.set(1, 1 - Math.max(0, -Math.cos(ph)) * .26 * k2);   // out of the water on the way forward
  }
}
