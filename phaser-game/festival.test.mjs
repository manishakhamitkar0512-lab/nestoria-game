import assert from 'node:assert/strict';
import test from 'node:test';
import { fresh, load, move, persist } from './estate.mjs';
import * as Event from './festival.mjs';

const START = Date.parse('2026-12-10T00:00:00+05:30');

test('every second day rotates the full theme and returns to the first after three editions', () => {
  assert.equal(Event.PERIOD, 2 * 86400000);
  const names = [0,1,2,3].map(index => Event.rotation(START + index * Event.PERIOD).theme.host);
  assert.deepEqual(names,['Pip','Tavi','Nori','Pip']);
  assert.equal(Event.rotation(START + Event.PERIOD - 1).theme.host,'Pip');
  assert.equal(Event.rotation(START).until, START + Event.PERIOD);
});

test('main-board merges earn collectible energy and event merges spend only that energy', () => {
  const estate = fresh(START);
  const run = Event.festival(estate,START);
  assert.equal(Event.move(estate,run,1,2),null);
  run.started = true;
  const initial = structuredClone(run.board);
  assert.equal(Event.move(estate,run,1,2),'needs-energy');
  assert.deepEqual(run.board,initial);
  assert.equal(move(estate,22,23,START),'merge');
  assert.equal(move(estate,23,24,START),'merge');
  assert.equal(move(estate,24,15,START),'move');
  assert.equal(estate.eventEnergyPending,2);
  assert.equal(Event.move(estate,run,1,2),'needs-energy');
  assert.equal(Event.collectEnergy(estate),2);
  assert.equal(Event.collectEnergy(estate),0);
  assert.equal(Event.move(estate,run,1,2),'merge');
  assert.equal(Event.move(estate,run,3,4),'merge');
  assert.equal(Event.move(estate,run,8,7),'needs-energy');
  assert.equal(Event.move(estate,run,8,6),'move');
  assert.equal(Event.move(estate,run,8,7),null);
  assert.equal(Event.move(estate,run,4,0),null);
  assert.equal(estate.eventEnergy,0);
  assert.equal(estate.energy,100);
  assert.equal(estate.event,null);
  assert.equal(estate.merges,2);
  const storage = new Map();
  persist({setItem:(key,value) => storage.set(key,value)}, estate);
  const restored = load({getItem:key => storage.get(key)}, START);
  const savedRun = Event.festival(restored,START + 60_000);
  assert.deepEqual(savedRun,run);
  assert.equal(restored.eventEnergy,0);
  assert.equal(restored.eventEnergyPending,0);
  const slot = savedRun.board.indexOf(null);
  assert.equal(Event.claim(savedRun,0),true);
  assert.deepEqual(savedRun.board[slot],{level:0,lock:false});
  assert.equal(Event.claim(savedRun,0),false);
  assert.equal(Event.claim(savedRun,0,true),false);
  assert.equal(Event.claim(savedRun,0,true,true),true);
  const next = Event.festival(restored,START + Event.PERIOD);
  assert.equal(next.started,false);
  assert.equal(next.board[7].lock,true);
  const nextSlot = next.board.indexOf(null);
  assert.equal(Event.claimPrevious(next),1);
  assert.deepEqual(next.board[nextSlot],{level:1,lock:false});
  assert.equal(Event.claimPrevious(next),0);
  assert.equal(restored.coins,25);
  assert.equal(restored.gems,10);
  assert.deepEqual(restored.packs,{});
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
  run.found[0] = true;
  assert.equal(Event.claim(run,0),false);
  assert.equal(run.claimed[0],false);
  assert.equal(Event.discard(run,5),true);
  assert.equal(Event.claim(run,0),true);
});

 test('legacy five-day event migrates without losing unclaimed rewards', () => {
  const estate = fresh(START);
  const old = Event.festival(estate,START);
  delete old.period;
  old.found[0] = true;
  const next = Event.festival(estate,START);
  assert.notEqual(next,old);
  assert.deepEqual(next.credits,[0]);
  assert.equal(Event.festival(estate,START),next);
});
