export const COLS = 7;
export const ROWS = 9;
export const MAX_ENERGY = 100;
export const DAY = 86_400_000;
export const GOAL = 10;
export const DAYS = 5;
export const CHAINS = [
  ['Flour', 'Dough', 'Bread roll', 'Croissant', 'Berry tart', 'Celebration cake'],
  ['Coffee beans', 'Ground coffee', 'Espresso', 'Latte', 'Iced mocha', 'Coffee service'],
  ['Seeds', 'Seedling', 'Houseplant', 'Tulip', 'Bouquet', 'Rose planter'],
  ['Thread', 'Fabric', 'Pincushion', 'Patchwork', 'Embroidered pouch', 'Quilt'],
  ['Yarn ball', 'Yarn skein', 'Felt mouse', 'Toy fish', 'Kitten bed', 'Cat tower'],
];
export const GENERATORS = ['Bakery oven', 'Espresso machine', 'Garden kit', 'Sewing machine', 'Mochi'];
export const REPAIRS = [['Front steps',10],['Pantry',25],['Kitchen',45],['Garden',75],['Craft room',110],['Guest room',150],['Veranda',210],['Lighthouse',275]];
export const FREE_PACKS = ['Advanced Puzzle', 'Premium Puzzle', 'Superb Puzzle', 'Premium', 'Diamond Puzzle'];
export const COST = { interval: 120_000, generator: 15, cooldown: 180_000 };
export const item = (chain, level = 0, lock = 0) => ({chain, level, lock, kind: 'item'});
const SAVE_KEY = 'nestoria-phaser-v1';

export function fresh(time = Date.now()) {
  const board = Array(COLS * ROWS).fill(null);
  GENERATORS.forEach((_, chain) => { board[chain + 1] = {chain, level:0, lock:0, kind:'generator', used:0, ready:0}; });
  for (let index = 0; index < board.length; index++) {
    const row = Math.floor(index / COLS), column = index % COLS;
    if (!board[index] && (row < 2 || row >= 7 || column === 0 || column === 6 || [19, 26, 37, 45].includes(index))) {
      board[index] = item((index + row) % CHAINS.length, 0, 1);
    }
  }
  board[22] = item(0);
  board[23] = item(0);
  board[24] = item(0, 1, 2);
  board[30] = item(1, 0, 1);
  board[35] = item(2, 0, 1);
  return {version:1, board, coins:25, stars:0, gems:10, energy:MAX_ENERGY, energyAt:time, delivered:0, merges:0,
    smileys:0, orders:[0,1,2], nextOrder:3, restored:0, storage:[], packs:{}, cards:[], pieces:[], energyBank:0, event:null,
    goalKeys:{}, goalCounts:{}, goalClaims:{}, dailyLogin:-1, streak:0, milestones:0, introSeen:false, sound:true};
}

export function load(storage, time = Date.now()) {
  try {
    const loaded = JSON.parse(storage.getItem(SAVE_KEY));
    if (loaded?.version === 1 && Array.isArray(loaded.board) && loaded.board.length === COLS * ROWS) return loaded;
  } catch {}
  return fresh(time);
}

export function persist(storage, estate) {
  storage.setItem(SAVE_KEY, JSON.stringify(estate));
}

function periods(time) {
  const day = Math.floor(time / DAY);
  const date = new Date(time);
  return {Daily:day, Weekly:Math.floor((day + 3)/7), Monthly:date.getUTCFullYear() * 12 + date.getUTCMonth()};
}

export function tick(estate, time) {
  let changed = false;
  for (const [period, key] of Object.entries(periods(time))) {
    if (estate.goalKeys[period] === undefined || estate.goalKeys[period] < key) {
      estate.goalKeys[period] = key;
      estate.goalCounts[period] = 0;
      estate.goalClaims[period] = false;
      changed = true;
    }
  }
  // Full energy must not accumulate a hidden regeneration balance.
  if (estate.energy >= MAX_ENERGY && time > estate.energyAt) {
    estate.energyAt = time;
    changed = true;
  }
  const units = Math.floor((time - estate.energyAt) / COST.interval);
  if (estate.energy < MAX_ENERGY && units > 0) {
    estate.energy = Math.min(MAX_ENERGY, estate.energy + units);
    estate.energyAt = estate.energy === MAX_ENERGY ? time : estate.energyAt + units * COST.interval;
    changed = true;
  }
  return changed;
}

function neighbors(index) {
  return [index - COLS, index + COLS, index % COLS ? index - 1 : -1, index % COLS < COLS - 1 ? index + 1 : -1]
    .filter(target => target >= 0 && target < COLS * ROWS);
}

export function move(estate, source, target, time = Date.now()) {
  if (!Number.isInteger(source) || !Number.isInteger(target) || source < 0 || source >= estate.board.length || source === target || target < 0 || target >= estate.board.length) return '';
  const from = estate.board[source], to = estate.board[target];
  if (!from || from.lock) return '';
  if (!to) {
    [estate.board[source], estate.board[target]] = [null, from];
    return 'move';
  }
  const matching = from.kind === 'item' && to.kind === 'item' && from.chain === to.chain && from.level === to.level;
  if (to.lock === 1) return ''; // intact crates cannot be merged directly
  if (!matching || from.level === CHAINS[from.chain].length - 1) {
    if (matching || to.lock || from.kind !== 'item' || to.kind !== 'item') return '';
    [estate.board[source], estate.board[target]] = [to, from];
    return 'swap';
  }
  tick(estate, time);
  estate.board[source] = null;
  estate.board[target] = item(from.chain, from.level + 1);
  // A neighboring merge breaks the crate but leaves the item webbed.
  // Only a matching merge onto that webbed item releases it.
  for (const neighbor of neighbors(target)) if (estate.board[neighbor]?.lock === 1) estate.board[neighbor].lock = 2;
  estate.merges++;
  estate.eventEnergyPending = (estate.eventEnergyPending ?? 0) + 1;
  if (estate.merges % 20 === 0) awardPack(estate, 'Common');
  for (const period of Object.keys(estate.goalCounts)) estate.goalCounts[period]++;
  const day = eventDay(estate, time);
  if (day >= 0 && day < DAYS) estate.event.counts[day] = Math.min(GOAL, estate.event.counts[day] + 1);
  if (day >= 0 && day < DAYS && estate.event.counts.every(count => count >= GOAL)) {
    estate.event.bank = (estate.event.bank ?? -1) + 1;
  }
  return 'merge';
}

export function spawn(estate, index, time = Date.now(), random = Math.random) {
  const source = estate.board[index];
  if (!Number.isInteger(index) || !source || source.lock || source.kind !== 'generator' || source.ready > time) return false;
  tick(estate, time);
  const free = neighbors(index).find(target => estate.board[target] === null) ?? estate.board.indexOf(null);
  if (free < 0 || estate.energy < 1) return false;
  if (estate.energy === MAX_ENERGY) estate.energyAt = time;
  estate.energy--;
  if (source.ready) source.used = 0;
  source.used++;
  source.ready = source.used >= COST.generator ? time + COST.cooldown : 0;
  estate.board[free] = item(source.chain, Math.floor(random() * (source.level + 1)));
  return true;
}

export function order(estate, slot) {
  const id = estate.orders[slot], chain = id % CHAINS.length;
  const level = id === 0 ? 2 : Math.min(5, 1 + Math.floor(id / 9));
  const quantity = id === 0 ? 1 : Math.min(3, 1 + Math.floor(id / 45));
  const items = [{chain, level, quantity}];
  if (id >= 12 && id % 3 === 0) items.push({chain:(chain + 1) % CHAINS.length, level:Math.max(0,level - 2), quantity:1});
  return {id, items, coins:(18 + 12 * (2 ** level)) * quantity + (items.length > 1 ? 15 : 0),
    stars:id === 0 ? 10 : 10 + (level - 1) * 5 + (quantity - 1) * 7 + (items.length > 1 ? 5 : 0), eventEnergy:quantity * level, smileys:quantity};
}

export function matches(estate, requirement) {
  return estate.board.flatMap((piece, index) => piece?.kind === 'item' && !piece.lock &&
    piece.chain === requirement.chain && piece.level === requirement.level ? [index] : []);
}

export function serve(estate, slot) {
  if (!Number.isInteger(slot) || slot < 0 || slot >= estate.orders.length) return null;
  const request = order(estate, slot);
  const removal = request.items.map(need => matches(estate, need).slice(0, need.quantity));
  if (removal.some((indices,index) => indices.length < request.items[index].quantity)) return null;
  removal.flat().forEach(index => { estate.board[index] = null; });
  estate.coins += request.coins;
  estate.stars += request.stars;
  estate.eventEnergy = (estate.eventEnergy ?? 0) + request.eventEnergy;
  estate.smileys = (estate.smileys ?? 0) + request.smileys;
  estate.orders[slot] = estate.nextOrder++;
  estate.delivered++;
  if (estate.delivered % 3 === 0) awardPack(estate, ['Common','Great','Rare','XL Great','XL Rare','Advanced'][(estate.delivered / 3 - 1) % 6]);
  return request;
}

export function eventDay(estate, at = Date.now()) {
  return estate.event ? Math.floor(at / DAY) - estate.event.startDay : -1;
}

export function startEvent(estate, at = Date.now()) {
  if (estate.event && eventDay(estate, at) < DAYS) return false;
  estate.event = {startDay:Math.floor(at / DAY), counts:Array(DAYS).fill(0), free:Array(DAYS).fill(false), deluxe:Array(DAYS).fill(false)};
  return true;
}

export function reward(day, premium) {
  return {gems:premium ? 5 : 3, pack:premium ? (day === DAYS - 1 ? 'Diamond' : '') : FREE_PACKS[day]};
}

export function claim(estate, day, premium, entitled = false) {
  const event = estate.event;
  const track = premium ? 'deluxe' : 'free';
  if (!Number.isInteger(day) || day < 0 || day >= DAYS || !event || (premium && !entitled) || event.counts[day] < GOAL || event[track][day]) return false;
  event[track][day] = true;
  const prize = reward(day, premium);
  estate.gems += prize.gems;
  if (prize.pack) awardPack(estate, prize.pack);
  return true;
}

export function claimTrailBank(estate) {
  const event = estate.event;
  if ((event?.bank ?? 0) < 15 || event.bankClaimed) return false;
  event.bankClaimed = true;
  estate.gems += 10;
  awardPack(estate,'Diamond');
  return true;
}

export function awardPack(estate, name) {
  estate.packs[name] = (estate.packs[name] ?? 0) + 1;
}

export function restore(estate) {
  const repair = REPAIRS[estate.restored];
  if (!repair || estate.stars < repair[1]) return false;
  estate.stars -= repair[1];
  estate.restored++;
  return true;
}

export const TARGETS = {Daily:[10,3,'Great'], Weekly:[75,12,'XL Epic'], Monthly:[300,35,'XL Legendary']};
export const MILESTONES = [10,50,150,500,1500,5000];

export function claimGoal(estate, name, at = Date.now()) {
  if (!Object.hasOwn(TARGETS, name)) return false;
  tick(estate, at);
  const [target, gems, pack] = TARGETS[name];
  if ((estate.goalCounts[name] ?? 0) < target || estate.goalClaims[name]) return false;
  estate.goalClaims[name] = true;
  estate.gems += gems;
  awardPack(estate, pack);
  return true;
}

export function claimLogin(estate, at = Date.now()) {
  const date = Math.floor(at / DAY);
  if (estate.dailyLogin >= date) return false;
  estate.streak = estate.dailyLogin === date - 1 ? Math.min(7, estate.streak + 1) : 1;
  estate.dailyLogin = date;
  estate.coins += 20 + estate.streak * 10;
  estate.gems += estate.streak;
  return true;
}

export function itemAction(estate, index, action) {
  const piece = estate.board[index];
  if (!piece || piece.lock) return false;
  if (action === 'upgrade') {
    const price = 160 * (piece.level + 1);
    if (piece.kind !== 'generator' || piece.level >= 2 || estate.coins < price) return false;
    estate.coins -= price;
    piece.level++;
    return true;
  }
  if (piece.kind !== 'item') return false;
  if (action === 'store') {
    if (estate.storage.length >= 16) return false;
    estate.storage.push(piece);
  } else if (action === 'sell') {
    estate.coins += 2 * (2 ** piece.level);
  } else if (action !== 'discard') return false;
  estate.board[index] = null;
  return true;
}

export function withdraw(estate, index) {
  const free = estate.board.indexOf(null);
  if (!Number.isInteger(index) || index < 0 || index >= estate.storage.length || free < 0 || !estate.storage[index]) return false;
  estate.board[free] = estate.storage.splice(index, 1)[0];
  return true;
}

// This catalog is shared by the drop calculation and the odds panel.
const basic = [100], two = [0,100], three = [0,0,100], four = [0,0,0,100], five = [0,0,0,0,100];
const great = [75,25], rare = [68,23,9], bloom = [0,71,29], xl = [0,66,27,7], pearl = [0,0,80,20];
const epic = [great,rare,bloom,four], legendary = [rare,bloom,four,five];
export const PACK_ODDS = {
  'Common':{cards:[basic,basic],puzzles:[basic]},
  'Great':{cards:[basic,great,two],puzzles:[two]},
  'Rare':{cards:[basic,great,three],puzzles:[great,three]},
  'Epic':{cards:epic,puzzles:[great,bloom,four]},
  'Legendary':{cards:legendary,puzzles:[great,xl,pearl,five]},
  'XL Great':{cards:[basic,great,two,great,great],puzzles:[two]},
  'XL Rare':{cards:[basic,rare,three,basic,bloom],puzzles:[great,three]},
  'XL Epic':{cards:[...epic,two,xl],puzzles:[great,bloom,four]},
  'XL Legendary':{cards:[...legendary,two,pearl],puzzles:[great,xl,pearl,five]},
  'Advanced':{cards:[basic,great,three],energy:[25,30]},
  'Premium':{cards:epic,energy:[50,60]},
  'Diamond':{cards:legendary,energy:[100,120]},
  'Advanced Puzzle':{puzzles:[basic,great,three],energy:[10,20]},
  'Premium Puzzle':{puzzles:[great,[0,68,32],four],energy:[30,40]},
  'Superb Puzzle':{puzzles:[great,xl,four,five],energy:[50,75]},
  'Diamond Puzzle':{puzzles:[bloom,[0,0,68,32],five],diamond:true},
};

export function openPack(estate, pack, at = Date.now(), random = Math.random) {
  const rule = PACK_ODDS[pack];
  const day = eventDay(estate, at);
  const active = day >= 0 && day < DAYS;
  if (!rule || !estate.packs[pack] || (!active && !rule.cards)) return null;
  function addDraws(weights, inventory) {
    return (weights ?? []).map(slots => {
      let roll = random() * 100;
      const rarity = slots.findIndex(weight => (roll -= weight) < 0);
      const id = Math.floor(random() * 3) * 5 + rarity;
      if (!inventory.includes(id)) inventory.push(id);
      return rarity + 1;
    });
  }
  const cards = addDraws(rule.cards, estate.cards);
  const puzzle = active ? addDraws(rule.puzzles, estate.pieces) : [];
  if (active && rule.diamond && !estate.pieces.includes(15)) estate.pieces.push(15);
  const energy = rule.energy?.[random() < .7 ? 0 : 1] ?? 0;
  estate.energyBank += energy;
  estate.packs[pack]--;
  return {cards, puzzle, energy, diamond:active && rule.diamond};
}

// Free loyalty tokens earned only by serving customer orders.
export const SMILEY_REWARDS = Object.freeze([
  Object.freeze({chain:0,level:1,cost:3}),
  Object.freeze({chain:1,level:1,cost:3}),
  Object.freeze({chain:2,level:2,cost:6}),
  Object.freeze({chain:4,level:2,cost:6}),
]);
export function exchangeSmiley(estate, choice) {
  if (!Number.isInteger(choice) || choice < 0 || choice >= SMILEY_REWARDS.length) return false;
  const reward = SMILEY_REWARDS[choice];
  const balance = estate.smileys ?? 0;
  const free = estate.board.indexOf(null);
  if (!Number.isSafeInteger(balance) || balance < reward.cost || free < 0) return false;
  estate.board[free] = item(reward.chain,reward.level);
  estate.smileys = balance - reward.cost;
  return true;
}

