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

test('authorization, credential filtering and local fallback', async t=>{
  const key = 'test-device-enrollment-code';
  const req = code=> new Request('https://example.org/',{method:'POST',headers:{authorization:'Bearer '+code}});
  delete process.env.TURN_KEY_ID;
  assert.equal((await turn(req(key))).status,503);
  Object.assign(process.env,{TURN_KEY_ID:'test',TURN_KEY_API_TOKEN:'server-only',RESQSIM_RELAY_CODE:key});
  assert.equal((await turn(req('wrong'))).status,403);
  const urls = ['turns:turn.cloudflare.com:443?transport=tcp','turn:turn.cloudflare.com:3478?transport=udp'];
  const provider = t.mock.method(globalThis,'fetch',async()=>Response.json({
    iceServers:[{urls:[...urls,'turn:other.invalid:3478'],username:'temporary',credential:'short-lived'}],
  }));
  const reply=await turn(req(key));
  assert.equal(reply.headers.get('cache-control'),'private, no-store');
  const json=await reply.json();
  assert.deepEqual(json.iceServers[0].urls,urls);
  assert.ok(!JSON.stringify(json).includes('server-only'));
  const pc={getConfiguration:()=>({iceServers:[{urls:'stun:direct'}]}),setConfiguration(c){this.config=c;}};
  Object.defineProperty(globalThis,'localStorage',{configurable:true,value:{getItem:()=>null}});
  assert.match(await resqIce(pc),/not configured/);
  globalThis.localStorage.getItem=()=>key;
  provider.mock.mockImplementation(async()=>Response.json(json));
  assert.match(await resqIce(pc),/loaded/);
  assert.equal(pc.config.iceServers.length,2);
  provider.mock.mockImplementation(async()=>{throw Error('offline');});
  assert.match(await resqIce(pc),/Direct only/);
});

test('setup verifies an actual relay candidate, not only credential issuance', async t => {
  let candidate = null;
  let closed = 0;
  globalThis.RTCPeerConnection = class {
    getConfiguration(){ return {iceServers:[{}]}; }
    createDataChannel(){}
    createOffer(){ return {}; }
    setLocalDescription(){ this.onicecandidate({candidate}); }
    close(){ closed++; }
  };
  t.mock.method(globalThis, 'resqIce', async ()=>'credentials received');
  assert.match(await resqCheckTurn(),/no TURN candidate/);
  candidate = {type:'relay'};
  assert.match(await resqCheckTurn(),/candidate available/);
  assert.equal(closed,2);
});
