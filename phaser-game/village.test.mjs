import assert from 'node:assert/strict';
import test from 'node:test';
import { claimTrailBank, fresh, item, load, move, persist, serve } from './estate.mjs';
import * as Village from './village.mjs';

test('daily chests, gem stock, and a pending choice persist without duplicate awards', () => {
  const state = fresh(0);
  assert.equal(Village.dailyChest(state,0),true);
  assert.equal(Village.dailyChest(state,0),false);
  assert.equal(Village.buyChest(state,'Energy chest',0),true);
  assert.equal(Village.buyChest(state,'Energy chest',0),false);
  assert.equal(state.gems,5);
  assert.deepEqual(Village.openChest(state,'Energy chest',()=>.42),{resource:'Energy',amount:50});
  assert.equal(state.energyBank,50);
  Village.awardChest(state,'Order chest');
  assert.deepEqual(Village.openChest(state,'Order chest'),{choices:true});
  assert.equal(Village.openChest(state,'Daily cache'),null);
  const storage = new Map();
  persist({setItem:(key,value)=>storage.set(key,value)},state);
  const saved = load({getItem:key=>storage.get(key)},0);
  const slot = saved.board.indexOf(null);
  assert.equal(Village.takeChestItem(saved,0),true);
  assert.deepEqual(saved.board[slot],item(0,2));
  assert.equal(Village.takeChestItem(saved,0),false);
});

test('orders progress the rally and bonus trail, and album rewards claim once', () => {
  const state = fresh(1);
  assert.equal(Village.startRace(state,1),true);
  assert.equal(Village.startRace(state,2),false);
  state.board[22] = item(0,2);
  const order = serve(state,0);
  Village.recordOrder(state,order,20);
  for (let i = 0; i < 7; i++) Village.recordOrder(state,order,21+i);
  assert.equal(Village.claimRace(state),1);
  assert.equal(Village.claimRace(state),null);
  assert.equal(Village.claimBonus(state),true);
  assert.equal(Village.claimBonus(state),true);
  assert.equal(Village.village(state).tool,1);
  assert.equal(Village.collectParts(state,0),true);
  state.board[22] = item(0,2);
  assert.equal(Village.splitItem(state,22),true);
  assert.deepEqual(state.board[22],item(0,1));
  state.cards = [0,1,2,3,4];
  assert.equal(Village.claimAlbum(state,0),true);
  assert.equal(Village.claimAlbum(state,0),false);
  assert.equal(state.packs.Epic,1);
});

test('the Deluxe Bank earns progress after the five-day streak and claims once', () => {
  const state = fresh(0);
  state.event = {startDay:0,counts:[10,10,10,10,9],free:[],deluxe:[]};
  const lastDay = 4*86_400_000;
  assert.equal(move(state,22,23,lastDay),'merge');
  assert.equal(state.event.bank,0);
  for (let n=0;n<15;n++) {
    state.board[22] = item(0);
    state.board[23] = item(0);
    assert.equal(move(state,22,23,lastDay),'merge');
  }
  assert.equal(claimTrailBank(state),true);
  assert.equal(claimTrailBank(state),false);
  assert.equal(state.packs.Diamond,1);
});
