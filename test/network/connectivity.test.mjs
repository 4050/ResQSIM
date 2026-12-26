import test from 'node:test';
import assert from 'node:assert/strict';
import turn from '../../netlify/functions/turn.mjs';
import '../../web/connectivity.js';

test('selected pair wins, remote relay and missing stats are distinguished', async () => {
  const stats = new Map([
    ['transport',{type:'transport',selectedCandidatePairId:'pair'}],
    ['pair',{type:'candidate-pair',localCandidateId:'a',remoteCandidateId:'b',currentRoundTripTime:.037}],
    ['a',{candidateType:'host'}],['b',{candidateType:'relay'}],
  ]);
  const pc = {getStats:async()=>stats};
  assert.equal(await resqRoute(pc),'TURN · 37 ms');
  stats.get('b').candidateType='srflx';
  assert.equal(await resqRoute(pc),'Direct · 37 ms');
  stats.delete('a');
  assert.equal(await resqRoute(pc),'37 ms');
  stats.clear();
  assert.equal(await resqRoute(pc),'');
});

test('old clients cannot request credentials even with a valid enrollment code', async t => {
  const code = 'test-device-enrollment-code';
  const provider = t.mock.method(globalThis, 'fetch', async () => Response.json({}));
  Object.assign(process.env, {TURN_KEY_ID:'test', TURN_KEY_API_TOKEN:'server-only', RESQSIM_RELAY_CODE:code});
  for (const value of [code, 'wrong']) {
    const response = await turn(new Request('https://example.org/', {
      method:'POST', headers:{authorization:'Bearer ' + value},
    }));
    assert.equal(response.status, 503);
    assert.equal(response.headers.get('cache-control'), 'private, no-store');
    assert.deepEqual(await response.json(), {});
  }
  assert.equal(provider.mock.callCount(), 0);
});

test('direct mode exposes no relay setup or credential loader', () => {
  assert.equal(globalThis.resqRelaySetup, undefined);
  assert.equal(globalThis.resqCheckTurn, undefined);
  assert.equal(globalThis.resqIce, undefined);
});
