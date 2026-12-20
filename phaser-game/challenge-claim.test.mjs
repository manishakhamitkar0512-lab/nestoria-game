import test from 'node:test';
import assert from 'node:assert/strict';
import {fresh,tick,claimGoal,DAY} from './estate.mjs';
test('expired daily challenge cannot be claimed from a stale screen',()=>{
 const at=Date.UTC(2026,11,20);
 const state=fresh(at);
 tick(state,at);
 state.goalCounts.Daily=10;
 const gems=state.gems;
 assert.equal(claimGoal(state,'Daily',at+DAY),false);
 assert.equal(state.gems,gems);
 assert.equal(state.goalCounts.Daily,0);
});
test('valid challenge reward is granted once and unknown names are rejected',()=>{
 const at=Date.UTC(2026,11,20);
 const state=fresh(at);
 tick(state,at);
 state.goalCounts.Daily=10;
 const gems=state.gems;
 assert.equal(claimGoal(state,'Daily',at),true);
 assert.equal(claimGoal(state,'Daily',at),false);
 assert.equal(claimGoal(state,'constructor',at),false);
 assert.equal(state.gems,gems+3);
});
