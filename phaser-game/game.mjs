import * as Estate from './estate.mjs';
import { connectFestival } from './festival-view.mjs';
import { collectEnergy } from './festival.mjs';
import * as Village from './village.mjs';
import { connectVillage } from './village-view.mjs';

const {COLS, ROWS, GOAL, DAYS, DAY} = Estate;
const $ = id => document.getElementById(id);
const state = Estate.load(window.localStorage);
const villageState = Village.village(state);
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
function rewardFlight(from,to,texture) {
  if (window.matchMedia('(prefers-reduced-motion: reduce)').matches || !from || !to) return;
  const start = from.getBoundingClientRect(), end = to.getBoundingClientRect();
  for (let i = 0; i < 5; i++) {
    const token = image(texture);
    token.className = 'reward-flight';
    token.style.left = (start.x + start.width / 2 - 16) + 'px';
    token.style.top = (start.y + start.height / 2 - 16) + 'px';
    document.body.append(token);
    const dx = end.x + end.width / 2 - start.x - start.width / 2;
    const dy = end.y + end.height / 2 - start.y - start.height / 2;
    const motion = token.animate([
      {transform:'scale(.55)',opacity:0},
      {transform:'translate(' + (i-2)*18 + 'px, -34px) scale(1.1)',opacity:1,offset:.38},
      {transform:'translate(' + dx + 'px, ' + dy + 'px) scale(.42)',opacity:.15}
    ],{duration:600,delay:i*40,easing:'ease-in-out'});
    motion.onfinish = () => token.remove();
  }
}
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
  $('energy-menu').setAttribute('aria-label','Energy · ' + state.energy);
  $('shop-menu').setAttribute('aria-label','Village shop · ' + state.gems + ' gems');
  $('menu').firstElementChild.src = art('customer_' + villageState.profile.avatar + '.png');
  $('menu').dataset.frame = villageState.profile.frame;
  $('daily').textContent = 'Daily Challenge · ' + Math.min(state.goalCounts.Daily ?? 0, 10) + '/10';
  const waiting = state.eventEnergyPending ?? 0;
  $('event-energy-balance').textContent = 'Event Energy · ' + (state.eventEnergy ?? 0);
  $('event-energy-collect').disabled = waiting === 0;
  $('event-energy-collect').textContent = waiting ? 'Collect +' + waiting : 'Merge to earn';
  const chestCount = Object.values(villageState.chests).reduce((sum,count)=>sum+count,0) + Number(Boolean(villageState.inbox));
  $('chest-count').hidden = chestCount === 0;
  $('chest-count').textContent = String(chestCount);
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
      const ingredient = element('span','','order-ingredient');
      const ready = Estate.matches(state,need).length >= need.quantity;
      ingredient.append(image(art(textureName({...need,kind:'item'}) + '.png'), Estate.CHAINS[need.chain][need.level]));
      if (ready && !completed) ingredient.append(element('b','✓'));
      needs.append(ingredient);
      if (need.quantity > 1) needs.append(document.createTextNode('×' + need.quantity));
    }
    const rewards = element('div','','order-rewards');
    rewards.append(image(art('sprite_5_2.png'),'Coins'),document.createTextNode('+'+request.coins),image(art('sprite_5_6.png'),'Restoration stars'),document.createTextNode('+'+request.stars),element('span','+'+request.eventEnergy+' Event Energy','order-event-energy'));
    rewards.append(control('+'+request.smileys+' Smileys',showSmileyExchange,{gold:true}));
    const serve = control(completed ? 'Served ✓' : available ? 'Serve' : 'Collect items', () => {
      const order = Estate.serve(state, slot);
      if (!order) return;
      Village.recordOrder(state,order);
      lastReceipt = {slot, order};
      receiptUntil = Date.now() + 1400;
      sound('reward');
      rewardFlight(card,document.querySelector('[data-balance="coins"]'),art('sprite_5_2.png'));
      update('Order served · +' + order.coins + ' coins · +' + order.stars + ' Snow Stars · +' + order.eventEnergy + ' Event Energy');
      setTimeout(renderOrders, 1430);
    }, {disabled:!available});
    card.append(portrait, needs, rewards, serve);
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
    return {text:'The bread is ready. Tap Serve on Mira’s order.', cells:bread,order:true};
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
  $('orders').classList.toggle('tutorial-focus',Boolean(hint?.order));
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
      marker:this.add.text(0,0,'',{fontFamily:'Arial',fontSize:'22px',fontStyle:'bold',color:'#ffffff',stroke:'#23476d',strokeThickness:4}).setOrigin(1,0).setDepth(3),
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
      this.tiles.fillStyle(highlighted ? 0x91cdca : (row + column) % 2 ? 0x7a8db8 : 0x8b9ec9);
      this.tiles.fillRoundedRect(x+1,y+1,SIZE-2,SIZE-2,7);
      this.tiles.lineStyle(1,0xe7ffef,.45).strokeRoundedRect(x+2,y+2,SIZE-4,SIZE-4,6);
      if (highlighted) this.tiles.lineStyle(3,0xffebaf,1).strokeRoundedRect(x+3,y+3,SIZE-6,SIZE-6,6);
      const {object,web,marker} = this.items[index];
      const needed = piece?.kind === 'item' && !piece.lock && state.orders.slice(0,state.delivered ? state.orders.length : 1).some((_,slot) => Estate.order(state,slot).items.some(need => need.chain === piece.chain && need.level === piece.level));
      const ready = piece?.kind === 'generator' && !piece.lock && piece.ready <= Date.now();
      marker.setPosition(x+SIZE-4,y+3).setText(ready?'ϟ':needed?'✓':'').setColor(ready?'#69d9ff':'#aaff65').setVisible(Boolean(ready||needed));
      object.setVisible(Boolean(piece) && !(this.dragged.visible && this.source === index));
      web.setVisible(piece?.lock === 2);
      if (piece) object.setTexture(piece.lock === 1 ? 'frost_parcel' : textureName(piece)).setPosition(x+36,y+36).setDisplaySize(67,67);
      if (piece?.lock === 2) web.setPosition(x+44,y+47).setDisplaySize(45,45);
      if (active.length && !highlighted) {
        this.tiles.fillStyle(0x121f38,.48).fillRoundedRect(x+1,y+1,SIZE-2,SIZE-2,7);
        object.setTint(0x919cb0);
        web.setTint(0x919cb0);
      } else {
        object.clearTint();
        web.clearTint();
      }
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
  const bank = state.event?.bank ?? 0;
  const bankMeter = document.createElement('progress');
  bankMeter.max = 15;
  bankMeter.value = Math.min(15,bank);
  bankMeter.setAttribute('aria-label','Bonus Bank progress');
  $('trail-bank').replaceChildren(element('h3','Bonus Bank'),
    element('p',state.event?.counts.every(count=>count>=GOAL) ? bank + '/15 bonus merges' : 'Complete all five trail milestones to start filling the bank.'),
    bankMeter,control(state.event?.bankClaimed?'Bank claimed':'Claim Diamond Pack + 10 gems',() => {
      if (!Estate.claimTrailBank(state)) return;
      sound('reward'); save(); renderTrail();
    },{disabled:bank<15||state.event?.bankClaimed,gold:true}));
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
const village = connectVillage({state,sheet,control,element,image,actions,update,sound,showMenu,art,textureName});
function showVillageHub() {
  const grid = element('div','','village-hub-grid');
  const features = [
    ['Chest cabinet','pack_art.png',village.chests],
    ['Card Album','sprite_5_6.png',village.album],
    ['Harbour Rally','sprite_3_5.png',village.race],
    ['Bonus Trail','sprite_5_2.png',village.bonus],
    ['Village shop','sprite_5_3.png',village.shop],
    ['Market Treasures','sprite_3_4.png',village.market],
    ['Generator Space','sprite_0_6.png',() => village.generators(showVillageHub)],
    ['Story','story0.jpg',storyIndex],
    ['Player Profile','customer_' + villageState.profile.avatar + '.png',village.profile],
  ];
  for (const [name,icon,open] of features) {
    const tile = control(name,open);
    tile.prepend(image(art(icon),''));
    grid.append(tile);
  }
  sheet('Explore Village',[grid]);
}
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
    control('Player profile',village.profile), control('Village shop',village.shop),
    control('Chest cabinet',village.chests), control('Card album',village.album),
    control('Harbour Rally',village.race), control('Harbour Bonus Trail',village.bonus),
    control('Market Treasures',village.market), control('Smiley Exchange · '+(state.smileys ?? 0),showSmileyExchange),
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
  ['The Key in the Storm',[['Mira','The storm took Grandma’s sign. Look, the key is still here.'],['Finn','Then we can get inside. I’ll clear the steps.'],['Mira','Let’s get the oven warm. Someone will come looking for bread.']]],
  ['The Recipe Beneath the Floor',[['Finn','Something’s making this floorboard stick. Can you lift that end?'],['Mira','Grandma’s recipe book! She wrote down what every neighbour liked.'],['Finn','Leave it open by the oven. We’ll need it when the village comes back.']]],
  ['A Light for Nestoria',[['Mira','The lantern is lit. Boats can find the harbour again.'],['Finn','I can see the first sail already.'],['Mira','Put another loaf in. They’ve had a long trip.']]],
];
function storyIndex() {
  sheet('Story', [actions(chapters.map(([title],index) => control(title,() => showChapter(index),{disabled:index>state.restored})))]);
}
function showChapter(index,page = 0) {
  const illustration = image(art('story' + index + '.jpg'),chapters[index][0]);
  illustration.className = 'sheet-art cinematic-art';
  const lines = chapters[index][1];
  const dialogue = lines.slice(0,page+1).map(([speaker,words],i) => {
    const row = element('article','','dialogue-line' + (i===page?' current':''));
    row.append(image(art('customer_' + (speaker==='Mira'?0:1) + '.png'),''),
      element('strong',speaker),element('p',words));
    return row;
  });
  sheet(chapters[index][0],[illustration,...dialogue,actions([
    control(page===lines.length-1?'Finish scene':'Continue',() => {
      sound('tap');
      if (page===lines.length-1) $('sheet').close();
      else showChapter(index,page+1);
    },{gold:true}),
    ...(page<lines.length-1 ? [control('Skip scene',() => $('sheet').close())] : []),
  ])]);
}
function showIsland() {
  const illustration = image(art((state.restored === Estate.REPAIRS.length ? 'island_restored' : 'island') + '.jpg'),'Nestoria island');
  illustration.className = 'sheet-art';
  const repair = Estate.REPAIRS[state.restored];
  const repairList = element('div','','repair-list');
  Estate.REPAIRS.forEach(([name],index) => {
    const badge = element('div',index<state.restored?'✓':'·');
    badge.title = name;
    badge.setAttribute('aria-label',name + (index<state.restored?' restored':' pending'));
    if (index<state.restored) badge.prepend(image(art('repair_' + index + '.png'),''));
    repairList.append(badge);
  });
  const contents = [illustration,element('p','Restoration · ' + state.restored + ' / ' + Estate.REPAIRS.length),repairList];
  if (repair) contents.push(control('Restore ' + repair[0] + ' · ' + repair[1] + ' stars',() => {
    if (!Estate.restore(state)) return;
    sound('reward'); update();
    sheet(repair[0] + ' restored',[image(art('repair_' + (state.restored-1) + '.png'),repair[0]),
      control(state.restored < chapters.length ? 'Continue story' : 'Back to island',
      () => state.restored < chapters.length ? showChapter(state.restored) : showIsland(),{gold:true})]);
  },{disabled:state.stars<repair[1],gold:true}));
  sheet('Island',contents);
}
function showStorage() {
  const contents = Array.from({length:16},(_,index) => {
    const piece = state.storage[index];
    if (!piece) return element('div','', 'storage-slot');
    const entry = control(pieceName(piece),() => { if (Estate.withdraw(state,index)) { update(); showStorage(); } },{disabled:!state.board.includes(null)});
    entry.prepend(image(art(textureName(piece)+'.png'),''));
    entry.classList.add('storage-slot');
    return entry;
  });
  const cabinet = element('div','','storage-cabinet');
  cabinet.append(...contents);
  sheet('Inventory',[element('p',state.storage.length + ' / 16 spaces'),cabinet,
    control('Generator space',() => village.generators(showStorage),{gold:true})]);
}
function showItem() {
  const piece = state.board[selected];
  if (!piece) return;
  const icon = image(art(textureName(piece) + '.png'),pieceName(piece));
  icon.className = 'item-img';
  const widgets = [icon,element('p','Level ' + (piece.level+1))];
  if (piece.kind === 'item') {
    const chain = element('ol','','item-chain');
    Estate.CHAINS[piece.chain].forEach((name,level) => {
      const entry = element('li',name,level === piece.level ? 'active' : '');
      entry.prepend(image(art(textureName(Estate.item(piece.chain,level))+'.png'),''));
      chain.append(entry);
    });
    widgets.push(chain,element('p','Generated by ' + Estate.GENERATORS[piece.chain]));
  }
  if (piece.lock) widgets.push(element('p','Merge nearby to clear snow, or merge with a matching item.'));
  else if (piece.kind === 'generator') {
    widgets.push(element('p','Produces ' + Estate.CHAINS[piece.chain].slice(0,piece.level+1).join(', ')));
    const outputs = element('ol','','item-chain');
    Estate.CHAINS[piece.chain].slice(0,piece.level+1).forEach((name,level) => {
      const entry = element('li',name);
      entry.prepend(image(art(textureName(Estate.item(piece.chain,level))+'.png'),''));
      outputs.append(entry);
    });
    widgets.push(outputs);
    if (piece.level<2) widgets.push(element('p','Next level also generates ' + Estate.CHAINS[piece.chain][piece.level+1]));
    if (piece.level < 2) widgets.push(control('Upgrade · ' + 160*(piece.level+1) + ' coins',() => {
      if (Estate.itemAction(state,selected,'upgrade')) { update(); showItem(); }
    },{disabled:state.coins<160*(piece.level+1),gold:true}));
  } else {
    widgets.push(actions(['store','sell','discard'].map(a => control(a[0].toUpperCase()+a.slice(1),() => {
      if (a === 'discard') sheet('Discard ' + pieceName(piece) + '?',[control('Discard item',() => completeItemAction(a))]);
      else completeItemAction(a);
    },{disabled:a==='store'&&state.storage.length>=16}))));
    if (piece.level>0 && villageState.tool) widgets.push(control('Split with scissors · ' + villageState.tool,() => {
      if (Village.splitItem(state,selected)) { sound('reward'); update(); showItem(); }
    },{disabled:!state.board.includes(null),gold:true}));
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
      const reveal = element('div','','pack-reveal');
      for (const [rarities,label] of [[result.cards,'Card'],[result.puzzle,'Puzzle piece']]) {
        rarities.forEach((rarity,index) => {
          const reward = element('div',label + ' · ' + rarity + '★','village-tile');
          reward.style.setProperty('--reveal-delay',index*65 + 'ms');
          reward.prepend(image(art('pack_art.png'),''));
          reveal.append(reward);
        });
      }
      if (reveal.childElementCount) results.push(reveal);
      if (result.diamond) results.push(element('p','Diamond puzzle piece revealed.'));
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

function launch() {
  if ($('title-screen').hidden) return;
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
}
$('play').onclick = launch;
$('explore-village').onclick = () => { launch(); showVillageHub(); };
$('village-hub').onclick = showVillageHub;
$('chests-shortcut').onclick = village.chests;
$('album-shortcut').onclick = village.album;
$('rally-shortcut').onclick = village.race;
$('menu').onclick = showMenu;
$('energy-menu').onclick = village.energy;
$('shop-menu').onclick = village.shop;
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
if (new URLSearchParams(window.location.search).get('view') === 'village') {
  document.addEventListener('click',() => sound('island'),{once:true});
  launch();
  showVillageHub();
}
window.setInterval(() => {
  if ($('title-screen').hidden) {
    if (Estate.tick(state, Date.now())) { save(); renderHud(); }
    if (scene && !scene.dragged.visible) scene.paint();
  }
  festival.sync();
  if (!$('reward-trail').hidden) {
    if (Estate.eventDay(state) !== renderedDay) renderTrail();
    else $('countdown').textContent = trailTimer(Date.now());
  }
}, 1000);

function showSmileyExchange() {
  const grid = element('div','','village-hub-grid');
  Estate.SMILEY_REWARDS.forEach((reward,index) => {
    const name = Estate.CHAINS[reward.chain][reward.level];
    const tile = control(name+' · '+reward.cost+' Smileys',() => {
      if (!Estate.exchangeSmiley(state,index)) return;
      sound('reward'); update(); showSmileyExchange();
    },{disabled:(state.smileys ?? 0)<reward.cost || !state.board.includes(null),gold:true});
    tile.prepend(image(art(textureName({...reward,kind:'item'})+'.png'),name));
    grid.append(tile);
  });
  sheet('Smiley Exchange',[element('p','Balance: '+(state.smileys ?? 0)+' Smileys'),grid,
    element('p',state.board.includes(null)?'Serve orders to earn Smileys. Redeemed items go straight to your board.':'Make an empty space on your board to exchange.' )]);
}
