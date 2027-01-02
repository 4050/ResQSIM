import assert from 'node:assert/strict';
import { existsSync, readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import test from 'node:test';

const root = new URL('../../', import.meta.url);
const site = new URL('web/about/', root);
const read = (path) => readFileSync(new URL(path, site), 'utf8');
const html = read('index.html');
const css = read('style.css');
const waves = await import(`data:text/javascript,${encodeURIComponent(read('waveforms.js'))}`);

const near = (actual, expected, what) =>
  assert.ok(Math.abs(actual - expected) < 1e-9, `${what}: ${actual} != ${expected}`);

test('shows the training label and the medical disclaimer', () => {
  assert.match(html, /SIMULATION · TRAINING ONLY/);
  assert.match(html, /Not a medical device/);
});

test('announces the App Store version without linking to it before release', () => {
  assert.match(html, /Coming to the App Store/);
  assert.doesNotMatch(html, /apps\.apple\.com|Download on the App Store/);
});

test('does not name equipment vendors', () => {
  assert.doesNotMatch(html, /corpuls|hamilton|skillqube/i);
});

test('loads only local files that exist', () => {
  const refs = [
    ...[...html.matchAll(/(?:src|href)="([^"#]+)"/g)].map((m) => m[1]),
    ...[...html.matchAll(/srcset="([^"]+)"/g)].flatMap((m) => m[1].split(',').map((s) => s.trim().split(' ')[0])),
    ...[...css.matchAll(/url\(([^)]+)\)/g)].map((m) => m[1]),
  ];
  assert.ok(refs.length > 8);
  for (const ref of refs) {
    assert.doesNotMatch(ref, /^(?:[a-z]+:|\/)/i, `${ref} must be relative`);
    assert.ok(existsSync(new URL(ref, site)), `${ref} is missing`);
  }
});

test('section links and form labels point to existing elements', () => {
  const ids = new Set([...html.matchAll(/\sid="([^"]+)"/g)].map((m) => m[1]));
  for (const [, id] of html.matchAll(/(?:href="#|for=")([^"]+)"/g)) assert.ok(ids.has(id), id);
});

test('specifications match the limits in the simulator', () => {
  const dart = ['lib/engine/patient.dart', 'packages/resqsim_ventilation/lib/src/ventilator.dart']
    .map((path) => readFileSync(new URL(path, root), 'utf8'))
    .join('\n');
  const specs = [...html.matchAll(/data-spec="(\w+)">([\d.]+)–([\d.]+) /g)];
  assert.equal(specs.length, [...html.matchAll(/data-spec=/g)].length);
  assert.ok(specs.length >= 14);
  for (const [, name, min, max] of specs) {
    const limits = dart.match(new RegExp(`\\b${name}\\(min: ([\\d.]+), max: ([\\d.]+)`));
    assert.ok(limits, `${name} is not in the engine`);
    assert.deepEqual([Number(min), Number(max)], [Number(limits[1]), Number(limits[2])], name);
  }
});

test('every image has alt text and a reserved size', () => {
  for (const [tag] of html.matchAll(/<img[^>]*>/g)) {
    assert.match(tag, /\salt="/);
    assert.match(tag, /\swidth="\d+" height="\d+"/);
  }
});

test('the app service worker leaves the landing page alone', () => {
  const config = createRequire(import.meta.url)('../../workbox-config.cjs');
  const denied = (path) => config.navigateFallbackDenylist.some((rule) => rule.test(path));
  assert.ok(denied('/about') && denied('/about/') && denied('/about/index.html'));
  assert.ok(!denied('/') && !denied('/index.html') && !denied('/aboutness'));
});

// Expected values were printed by packages/resqsim_waveforms.
test('demo waveforms match the Dart package', () => {
  for (const [t, rr, v] of [
    [0.1, 0.8, 0.15000000000000036],
    [0.21, 0.8, 0.9999353830005322],
    [0.43, 0.8, 0.29879787883359366],
    [0.35, 0.4, 0.2449964536080038],
    [0.7, 1.5, 0.001152637746105457],
  ]) near(waves.sinusBeat(t, rr), v, `sinusBeat(${t}, ${rr})`);
  for (const [t, v] of [
    [0, 0.00002897783544274306],
    [0.1, 0.007163387625524949],
    [0.32, 1.0038881487883848],
    [0.45, 0.3142593242143754],
    [0.56, 0.3528016380348485],
  ]) near(waves.plethPulse(t), v, `plethPulse(${t})`);
  for (const [p, v] of [
    [0.03, 0.45],
    [0.06, 0.9],
    [0.3, 0.9444444444444444],
    [0.59, 0.9981481481481481],
    [0.62, 0.5],
    [0.8, 0],
    [1.3, 0.9444444444444444],
  ]) near(waves.capnoShape(p), v, `capnoShape(${p})`);
});

test('demo signal follows the heart rate, respiratory rate and EtCO2', () => {
  const signal = new waves.PatientSignal({ hr: 60, rr: 12, etco2: 38 });
  const count = () => {
    let beats = 0;
    let breaths = 0;
    let peak = 0;
    let ecg = 0;
    let co2 = 0;
    for (let i = 0; i < 250 * 60; i++) {
      const s = signal.next(1 / 250);
      if (ecg < 0.6 && s.ecg >= 0.6) beats++;
      if (co2 < 5 && s.co2 >= 5) breaths++;
      peak = Math.max(peak, s.co2);
      ({ ecg, co2 } = s);
    }
    return { beats, breaths, peak };
  };
  const calm = count();
  assert.ok(Math.abs(calm.beats - 60) <= 1, `${calm.beats} beats`);
  assert.ok(Math.abs(calm.breaths - 12) <= 1, `${calm.breaths} breaths`);
  near(calm.peak, 38, 'EtCO2');

  Object.assign(signal, { hr: 150, rr: 30, etco2: 20 });
  for (let i = 0; i < 250 * 6; i++) signal.next(1 / 250); // finish the slow breath
  const fast = count();
  assert.ok(Math.abs(fast.beats - 150) <= 2, `${fast.beats} beats`);
  assert.ok(Math.abs(fast.breaths - 30) <= 1, `${fast.breaths} breaths`);
  near(fast.peak, 20, 'EtCO2');
});
