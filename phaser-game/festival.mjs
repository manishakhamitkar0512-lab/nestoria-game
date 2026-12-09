import { awardPack, DAY } from './estate.mjs';

const ANCHOR = Date.parse('2026-12-10T00:00:00+05:30');
export const PERIOD = 5 * DAY;
export const COLUMNS = 6;
export const SIZE = 42;
export const THEMES = [
  {id:'bakery', name:'Snowberry Bakery', host:'Pip', generator:'Baking basket', symbol:'🧺', prompt:'Help Pip bake a feast for the village.', items:['Wheat sheaf','Bread dough','Honey bun','Honey jar','Braided loaf','Festival basket'], icons:['🌾','🥣','🥯','🍯','🥖','🧺']},
  {id:'sky', name:'Starlight Workshop', host:'Tavi', generator:'Lantern kit', symbol:'🧰', prompt:'Help Tavi light the rooftops for the lantern parade.', items:['Brass wick','Violet candle','Glass star','Amber orb','Sky lantern','Comet lantern'], icons:['🪶','🕯️','⭐','🔮','🏮','🌠']},
  {id:'harbour', name:'Seaglass Regatta', host:'Nori', generator:'Beachcomber crate', symbol:'🪣', prompt:'Help Nori get the floating harbour ready for the regatta.', items:['Scallop shell','Sea glass','Coral stack','Pearl','Sailing compass','Mini lighthouse'], icons:['🐚','💎','🪸','🦪','🧭','⚓']},
];
export const FREE = [[30,0],[75,0],[0,3],[150,0],[0,8]];
export const VIP = ['50 Energy', 'Premium Pack', '100 Energy', 'Superb Pack', 'Diamond Pack'];

export function rotation(at = Date.now()) {
  const cycle = Math.floor((at - ANCHOR) / PERIOD);
  const index = ((cycle % THEMES.length) + THEMES.length) % THEMES.length;
  return {cycle, theme:THEMES[index], until:ANCHOR + (cycle + 1) * PERIOD};
}

export function festival(estate, at = Date.now()) {
  const {cycle} = rotation(at);
  const previous = estate.festival;
  if (previous?.cycle === cycle) return previous;
  const board = Array(SIZE).fill(null);
  board[0] = {generator:true};
  for (const [index,level,lock = false] of [[1,0],[2,0],[3,1],[4,1],[7,2,true],[8,2],[10,0],[13,1]]) {
    board[index] = {level,lock};
  }

  const credits = previous ? [...previous.credits, ...unclaimed(previous)] : [];
  estate.festival = {cycle,board,found:Array(5).fill(false),claimed:Array(5).fill(false),started:false,draws:0,credits};
  return estate.festival;
}

function unclaimed(run) {
  return FREE.flatMap((_,index) => run.found[index] && !run.claimed[index] ? [index] : []);
}

function playable(run, source) {
  const piece = run.board[source];
  return run.started && piece && !piece.lock && !piece.generator;
}

export function move(run, source, target) {
  if (source === target || !Number.isInteger(target) || target < 1 || target >= SIZE || !playable(run,source)) return null;
  const piece = run.board[source], other = run.board[target];
  if (!other) {
    run.board[target] = piece;
    run.board[source] = null;
    return 'move';
  }
  if (other.level !== piece.level || piece.level >= THEMES[0].items.length - 1) return null;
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

function award(estate, index) {
  const [coins,gems] = FREE[index];
  estate.coins += coins;
  estate.gems += gems;
  if (index === FREE.length - 1) awardPack(estate,'Premium');
}

export function claim(estate, run, index) {
  if (!run.found[index] || run.claimed[index]) return false;
  run.claimed[index] = true;
  award(estate,index);
  return true;
}

export function claimPrevious(estate, run) {
  if (!run.credits.length) return 0;
  const count = run.credits.length;
  for (const index of run.credits) award(estate,index);
  run.credits = [];
  return count;
}
