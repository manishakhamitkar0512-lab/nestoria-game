import { awardPack, CHAINS, DAY, GENERATORS, item, matches, order } from './estate.mjs';

export const CHESTS = {
  'Daily cache': {drops:[['Energy',40,50],['Coins',60,35],['Gems',3,15]]},
  'Energy chest': {drops:[['Energy',25,40],['Energy',50,30],['Energy',75,20],['Energy',100,10]]},
  'Coin chest': {drops:[['Coins',30,40],['Coins',60,30],['Coins',120,20],['Coins',240,10]]},
  'Ember chest': {drops:[['Energy',40,40],['Coins',120,35],['Gems',6,25]]},
  'Garden chest': {drops:[['Energy',30,45],['Coins',90,40],['Gems',4,15]]},
  'Workshop chest': {choice:true},
  'Order chest': {choice:true},
};

export const OFFER = ['Energy chest','Coin chest','Workshop chest','Order chest'];
export const ALBUMS = ['Harbour Mornings','The Lantern Parade','Winter at the Bakery'];
export const ALBUM_CARDS = ['First Light','Village Market','Lantern Keeper','Winter Festival','Hidden Treasure'];
export const BONUS_STAGES = [1,3,6,10];
export const RACE_GOAL = 8;
export const MARKET = [
  {gems:4,reward:'Ember chest'}, {gems:0,reward:'Daily cache'}, {gems:0,reward:'Energy chest'},
  {gems:7,reward:'Workshop chest'}, {gems:0,reward:'Coin chest'}, {gems:0,reward:'Order chest'},
];

export function village(estate) {
  return estate.village ??= {
    chests:{}, inbox:null, profile:{name:'Mira',avatar:0,frame:'Brass'}, day:-1, shopDay:-1, bought:{}, race:null,
    orders:0, bonus:0, tool:0, parts:GENERATORS.map(() => 0), albums:[],
  };
}

export function awardChest(estate, name) {
  const data = village(estate);
  data.chests[name] = (data.chests[name] ?? 0) + 1;
}

export function dailyChest(estate,time = Date.now()) {
  const data = village(estate), day = Math.floor(time / DAY);
  if (data.day >= day) return false;
  data.day = day;
  awardChest(estate,'Daily cache');
  return true;
}

export function buyChest(estate, name, time = Date.now()) {
  const data = village(estate), day = Math.floor(time / DAY);
  const price = [5,5,8,12][OFFER.indexOf(name)];
  if (data.shopDay > day || !price || estate.gems < price) return false;
  if (data.shopDay === day && data.bought[name]) return false;
  if (data.shopDay < day) { data.shopDay = day; data.bought = {}; }
  estate.gems -= price;
  data.bought[name] = true;
  awardChest(estate,name);
  return true;
}

export function marketStep(estate,time = Date.now()) {
  const data = village(estate), day = Math.floor(time / DAY);
  const week = Math.floor((day + 3) / 7);
  if (!data.market || data.market.week < week) data.market = {week,step:0};
  return data.market.step;
}

export function takeMarketOffer(estate,index,time = Date.now()) {
  const offer = MARKET[index];
  if (index !== marketStep(estate,time) || !offer || estate.gems < offer.gems) return false;
  estate.gems -= offer.gems;
  village(estate).market.step++;
  awardChest(estate,offer.reward);
  return true;
}

export function chestChoices(estate,name) {
  if (name !== 'Order chest') return [item(0,1),item(2,1),item(4,1)];
  const needs = estate.orders.flatMap((_,index) => {
    const request = order(estate,index);
    return request.items.filter(need => matches(estate,need).length < need.quantity);
  });
  const unique = new Map(needs.map(({chain,level}) => [chain + ':' + level,item(chain,level)]));
  return unique.size ? [...unique.values()].slice(0,3) : [item(0,1),item(2,1),item(4,1)];
}

export function openChest(estate,name,random = Math.random) {
  const data = village(estate), rules = CHESTS[name];
  if (!rules || !data.chests[name] || data.inbox) return null;
  if (rules.choice) {
    data.chests[name]--;
    data.inbox = {name,choices:chestChoices(estate,name)};
    return {choices:true};
  }
  let roll = random() * 100;
  const [resource,amount] = rules.drops.find(drop => (roll -= drop[2]) < 0) ?? rules.drops.at(-1);
  data.chests[name]--;
  if (resource === 'Energy') estate.energyBank += amount;
  else estate[resource.toLowerCase()] += amount;
  return {resource,amount};
}

export function takeChestItem(estate,index) {
  const data = village(estate), slot = estate.board.indexOf(null);
  if (slot < 0 || !data.inbox?.choices[index]) return false;
  estate.board[slot] = data.inbox.choices[index];
  data.inbox = null;
  return true;
}

export function recordOrder(estate,request,time = Date.now()) {
  const data = village(estate);
  data.orders++;
  for (const chain of new Set(request.items.map(need => need.chain))) data.parts[chain]++;
  const race = data.race;
  if (race && race.ends > time && race.score < RACE_GOAL) {
    race.score++;
    if (race.score === RACE_GOAL) race.finish = time;
  }
}

export function startRace(estate,time = Date.now()) {
  const data = village(estate);
  if (data.race && (data.race.ends > time || (data.race.finish && !data.race.claimed))) return false;
  data.race = {starts:time,ends:time + 3 * 60 * 60_000,score:0,finish:null,claimed:false};
  return true;
}

export function claimRace(estate) {
  const race = village(estate).race;
  if (!race?.finish || race.claimed) return null;
  const place = 1 + [75,120].filter(minutes => race.finish - race.starts >= minutes * 60_000).length;
  race.claimed = true;
  awardChest(estate,['Ember chest','Workshop chest','Daily cache'][place - 1]);
  return place;
}

export function claimBonus(estate) {
  const data = village(estate), target = BONUS_STAGES[data.bonus];
  if (!target || data.orders < target) return false;
  awardChest(estate,['Daily cache','Garden chest','Workshop chest','Order chest'][data.bonus]);
  if (data.bonus === 1) data.tool++;
  data.bonus++;
  return true;
}

export function collectParts(estate,chain) {
  const data = village(estate);
  const slot = estate.board.indexOf(null);
  if (slot < 0 || (data.parts[chain] ?? 0) < 3 || !CHAINS[chain]) return false;
  estate.board[slot] = item(chain);
  data.parts[chain] -= 3;
  return true;
}

export function splitItem(estate,index) {
  const piece = estate.board[index], slot = estate.board.indexOf(null), data = village(estate);
  if (!data.tool || slot < 0 || piece?.kind !== 'item' || piece.lock || piece.level < 1) return false;
  estate.board[index] = item(piece.chain,piece.level - 1);
  estate.board[slot] = item(piece.chain,piece.level - 1);
  data.tool--;
  return true;
}

export function claimAlbum(estate,index) {
  const data = village(estate);
  if (!ALBUMS[index] || data.albums.includes(index) || !ALBUM_CARDS.every((_,i) => estate.cards.includes(index*5+i))) return false;
  data.albums.push(index);
  awardPack(estate,'Epic');
  awardChest(estate,'Order chest');
  return true;
}
