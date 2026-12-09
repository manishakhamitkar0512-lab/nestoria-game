import assert from 'node:assert/strict';
import test from 'node:test';
import { fresh, load, persist } from './estate.mjs';
import * as Event from './festival.mjs';

const START = Date.parse('2026-12-10T00:00:00+05:30');

test('every fifth day rotates the full theme and returns to the first after three editions', () => {
  const names = [0,1,2,3].map(index => Event.rotation(START + index * Event.PERIOD).theme.host);
  assert.deepEqual(names,['Pip','Tavi','Nori','Pip']);
  assert.equal(Event.rotation(START + Event.PERIOD - 1).theme.host,'Pip');
  assert.equal(Event.rotation(START).until, START + Event.PERIOD);
});

test('the event board, discoveries and claims persist independently of the deluxe trail', () => {
  const estate = fresh(START);
  const run = Event.festival(estate,START);
  assert.equal(Event.move(run,1,2), null);
  run.started = true;
  assert.equal(Event.move(run,1,2), 'merge');
  assert.equal(Event.move(run,3,4), 'merge');
  assert.equal(Event.move(run,8,7), 'merge');
  assert.equal(Event.move(run,1,7), null);
  assert.equal(Event.move(run,4,0), null);
  assert.equal(estate.event,null);
  assert.equal(estate.merges,0);
  const storage = new Map();
  persist({setItem:(key,value) => storage.set(key,value)}, estate);
  const restored = load({getItem:key => storage.get(key)}, START);
  const savedRun = Event.festival(restored,START + 60_000);
  assert.deepEqual(savedRun,run);
  assert.equal(Event.claim(restored,savedRun,0),true);
  assert.equal(Event.claim(restored,savedRun,0),false);
  assert.equal(restored.coins,55);
  const next = Event.festival(restored,START + Event.PERIOD);
  assert.equal(next.started,false);
  assert.equal(next.board[7].lock,true);
  assert.equal(Event.claimPrevious(restored,next),2);
  assert.equal(Event.claimPrevious(restored,next),0);
  assert.equal(restored.coins,130);
  assert.equal(restored.gems,13);
});

test('generation handles full boards and frozen pieces cannot be removed', () => {
  const run = Event.festival(fresh(START),START);
  run.started = true;
  assert.equal(Event.discard(run,7),false);
  assert.equal(Event.discard(run,0),false);
  assert.equal(Event.generate(run),5);
  assert.equal(Event.discard(run,5),true);
  assert.equal(Event.generate(run),5);
  while (run.board.includes(null)) Event.generate(run);
  assert.equal(Event.generate(run),-1);
});
