// The 20 classes (public/classes.js), and levels.
part of 'world.dart';

class ClassDef {
  const ClassDef({required this.id, required this.name, required this.emoji, required this.price, required this.about, this.hp = 100, this.spd = 150, this.dmg = 10, this.cd = .45, this.range = 65, this.knock = 22, this.wood = 1, this.stone = 1, this.food = 1, this.burn = 1, this.heal = 0, this.rev = 1, this.regen = 0, this.light = 125, this.feed = 1, this.crit = 0, this.dia = 1, this.slow = 0});
  final String id, name, emoji, about;
  final int price; // in diamonds
  final double hp, spd, dmg, cd, range, knock, wood, stone, food, burn, heal, rev, regen, light, feed, crit, dia, slow;
}

const List<ClassDef> classes = [
  ClassDef(id: 'forester', name: 'Forester', emoji: '🪓', price: 0, about: '+25% wood from trees', wood: 1.25),
  ClassDef(id: 'marine', name: 'Marine', emoji: '🔫', price: 0, about: 'Tough, hits hard', hp: 130, dmg: 20),
  ClassDef(id: 'tech', name: 'Radio Tech', emoji: '📻', price: 0, about: 'Fire burns 25% slower', spd: 165, burn: 0.75),
  ClassDef(id: 'medic', name: 'Medic', emoji: '🩹', price: 0, about: 'Heals allies, fast revive', heal: 3, rev: 2),
  ClassDef(id: 'scout', name: 'Scout', emoji: '🧭', price: 50, about: 'Very fast, sees far at night', hp: 85, spd: 190, dmg: 9, light: 175),
  ClassDef(id: 'miner', name: 'Miner', emoji: '⛏️', price: 50, about: 'Double stone, sturdy', hp: 115, stone: 2),
  ClassDef(id: 'forager', name: 'Forager', emoji: '🍓', price: 50, about: 'Double berries, slowly self-heals', food: 2, regen: 0.6),
  ClassDef(id: 'pyro', name: 'Stoker', emoji: '🔥', price: 50, about: 'Wood burns 50% longer', feed: 1.5),
  ClassDef(id: 'guard', name: 'Guard', emoji: '🛡️', price: 120, about: 'Huge HP, shoves aliens back', hp: 190, spd: 125, dmg: 9, knock: 45),
  ClassDef(id: 'hunter', name: 'Hunter', emoji: '🏹', price: 120, about: 'Attacks from far away', hp: 90, dmg: 12, range: 140),
  ClassDef(id: 'duelist', name: 'Duelist', emoji: '🤺', price: 120, about: 'Lightning-fast attacks', hp: 90, dmg: 11, cd: 0.25),
  ClassDef(id: 'engineer', name: 'Engineer', emoji: '🔧', price: 120, about: '+20% all gathering, efficient fire', wood: 1.2, stone: 1.2, food: 1.2, burn: 0.9),
  ClassDef(id: 'shaman', name: 'Shaman', emoji: '🪘', price: 250, about: 'Heals team, slows nearby aliens', hp: 105, heal: 4, rev: 1.5, slow: 0.2),
  ClassDef(id: 'berserker', name: 'Berserker', emoji: '🪓', price: 250, about: 'Glass cannon: huge damage', hp: 80, spd: 165, dmg: 32, cd: 0.4),
  ClassDef(id: 'sentinel', name: 'Sentinel', emoji: '🏮', price: 250, about: 'Huge light, slows aliens near you', hp: 140, spd: 135, light: 235, slow: 0.3),
  ClassDef(id: 'lucky', name: 'Lucky', emoji: '🍀', price: 250, about: '+50% diamonds, lucky critical hits', dmg: 12, crit: 0.2, dia: 1.5),
  ClassDef(id: 'pyromancer', name: 'Pyromancer', emoji: '☄️', price: 400, about: 'Master of fire: fuel lasts much longer', dmg: 15, burn: 0.6, feed: 1.4),
  ClassDef(id: 'warden', name: 'Warden', emoji: '⚜️', price: 400, about: 'Frontline leader: tank, heal, slow', hp: 165, dmg: 18, heal: 2, rev: 1.5, slow: 0.15),
  ClassDef(id: 'phantom', name: 'Phantom', emoji: '🥷', price: 400, about: 'Blazing fast, deadly crits', hp: 80, spd: 205, dmg: 24, cd: 0.35, crit: 0.3),
  ClassDef(id: 'legend', name: 'Legend', emoji: '👑', price: 400, about: 'The best at almost everything', hp: 150, spd: 165, dmg: 26, cd: 0.35, wood: 1.2, regen: 0.8, light: 150),
];

ClassDef classById(String id) => classes.firstWhere((c) => c.id == id, orElse: () => classes.first);

int levelOf(int xp) => (1 + math.sqrt(math.max(0, xp) / 16).floor()).clamp(1, 99);
int xpAt(int level) => 16 * (level - 1) * (level - 1);
double staMax(int level) => (200 * (1 + 4 * (level.clamp(1, 99) - 1) / 98)).roundToDouble();

/// Diamonds for how many days you lasted.
int runPayout(int days) {
  var t = 0;
  for (var d = 1; d <= days; d++) {
    t += d <= 20 ? 1 : d <= 60 ? 2 : 3;
  }
  return t;
}
