import * as Estate from './estate.mjs';
import { connectFestival } from './festival-view.mjs';
import { collectEnergy } from './festival.mjs';

const {COLS, ROWS, GOAL, DAYS, DAY} = Estate;
const $ = id => document.getElementById(id);
const state = Estate.load(window.localStorage);
const art = name => 'art/' + name;
const icon = {energy:'sprite_5_4', stars:'sprite_5_6', coins:'sprite_5_2', gems:'sprite_5_3'};
const textureName = piece => 'sprite_' + piece.chain + '_' + (piece.kind === 'generator' ? 6 : piece.level);
const pieceName = piece => piece.kind === 'generator' ? Estate.GENERATORS[piece.chain] : Estate.CHAINS[piece.chain][piece.level];
const audio = Object.fromEntries(['island','tap','merge','reward'].map(name => [name, new Audio('audio/' + name + '.wav')]));
audio.island.loop = true;
audio.island.volume = .22;
let selected = -1;
let game, scene;
let receiptUntil = 0;
let lastReceipt;
let renderedDay;

function sound(name) {
  if (!state.sound) return;
  if (name !== 'island') audio[name].currentTime = 0;
  audio[name].play().catch(() => {});
}
function save() {
  try { Estate.persist(window.localStorage, state); }
  catch { $('board-status').textContent = 'Local saving is unavailable in this browser.'; }
}
function message(text) { $('board-status').textContent = text; }
function image(path, alt = '') {
  const img = document.createElement('img');
  img.src = path;
  img.alt = alt;
  return img;
}
function element(tag, value, className) {
  const node = document.createElement(tag);
  if (value) node.textContent = value;
  if (className) node.className = className;
  return node;
}
function control(label, action, {disabled = false, gold = false} = {}) {
  const button = element('button', label, gold ? 'gold' : '');
  button.type = 'button';
  button.disabled = disabled;
  button.addEventListener('click', action);
  return button;
}
function refresh() {
  renderHud();
  renderOrders();
  renderTutorial();
  scene?.paint();
}
function update(text) {
  save();
  refresh();
  if (text) message(text);
}
function renderHud() {
  for (const balance of document.querySelectorAll('[data-balance]')) {
    const key = balance.dataset.balance;
    const label = key === 'stars' ? 'Snow Stars' : key[0].toUpperCase() + key.slice(1);
    balance.replaceChildren(image(art(icon[key] + '.png'), label), document.createTextNode(String(state[key])));
  }
  $('daily').textContent = 'Daily Challenge · ' + Math.min(state.goalCounts.Daily ?? 0, 10) + '/10';
  const waiting = state.eventEnergyPending ?? 0;
  $('event-energy-balance').textContent = 'Event Energy · ' + (state.eventEnergy ?? 0);
  $('event-energy-collect').disabled = waiting === 0;
  $('event-energy-collect').textContent = waiting ? 'Collect +' + waiting : 'Merge to earn';
}

function renderOrders() {
  const cards = [];
  const receipt = Date.now() < receiptUntil;
  for (let slot = 0; slot < (state.delivered === 0 || (receipt && state.delivered === 1) ? 1 : state.orders.length); slot++) {
    const completed = receipt && lastReceipt.slot === slot;
    const request = completed ? lastReceipt.order : Estate.order(state, slot);
    const available = !completed && request.items.every(need => Estate.matches(state, need).length >= need.quantity);
    const card = element('article', '', 'order' + (available ? ' valid' : ''));
    const portrait = image(art('customer_' + (request.id % 3) + '.png'), ['Mira','Finn','Harbor baker'][request.id % 3]);
    portrait.className = 'portrait';
    const needs = element('div', '', 'needs');
    for (const need of request.items) {
      needs.append(image(art(textureName({...need,kind:'item'}) + '.png'), Estate.CHAINS[need.chain][need.level]));
      if (need.quantity > 1) needs.append(document.createTextNode('×' + need.quantity));
    }
    const serve = control(completed ? 'Served ✓' : available ? 'Serve' : '+' + request.coins + ' coins', () => {
      const order = Estate.serve(state, slot);
      if (!order) return;
      lastReceipt = {slot, order};
      receiptUntil = Date.now() + 1400;
      sound('reward');
      update('Order served · +' + order.coins + ' coins · +' + order.stars + ' Snow Stars');
      setTimeout(renderOrders, 1430);
    }, {disabled:!available});
    card.append(portrait, needs, serve);
    cards.push(card);
  }
  $('orders').replaceChildren(...cards);
}

function openingHint() {
  if (state.delivered !== 0) return null;
  const bread = Estate.matches(state, Estate.item(0, 2));
  const oven = state.board.findIndex(piece => piece?.kind === 'generator' && piece.chain === 0);
  if (bread.length) {
    if (oven >= 0 && !state.board[oven].used) return {text:'Tap the bakery oven for flour, then serve Mira.', cells:[oven]};
    return {text:'The bread is ready. Tap Serve on Mira’s order.', cells:bread};
  }
  const dough = Estate.matches(state, Estate.item(0,1));
  const web = state.board.findIndex(piece => piece?.chain === 0 && piece.level === 1 && piece.lock === 2);
  if (dough.length && web >= 0) return {text:'Drag your dough onto the matching piece in the cobweb.', cells:[dough[0],web]};
  if (dough.length >= 2) return {text:'Merge two pieces of dough to bake a bread roll.', cells:dough.slice(0,2)};
  const flour = Estate.matches(state, Estate.item(0));
  if (flour.length >= 2) return {text:'Drag one bag of flour onto the other to make dough.', cells:flour.slice(0,2)};
  return {text:'Tap the bakery oven to make more flour.', cells:[oven]};
}
function renderTutorial() {
  const hint = openingHint(), tutorial = $('tutorial');
  tutorial.hidden = !hint;
  if (!hint) return;
  tutorial.textContent = hint.text;
  tutorial.classList.toggle('low', hint.cells.some(index => index >= 0 && index < 14));
}
function choose(index) {
  const piece = state.board[index];
  if (selected !== index && selected >= 0 && state.board[selected]?.kind === 'item' && piece?.kind === 'item' &&
      state.board[selected].chain === piece.chain && state.board[selected].level === piece.level && merge(selected,index)) return;
  selected = piece ? index : -1;
  $('item').disabled = !piece;
  if (piece?.kind === 'generator') {
    if (Estate.spawn(state, index)) {
      sound('tap');
      update(pieceName(piece) + ' · −1 energy');
      return;
    }
    message(piece.ready > Date.now() ? pieceName(piece) + ' is recharging.' : 'Make space on the board or wait for energy.');
  } else {
    message(piece ? pieceName(piece) + (piece.lock ? ' · Merge to unlock' : ' · Level ' + (piece.level + 1)) : 'Tap an item to see its details.');
  }
  scene.paint();
}
function merge(source, target) {
  const result = Estate.move(state, source, target);
  if (!result) return false;
  selected = target;
  $('item').disabled = false;
  if (result === 'merge') {
    sound('merge');
    if (state.board[target]) scene.spark(target);
  }
  update(result === 'merge' ? pieceName(state.board[target]) + ' · +1 Event Energy to collect' : '');
  return true;
}

const SIZE = 72;
class MergeBoard extends Phaser.Scene {
  constructor() { super('merge-board'); }
  preload() {
    for (let chain = 0; chain <= 5; chain++) {
      for (let level = 0; level <= 6; level++) {
        const name = 'sprite_' + chain + '_' + level;
        this.load.image(name, art(name + '.png'));
      }
    }
    this.load.image('frost_parcel', art('frost_parcel.png'));
  }
  create() {
    scene = this;
    this.tiles = this.add.graphics().setDepth(0);
    this.items = state.board.map(() => ({
      object:this.add.image(0,0,'sprite_0_0').setDepth(1),
      web:this.add.image(0,0,'sprite_5_1').setDepth(2),
    }));
    this.dragged = this.add.image(0,0,'sprite_0_0').setDepth(3).setVisible(false);
    this.source = -1;
    this.input.on('pointerdown', pointer => {
      this.source = this.cellAt(pointer.x, pointer.y);
      this.start = {x:pointer.x, y:pointer.y};
      this.pointerId = pointer.id;
    });
    this.input.on('pointermove', pointer => {
      const piece = state.board[this.source];
      if (pointer.id !== this.pointerId || !pointer.isDown || !piece || piece.lock) return;
      if (Phaser.Math.Distance.Between(pointer.x,pointer.y,this.start.x,this.start.y) < 10) return;
      this.dragged.setTexture(textureName(piece)).setPosition(pointer.x,pointer.y).setDisplaySize(SIZE,SIZE).setVisible(true);
      this.items[this.source].object.setVisible(false);
    });
    this.input.on('pointerup', pointer => {
      if (this.pointerId !== pointer.id) return;
      const target = this.cellAt(pointer.x,pointer.y);
      const source = this.source;
      const drag = this.dragged.visible;
      this.cancel();
      if (drag && target >= 0) merge(source,target);
      else if (!drag && target >= 0 && source === target) choose(target);
    });
    this.input.on('pointerupoutside', () => this.cancel());
    window.addEventListener('blur', () => this.cancel());
    refresh();
  }
  cellAt(x,y) {
    if (x < 0 || y < 0 || x >= COLS*SIZE || y >= ROWS*SIZE) return -1;
    return Math.floor(y/SIZE)*COLS + Math.floor(x/SIZE);
  }
  cancel() {
    this.source = -1;
    this.dragged.setVisible(false);
    this.paint();
  }
  paint() {
    const active = openingHint()?.cells ?? [];
    this.tiles.clear();
    state.board.forEach((piece, index) => {
      const column = index % COLS, row = Math.floor(index / COLS), x = column * SIZE, y = row * SIZE;
      const highlighted = selected === index || active.includes(index);
      this.tiles.fillStyle(highlighted ? 0x91cdca : (row + column) % 2 ? 0x78a1af : 0x8bb3bd);
      this.tiles.fillRoundedRect(x+1,y+1,SIZE-2,SIZE-2,7);
      this.tiles.lineStyle(1,0xe7ffef,.45).strokeRoundedRect(x+2,y+2,SIZE-4,SIZE-4,6);
      if (highlighted) this.tiles.lineStyle(3,0xffebaf,1).strokeRoundedRect(x+3,y+3,SIZE-6,SIZE-6,6);
      const {object,web} = this.items[index];
      object.setVisible(Boolean(piece) && !(this.dragged.visible && this.source === index));
      web.setVisible(piece?.lock === 2);
      if (piece) object.setTexture(piece.lock === 1 ? 'frost_parcel' : textureName(piece)).setPosition(x+36,y+36).setDisplaySize(67,67);
      if (piece?.lock === 2) web.setPosition(x+44,y+47).setDisplaySize(45,45);
    });
  }
  spark(index) {
    const x = (index%COLS)*SIZE+36, y = Math.floor(index/COLS)*SIZE+36;
    for (let i = 0; i < 7; i++) {
      const angle = i * Math.PI * 2 / 7;
      const mote = this.add.star(x,y,4,2,8,0xffe0a3).setDepth(4);
      this.tweens.add({targets:mote, x:x+Math.cos(angle)*53, y:y+Math.sin(angle)*53, alpha:0, duration:380, onComplete:() => mote.destroy()});
    }
  }
}

function showBoard() {
  $('reward-trail').hidden = true;
  $('dashboard').hidden = false;
  window.scrollTo(0, 0);
  game?.scale.getParentBounds();
  game?.scale.refresh();
  update();
}
function openTrail() {
  if ($('sheet').open) $('sheet').close();
  $('dashboard').hidden = true;
  $('reward-trail').hidden = false;
  $('trail-notice').textContent = '';
  renderTrail();
  $('trail-back').focus();
  window.scrollTo(0,0);
}

function trailTimer(now) {
  const day = Estate.eventDay(state, now);
  if (!state.event) return 'Five calendar days once started';
  if (day >= DAYS) return 'Challenge ended';
  if (day < 0) return 'Waiting for the challenge start';
  const left = Math.max(0,(state.event.startDay + DAYS)*DAY - now);
  const hours = Math.ceil(left / 3_600_000);
  return 'Ends in ' + Math.floor(hours/24) + 'd ' + (hours%24) + 'h';
}

function cardForPrize(day, premium, count, current) {
  const prize = Estate.reward(day,premium);
  const claimed = Boolean(state.event?.[premium ? 'deluxe' : 'free'][day]);
  const label = claimed ? 'Claimed ✓' : premium ? 'Pass required' : current > day ? 'Ended' : current === day ? 'In progress' : 'Upcoming';
  const card = element('div','', ['prize',premium ? 'deluxe' : '',claimed ? 'claimed' : ''].join(' '));
  const loot = element('div','','loot');
  loot.append(image(art('sprite_5_3.png')));
  if (prize.pack) loot.append(image(art('pack_art.png'), prize.pack + ' Pack'));
  card.append(loot, element('strong','+' + prize.gems + ' gems'));
  if (count >= GOAL && !claimed && !premium) {
    const claimButton = control('Claim', () => {
      if (!Estate.claim(state,day,false)) return;
      save();
      sound('reward');
      renderTrail();
      $('trail-notice').textContent = 'Day ' + (day + 1) + ' reward claimed. +' + prize.gems + ' gems and ' + prize.pack + ' Pack.';
    });
    claimButton.setAttribute('aria-label', 'Claim free reward for day ' + (day + 1));
    card.append(claimButton);
  } else {
    card.append(element('span',label,'state'));
  }
  return card;
}

function renderTrail() {
  const now = Date.now(), day = Estate.eventDay(state, now);
  renderedDay = day;
  const active = day >= 0 && day < DAYS;
  $('day-goal').textContent = active ? 'Day ' + (day + 1) + ' · ' + state.event.counts[day] + ' / ' + GOAL + ' merges' : GOAL + ' merges per day';
  $('progress').value = active ? state.event.counts[day] : 0;
  $('countdown').textContent = trailTimer(now);
  const action = $('event-action');
  action.textContent = active ? 'Deluxe Pass info' : day >= DAYS ? 'Start again' : day < 0 && state.event ? 'Deluxe Pass info' : 'Start challenge';
  action.onclick = () => {
    if (active || (day < 0 && state.event)) {
      sheet('Deluxe Pass', [
        element('p','Deluxe adds 5 gems per completed day and a Diamond Pack on day 5.'),
        element('p','Deluxe purchases and purchase restoration are unavailable in this preview. You can still earn every Free reward.'),
      ]);
    } else {
      if (day >= DAYS && state.event.counts.some((count,index) => count >= GOAL && !state.event.free[index])) {
        $('trail-notice').textContent = 'Claim your unlocked Free rewards before starting again.';
        return;
      }
      if (Estate.startEvent(state)) {
        save();
        $('trail-notice').textContent = 'Challenge started. Merge matching items on the board.';
        renderTrail();
      }
    }
  };
  $('milestones').replaceChildren(...Array.from({length:DAYS}, (_,index) => {
    const count = state.event?.counts[index] ?? 0;
    const row = element('li','','milestone');
    const marker = element('div','','milestone-marker' + (index === day || count >= GOAL ? ' active' : ''));
    marker.append(element('strong','Day ' + (index + 1)), element('span',count + '/' + GOAL));
    row.append(cardForPrize(index,false,count,day),marker,cardForPrize(index,true,count,day));
    return row;
  }));
}

function sheet(title, contents) {
  $('sheet-title').textContent = title;
  $('sheet-content').replaceChildren(...contents);
  if (!$('sheet').open) $('sheet').showModal();
}
function actions(items) {
  const wrapper = element('div','','sheet-actions');
  wrapper.append(...items);
  return wrapper;
}
const festival = connectFestival({state,save,sound,showBoard,sheet});
function showGoal(period) {
  if (Estate.tick(state,Date.now())) save();
  const [need, gems, pack] = Estate.TARGETS[period];
  const count = state.goalCounts[period] ?? 0;
  sheet(period + ' Challenge', [element('p','Merge items · ' + Math.min(count,need) + ' / ' + need),
    element('p','Reward · ' + gems + ' gems + ' + pack + ' Pack'),
    control(state.goalClaims[period] ? 'Claimed' : 'Claim reward', () => {
      if (!Estate.claimGoal(state,period)) return;
      sound('reward');
      update();
      showGoal(period);
    },{disabled:count < need || state.goalClaims[period],gold:true})]);
}
function showMenu() {
  sheet('Nestoria', [actions([
    control('Story', () => storyIndex()), control('Weekly Challenge', () => showGoal('Weekly')),
    control('5-Day Event',festival.open),
    control('Monthly Challenge', () => showGoal('Monthly')), control('Deluxe Challenge',openTrail,{gold:true}),
    control('Daily Reward', dailyReward), control('Achievements', showAchievements), control('Card Packs',showPacks),
    control('Sound ' + (state.sound ? 'on' : 'off'), () => {
      state.sound = !state.sound;
      if (state.sound) sound('island');
      else audio.island.pause();
      save();
      showMenu();
    }),
  ])]);
}
function dailyReward() {
  const used = state.dailyLogin >= Math.floor(Date.now()/DAY);
  sheet('Daily Reward', [element('p','Login streak · ' + state.streak + ' / 7'),control(used?'Claimed today':'Claim coins and gems',() => {
    if (!Estate.claimLogin(state)) return;
    sound('reward');
    update();
    dailyReward();
  },{disabled:used,gold:true})]);
}
function showAchievements() {
  const goal = Estate.MILESTONES[state.milestones];
  if (!goal) { sheet('Achievements',[element('p','All merge milestones claimed.')]); return; }
  sheet('Achievements',[element('p','Merge milestone · ' + state.merges + ' / ' + goal),
    control('Claim ' + (state.milestones+1)*5 + ' gems',() => {
      Estate.awardPack(state,['Rare','Epic','Legendary','XL Epic','Diamond','XL Legendary'][state.milestones]);
      state.gems += ++state.milestones * 5;
      sound('reward'); update(); showAchievements();
    },{disabled:state.merges < goal,gold:true})]);
}
const chapters = [
  ['The Key in the Storm','Mira finds a key among the storm debris. The warmth of her grandmother’s bakery is worth rebuilding.'],
  ['The Recipe Beneath the Floor','Beneath a loose floorboard, Mira and Finn discover the recipe book that once brought the village together.'],
  ['A Light for Nestoria','The island lights up as neighbors bring their own stories back to the harbor.'],
];
function storyIndex() {
  sheet('Story', [actions(chapters.map(([title],index) => control(title,() => showChapter(index),{disabled:index>state.restored})))]);
}
function showChapter(index) {
  const illustration = image(art('story' + index + '.jpg'),chapters[index][0]);
  illustration.className = 'sheet-art';
  sheet(chapters[index][0],[illustration,element('p',chapters[index][1]),control('Return to board',() => $('sheet').close(),{gold:true})]);
}
function showIsland() {
  const illustration = image(art((state.restored === Estate.REPAIRS.length ? 'island_restored' : 'island') + '.jpg'),'Nestoria island');
  illustration.className = 'sheet-art';
  const repair = Estate.REPAIRS[state.restored];
  const contents = [illustration,element('p','Restoration · ' + state.restored + ' / ' + Estate.REPAIRS.length)];
  if (repair) contents.push(control('Restore ' + repair[0] + ' · ' + repair[1] + ' stars',() => {
    if (!Estate.restore(state)) return;
    sound('reward'); update();
    if (state.restored < chapters.length) showChapter(state.restored);
    else showIsland();
  },{disabled:state.stars<repair[1],gold:true}));
  sheet('Island',contents);
}
function showStorage() {
  const contents = state.storage.map((piece,index) => {
    const entry = control(pieceName(piece),() => { if (Estate.withdraw(state,index)) { update(); showStorage(); } },{disabled:!state.board.includes(null)});
    return entry;
  });
  sheet('Storage',[element('p',state.storage.length + ' / 16 spaces'),actions(contents)]);
}
function showItem() {
  const piece = state.board[selected];
  if (!piece) return;
  const icon = image(art(textureName(piece) + '.png'),pieceName(piece));
  icon.className = 'item-img';
  const widgets = [icon,element('p','Level ' + (piece.level+1))];
  if (piece.kind === 'item') widgets.push(element('p','Source generator · ' + Estate.GENERATORS[piece.chain]));
  if (piece.lock) widgets.push(element('p','Merge nearby to clear snow, or merge with a matching item.'));
  else if (piece.kind === 'generator') {
    widgets.push(element('p','Produces ' + Estate.CHAINS[piece.chain].slice(0,piece.level+1).join(', ')));
    if (piece.level < 2) widgets.push(control('Upgrade · ' + 160*(piece.level+1) + ' coins',() => {
      if (Estate.itemAction(state,selected,'upgrade')) { update(); showItem(); }
    },{disabled:state.coins<160*(piece.level+1),gold:true}));
  } else {
    widgets.push(actions(['store','sell','discard'].map(a => control(a[0].toUpperCase()+a.slice(1),() => {
      if (a === 'discard') sheet('Discard ' + pieceName(piece) + '?',[control('Discard item',() => completeItemAction(a))]);
      else completeItemAction(a);
    },{disabled:a==='store'&&state.storage.length>=16}))));
  }
  sheet(pieceName(piece),widgets);
}
function completeItemAction(action) {
  if (!Estate.itemAction(state,selected,action)) return;
  selected = -1;
  $('item').disabled = true;
  $('sheet').close();
  update();
}
function showPacks() {
  const available = Object.entries(state.packs).filter(([,count]) => count > 0);
  const day = Estate.eventDay(state);
  const active = day >= 0 && day < DAYS;
  const contents = [element('p','Cards · ' + state.cards.length + '/15 · Puzzle · ' + state.pieces.length + '/16')];
  if (state.energyBank) contents.push(control('Collect banked Energy · ' + state.energyBank,() => {
    const amount = Math.min(Estate.MAX_ENERGY - state.energy,state.energyBank);
    state.energyBank -= amount;
    state.energy += amount;
    if (state.energy === Estate.MAX_ENERGY) state.energyAt = Date.now();
    update(); showPacks();
  },{disabled:state.energy>=Estate.MAX_ENERGY}));
  if (!available.length) contents.push(element('p','Earn packs through orders and challenges.'));
  for (const [pack,count] of available) contents.push(actions([
    control('Open ' + pack + ' · ×' + count,() => {
      const result = Estate.openPack(state,pack);
      if (!result) return;
      sound('reward'); update();
      const results = [];
      if (result.cards.length) results.push(element('p','Cards · ' + result.cards.map(r => r+'★').join(', ')));
      if (result.puzzle.length) results.push(element('p','Puzzle pieces · ' + result.puzzle.map(r => r+'★').join(', ') + (result.diamond?' + Diamond':'')));
      if (result.energy) results.push(element('p','Banked energy · +' + result.energy));
      sheet(pack + ' opened',[...results,control('Back to packs',showPacks)]);
    },{disabled:!active&&!Estate.PACK_ODDS[pack].cards,gold:true}),
    control(pack + ' odds',() => {
      const odds = Estate.PACK_ODDS[pack];
      const lines = [];
      for (const [heading,slots] of [['Card',odds.cards],['Puzzle piece (event only)',odds.puzzles]]) {
        slots?.forEach((weights,i) => lines.push(element('p',heading + ' ' + (i+1) + ' · ' + weights.map((chance,r) => chance ? (r+1)+'★ '+chance+'%' : '').filter(Boolean).join(' / '))));
      }
      if (odds.energy) lines.push(element('p','Energy · ' + odds.energy[0] + ' (70%) / ' + odds.energy[1] + ' (30%)'));
      if (odds.diamond) lines.push(element('p','Diamond piece · 100% while the event is active'));
      sheet(pack + ' odds',[...lines,control('Back to packs',showPacks)]);
    }),
  ]));
  if (!active) contents.push(element('p','Puzzle pieces drop during Lantern Trail.'));
  sheet('Card Packs',contents);
}

$('play').addEventListener('click', () => {
  $('title-screen').hidden = true;
  $('dashboard').hidden = false;
  sound('island');
  game = new Phaser.Game({
    type:Phaser.CANVAS, parent:'board', width:COLS*SIZE, height:ROWS*SIZE,
    scale:{mode:Phaser.Scale.FIT,autoCenter:Phaser.Scale.CENTER_BOTH},
    render:{antialias:true}, scene:MergeBoard,
  });
  if (Estate.tick(state,Date.now())) save();
  if (!state.introSeen) { state.introSeen = true; save(); }
  update('Tap a piece or drag two matching items together.');
}, {once:true});
$('menu').onclick = showMenu;
$('daily').onclick = () => showGoal('Daily');
$('festival-open').onclick = festival.open;
$('event-energy-collect').onclick = () => {
  const collected = collectEnergy(state);
  if (!collected) return;
  sound('reward');
  update('Collected ' + collected + ' Event Energy.');
};
$('trail').onclick = openTrail;
$('trail-back').onclick = showBoard;
$('island').onclick = showIsland;
$('storage').onclick = showStorage;
$('item').onclick = showItem;
window.setInterval(() => {
  if ($('title-screen').hidden && Estate.tick(state, Date.now())) { save(); renderHud(); }
  festival.sync();
  if (!$('reward-trail').hidden) {
    if (Estate.eventDay(state) !== renderedDay) renderTrail();
    else $('countdown').textContent = trailTimer(Date.now());
  }
}, 1000);
