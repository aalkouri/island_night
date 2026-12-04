'use strict';
// Daily quests and the guide's page names, shared by the server (which counts and pays) and the page (which shows them).
// Three quests a day, the same for everyone: an easy one, a harder one and a hard one, for up to 5 diamonds each.
// The tables and the way a day picks its three are the phone app's (app/lib/quests.dart), so a date gives the same quests there.
(function (root, make) {
  const x = make();
  if (typeof module === 'object' && module.exports) module.exports = x; else root.QC = x;
})(typeof window !== 'undefined' ? window : globalThis, function () {
  function seeded(code) { let h = 2166136261; for (const ch of String(code)) h = Math.imul(h ^ ch.charCodeAt(0), 16777619); let a = h >>> 0; return () => { a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }   // (the same generator as server.js)
  const q = (id, e, text, count, n, gems) => ({ id, e, text, count, n, gems });   // count: what is counted
  const EASY = [
    q('wood', '🪵', 'Pick up 40 wood', 'wood', 40, 1),
    q('stone', '🪨', 'Pick up 30 rocks', 'stone', 30, 1),
    q('food', '🍓', 'Pick up 20 berries', 'food', 20, 1),
    q('feed', '🔥', 'Feed a campfire 10 times', 'feed', 10, 1),
    q('hunt', '🐇', 'Hunt 4 animals', 'prey', 4, 1),
    q('cook', '🍲', 'Cook 3 dishes', 'cook', 3, 1),
  ];
  const MEDIUM = [
    q('aliens', '👾', 'Defeat 15 aliens', 'alien', 15, 3),
    q('chests', '📦', 'Search 5 chests or cabinets', 'loot', 5, 2),
    q('nights2', '🌅', 'Survive 2 nights', 'night', 2, 3),
    q('scrap', '🔩', 'Pick up or find 25 scrap', 'scrap', 25, 2),
    q('fish', '🐟', 'Catch 3 fish from pools', 'fish', 3, 3),
    q('level', '🔥', 'Level up a campfire 3 times', 'level', 3, 2),
    q('build', '🚧', 'Build 10 walls or gates', 'wall', 10, 2),
  ];
  const HARD = [
    q('nights5', '🌅', 'Survive 5 nights', 'night', 5, 5),
    q('aliens50', '👾', 'Defeat 50 aliens', 'alien', 50, 5),
    q('beasts', '🐺', 'Defeat 8 wolves or bears', 'beast', 8, 4),
    q('island', '🏝️', 'Light a campfire on another island', 'camp', 1, 5),
    q('trade', '🤝', 'Make 3 trades', 'trade', 3, 4),
    q('raiders', '🏹', 'Defeat 6 villagers', 'raider', 6, 4),
  ];
  // the three quests of a day ('YYYY-MM-DD'); none while the day is not known
  function questsOf(day) {
    if (!day) return [];
    const r = seeded(day + '#quests');
    return [EASY, MEDIUM, HARD].map(l => l[Math.min(l.length - 1, Math.floor(r() * l.length))]);
  }
  // the pages of the guide for new players, in the order they are looked at (a profile stores the names of the ones it has seen)
  const HINTS = ['welcome', 'gather', 'fire', 'bench', 'craft', 'tired', 'hurt', 'dusk', 'fight', 'day2', 'cabin', 'trader', 'boat', 'gun'];
  return { questsOf, HINTS };
});
