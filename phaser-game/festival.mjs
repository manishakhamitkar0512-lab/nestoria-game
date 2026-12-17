import { DAY } from './estate.mjs';

const ANCHOR = Date.parse('2026-12-10T00:00:00+05:30');
export const PERIOD = 2 * DAY;
export const COLUMNS = 6;
export const SIZE = 42;
export const THEMES = [
  {id:'bakery', name:'Snowberry Bakery', host:'Pip', generator:'Baking basket', symbol:'🧺', prompt:'Help Pip bake a feast for the village.', items:['Wheat sheaf','Bread dough','Honey bun','Honey jar','Braided loaf','Festival basket'], icons:['🌾','🥣','🥯','🍯','🥖','🧺']},
  {id:'sky', name:'Starlight Workshop', host:'Tavi', generator:'Lantern kit', symbol:'🧰', prompt:'Help Tavi light the rooftops for the lantern parade.', items:['Brass wick','Violet candle','Glass star','Amber orb','Sky lantern','Comet lantern'], icons:['🪶','🕯️','⭐','🔮','🏮','🌠']},
  {id:'harbour', name:'Seaglass Regatta', host:'Nori', generator:'Beachcomber crate', symbol:'🪣', prompt:'Help Nori get the floating harbour ready for the regatta.', items:['Scallop shell','Sea glass','Coral stack','Pearl','Sailing compass','Mini lighthouse'], icons:['🐚','💎','🪸','🦪','🧭','⚓']},
];
export const FREE = [0,1,2,3,4];
export const VIP = [1,2,3,4,5];

export function collectEnergy(estate) {
  const pending = estate.eventEnergyPending ?? 0;
  if (!pending) return 0;
  estate.eventEnergy = (estate.eventEnergy ?? 0) + pending;
  estate.eventEnergyPending = 0;
  return pending;
}

export function rotation(at = Date.now()) {
  const cycle = Math.floor((at - ANCHOR) / PERIOD);
  const index = ((cycle % THEMES.length) + THEMES.length) % THEMES.length;
  return {cycle, theme:THEMES[index], until:ANCHOR + (cycle + 1) * PERIOD};
}

export function festival(estate, at = Date.now()) {
  const {cycle} = rotation(at);
  const previous = estate.festival;
  if (previous?.cycle === cycle && previous.period === PERIOD) return previous;
  const board = Array(SIZE).fill(null);
  board[0] = {generator:true};
  for (const [index,level,lock = false] of [[1,0],[2,0],[3,1],[4,1],[7,2,true],[8,2],[10,0],[13,1]]) {
    board[index] = {level,lock};
  }

  const credits = previous ? [...previous.credits, ...unclaimed(previous)] : [];
  estate.festival = {cycle,period:PERIOD,board,found:Array(5).fill(false),claimed:Array(5).fill(false),vipClaimed:Array(5).fill(false),started:false,draws:0,credits};
  return estate.festival;
}

function unclaimed(run) {
  return FREE.flatMap((_,index) => run.found[index] && !run.claimed[index] ? [index] : []);
}

function playable(run, source) {
  const piece = run.board[source];
  return run.started && piece && !piece.lock && !piece.generator;
}

export function move(estate, run, source, target) {
  if (source === target || !Number.isInteger(target) || target < 1 || target >= SIZE || !playable(run,source)) return null;
  const piece = run.board[source], other = run.board[target];
  if (!other) {
    run.board[target] = piece;
    run.board[source] = null;
    return 'move';
  }
  if (other.level !== piece.level || piece.level >= THEMES[0].items.length - 1) return null;
  if ((estate.eventEnergy ?? 0) < 1) return 'needs-energy';
  estate.eventEnergy--;
  run.board[source] = null;
  const level = other.level + 1;
  run.board[target] = {level,lock:false};
  run.found[level - 1] = true;
  return 'merge';
}

export function generate(run) {
  const slot = run.board.indexOf(null);
  if (!run.started || slot === -1) return -1;
  const level = run.draws % 4 >= 2 ? 1 : 0;
  run.board[slot] = {level,lock:false};
  run.draws++;
  return slot;
}

export function discard(run, index) {
  if (!playable(run,index)) return false;
  run.board[index] = null;
  return true;
}

export function claim(run, index, premium = false, entitled = false) {
  if (premium && !entitled) return false;
  const claimed = premium ? (run.vipClaimed ??= Array(VIP.length).fill(false)) : run.claimed;
  const slot = run.board.indexOf(null);
  if (!run.found[index] || claimed[index] || slot < 0) return false;
  const rewards = premium ? VIP : FREE;
  run.board[slot] = {level:rewards[index],lock:false};
  claimed[index] = true;
  return true;
}

export function claimPrevious(run) {
  let count = 0;
  for (let slot = 1; slot < run.board.length && count < run.credits.length; slot++) {
    if (run.board[slot] !== null) continue;
    run.board[slot] = {level:FREE[run.credits[count++]],lock:false};
  }
  run.credits.splice(0,count);
  return count;
}
