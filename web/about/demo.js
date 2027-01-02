// Live monitor in the hero: three sweeping traces driven by three sliders.
import { PatientSignal } from './waveforms.js';

const SWEEP_SECONDS = 6;
const STEP = 1 / 250;
const GAP = 0.04; // erased share of the sweep ahead of the pen

const traces = [
  { id: 'ecg', color: '#3ddc84', min: -0.45, max: 1.25 },
  { id: 'pleth', color: '#4fc3f7', min: -0.15, max: 1.25 },
  { id: 'co2', color: '#ffeb3b', min: -4, max: 62 },
];
const size = Math.round(SWEEP_SECONDS / STEP);
const canvases = traces.map((t) => document.getElementById(`trace-${t.id}`));
const samples = traces.map(() => new Float32Array(size));
let pen = 0;

const signal = new PatientSignal({ hr: 75, rr: 14, etco2: 38 });

function advance(count) {
  for (let i = 0; i < count; i++) {
    const s = signal.next(STEP);
    traces.forEach((t, k) => (samples[k][pen] = s[t.id]));
    pen = (pen + 1) % size;
  }
}

function draw(gap = GAP) {
  traces.forEach((t, k) => {
    const canvas = canvases[k];
    const { width: w, height: h } = canvas;
    const ctx = canvas.getContext('2d');
    ctx.clearRect(0, 0, w, h);
    ctx.strokeStyle = t.color;
    ctx.lineWidth = Math.max(1.5, devicePixelRatio * 1.75);
    ctx.lineJoin = 'round';
    ctx.beginPath();
    let down = false;
    for (let i = 0; i < size; i += 2) {
      if ((i - pen + size) % size < gap * size) {
        down = false;
        continue;
      }
      const x = (i / size) * w;
      const y = h - ((samples[k][i] - t.min) / (t.max - t.min)) * h;
      if (down) ctx.lineTo(x, y);
      else ctx.moveTo(x, y);
      down = true;
    }
    ctx.stroke();
  });
}

const still = matchMedia('(prefers-reduced-motion: reduce)');

function redrawStill() {
  // Without motion the sliders redraw a complete sweep at the new rates.
  pen = 0;
  advance(size * 2);
  draw(0);
}

for (const id of ['hr', 'rr', 'etco2']) {
  const input = document.getElementById(`set-${id}`);
  const apply = () => {
    signal[id] = Number(input.value);
    input.style.setProperty('--fill', `${((input.value - input.min) / (input.max - input.min)) * 100}%`);
    for (const out of document.querySelectorAll(`[data-value="${id}"]`)) out.textContent = input.value;
  };
  input.addEventListener('input', () => {
    apply();
    if (still.matches) redrawStill();
  });
  apply(); // the browser may have restored an earlier slider position
}

const resize = new ResizeObserver(() => {
  for (const c of canvases) {
    c.width = Math.round(c.clientWidth * devicePixelRatio);
    c.height = Math.round(c.clientHeight * devicePixelRatio);
  }
  draw(still.matches ? 0 : GAP);
});
canvases.forEach((c) => resize.observe(c));

let visible = true;
const onScreen = new IntersectionObserver(([entry]) => (visible = entry.isIntersecting));
onScreen.observe(document.getElementById('monitor'));


let last;
let owed = 0;
function frame(now) {
  // A hidden tab or a long stall must not fast-forward the patient.
  const dt = Math.min(0.1, (now - (last ?? now)) / 1000);
  last = now;
  if (visible && !still.matches) {
    owed += dt;
    const count = Math.floor(owed / STEP);
    owed -= count * STEP;
    advance(count);
    draw();
  }
  requestAnimationFrame(frame);
}
redrawStill();
requestAnimationFrame(frame);
