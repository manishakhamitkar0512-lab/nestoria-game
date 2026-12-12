import test from 'node:test';
import assert from 'node:assert/strict';
import {fresh,item,order,serve} from './estate.mjs';

test('order rewards grant advertised event energy exactly once', () => {
  const state = fresh(0);
  state.board = Array(63).fill(null);
  state.board[0] = item(0,2);
  const request = order(state,0);
  assert.equal(request.eventEnergy,2);
  assert.equal(serve(state,0).eventEnergy,2);
  assert.equal(state.eventEnergy,2);
  assert.equal(state.board[0],null);
  assert.equal(serve(state,0),null);
  assert.equal(state.eventEnergy,2);
});
test('existing event balance is preserved and incomplete orders do not grant energy', () => {
  const state = fresh(0);
  state.board = Array(63).fill(null);
  state.eventEnergy = 7;
  assert.equal(serve(state,0),null);
  assert.equal(state.eventEnergy,7);
  state.board[0] = item(0,2);
  serve(state,0);
  assert.equal(state.eventEnergy,9);
});
