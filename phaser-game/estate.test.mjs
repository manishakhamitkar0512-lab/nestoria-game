import {test} from 'node:test';
import assert from 'node:assert/strict';
import * as game from './estate.mjs';

const start = Date.UTC(2026,11,10,12);

test('opening merges clear frost and webs, and the exact order pays only once', () => {
  const estate = game.fresh(start);
  assert.equal(estate.board.length, 63);
  assert.equal(game.serve(estate,0), null);
  assert.equal(game.move(estate,22,23,start),'merge');
  assert.equal(estate.board[30].lock,2);
  assert.equal(game.move(estate,23,24,start),'merge');
  assert.equal(estate.board[24].level,2);
  assert.equal(estate.board[24].lock,0);
  assert.ok(game.serve(estate,0));
  assert.equal(game.serve(estate,0),null);
  assert.equal(estate.coins,91);
  assert.equal(estate.stars,10);
  assert.equal(estate.board[24],null);
});

test('only qualifying merges count toward current day, and claim tracks are independent', () => {
  const estate = game.fresh(start);
  assert.ok(game.startEvent(estate,start));
  assert.equal(game.startEvent(estate,start+1),false);
  estate.board[22] = game.item(0);
  estate.board[21] = null;
  assert.equal(game.move(estate,22,21,start),'move');
  assert.equal(estate.event.counts[0],0);
  for (let i = 0; i < 13; i++) {
    estate.board[22] = game.item(0);
    estate.board[23] = game.item(0);
    assert.equal(game.move(estate,22,23,start),'merge');
  }
  assert.equal(estate.event.counts[0],10);
  assert.ok(game.claim(estate,0,false));
  assert.equal(game.claim(estate,0,false),false);
  assert.equal(game.claim(estate,0,true),false);
  assert.ok(game.claim(estate,0,true,true));
  assert.equal(game.claim(estate,0,true,true),false);
  assert.equal(estate.gems,18);
  assert.equal(estate.packs['Advanced Puzzle'],1);
  estate.board[22] = game.item(0);
  estate.board[23] = game.item(0);
  game.move(estate,22,23,start+game.DAY);
  assert.deepEqual(estate.event.counts,[10,1,0,0,0]);
  estate.board[22] = game.item(0);
  estate.board[23] = game.item(0);
  game.move(estate,22,23,start+game.DAY*5);
  assert.deepEqual(estate.event.counts,[10,1,0,0,0]);
  assert.ok(game.startEvent(estate,start+game.DAY*5));
});

test('all five generators consume Energy and saves preserve challenge rewards', () => {
  const estate = game.fresh(start);
  for (let index = 1; index <= 5; index++) assert.ok(game.spawn(estate,index,start));
  assert.equal(estate.energy,95);
  game.tick(estate,start+241_000);
  assert.equal(estate.energy,97);
  game.startEvent(estate,start);
  estate.event.counts[0] = 10;
  game.claim(estate,0,false);
  const values = new Map();
  const storage = {getItem:k=>values.get(k), setItem:(k,v)=>values.set(k,v)};
  game.persist(storage,estate);
  assert.deepEqual(game.load(storage),estate);
  assert.equal(game.claim(game.load(storage),0,false),false);
});

test('the prize pack opens once, follows the odds, and banks Energy', () => {
  const estate = game.fresh(start);
  game.awardPack(estate,'Advanced Puzzle');
  assert.equal(game.openPack(estate,'Advanced Puzzle',start),null);
  game.startEvent(estate,start);
  assert.deepEqual(game.openPack(estate,'Advanced Puzzle',start,()=>0),{cards:[],puzzle:[1,1,3],energy:10,diamond:undefined});
  assert.equal(game.openPack(estate,'Advanced Puzzle',start),null);
  assert.equal(estate.energyBank,10);
  assert.equal(estate.pieces.length,2);
});

test('smileys are earned once and exchanged only with sufficient balance and board space', () => {
  const estate = game.fresh(start);
  delete estate.smileys; // older save
  assert.equal(game.serve(estate,0),null);
  game.move(estate,22,23,start);
  game.move(estate,23,24,start);
  assert.ok(game.serve(estate,0));
  assert.equal(game.serve(estate,0),null);
  assert.equal(estate.smileys,1);
  assert.equal(game.exchangeSmiley(estate,0),false);
  estate.smileys = 3;
  const free = estate.board.indexOf(null);
  assert.equal(game.exchangeSmiley(estate,-1),false);
  assert.equal(game.exchangeSmiley(estate,0),true);
  assert.deepEqual(estate.board[free],game.item(0,1));
  assert.equal(estate.smileys,0);
  estate.smileys = 6;
  estate.board.fill(game.item(0));
  assert.equal(game.exchangeSmiley(estate,2),false);
  assert.equal(estate.smileys,6);
});

 test('intact crates resist direct merges; adjacent merges expose webs without crossing rows', () => {
  const estate = game.fresh(start);
  estate.board[21] = game.item(0,0,1);
  assert.equal(game.move(estate,22,21,start),'');
  assert.equal(estate.board[21].lock,1);
  assert.equal(game.move(estate,22,23,start),'merge');
  assert.equal(estate.board[30].lock,2);
  estate.board[22] = game.item(1);
  assert.equal(game.move(estate,22,30,start),'merge');
  assert.equal(estate.board[30].lock,0);
  assert.equal(estate.board[30].level,1);
  estate.board[20] = game.item(0);
  estate.board[19] = game.item(0);
  estate.board[21] = game.item(0,0,1);
  assert.equal(game.move(estate,19,20,start),'merge');
  assert.equal(estate.board[21].lock,1);
});
