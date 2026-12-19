import test from 'node:test';
import assert from 'node:assert/strict';
import {fresh, move, spawn, serve} from './estate.mjs';
test('invalid touch coordinates and order slots cannot mutate saved state', () => {
 const now = Date.now(), state = fresh(now);
 const before = structuredClone(state);
 for (const index of [-1,63,1.5,NaN,undefined]) {
   assert.equal(move(state,22,index,now),'');
   assert.equal(move(state,index,22,now),'');
   assert.equal(serve(state,index),null);
 }
 assert.deepEqual(state,before);
 assert.equal(state.board.length,63);
});
test('locked generator cannot spend energy or spawn', () => {
 const now = Date.now(), state = fresh(now);
 const index = state.board.findIndex(p => p?.kind === 'generator');
 assert.ok(index >= 0);
 state.board[index].lock = 1;
 const before = structuredClone(state);
 assert.equal(spawn(state,index,now),false);
 assert.deepEqual(state,before);
});
