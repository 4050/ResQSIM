// Waveform shapes for the live demo on the landing page.
//
// Port of packages/resqsim_waveforms (sinusBeat lead II, plethPulse and the
// normal capnogram). Keep the constants in sync with the Dart package;
// test/web/landing.test.mjs compares them with values printed by it.
//
// TODO(clinician): the shapes are illustrative and await clinical review, as
// noted in the Dart package.

const gauss = (t, amp, center, width) => amp * Math.exp(-0.5 * ((t - center) / width) ** 2);

/** One sinus P-QRS-T complex in mV, `t` seconds into a cycle of `rr` seconds. */
export function sinusBeat(t, rr) {
  const qt = Math.sqrt(Math.min(2, Math.max(0.25, rr)));
  return (
    gauss(t, 0.15, 0.1, 0.025) +
    gauss(t, -0.12, 0.19, 0.01) +
    gauss(t, 1.05, 0.21, 0.011) +
    gauss(t, -0.25, 0.232, 0.011) +
    gauss(t, 0.3, 0.21 + 0.25 * qt, 0.045 * qt)
  );
}

/** Seconds from the start of a cycle to its R peak. */
export const rPeakTime = 0.21;

/** SpO2 pleth wave (about 0..1), `t` seconds after the R peak. */
export function plethPulse(t) {
  const s = t - 0.2;
  if (s < -0.2) return 0;
  return gauss(s, 1, 0.12, 0.07) + gauss(s, 0.35, 0.36, 0.08);
}

const smooth = (s) => 0.5 - 0.5 * Math.cos(Math.PI * Math.min(1, Math.max(0, s)));

/** CO2 as a share of EtCO2 (0..1) at `phase` of a breath that starts with expiration. */
export function capnoShape(phase) {
  const p = phase - Math.floor(phase);
  if (p >= 0.64) return 0;
  if (p >= 0.6) return 1 - smooth((p - 0.6) / 0.04);
  if (p < 0.06) return smooth(p / 0.06) * 0.9;
  return 0.9 + 0.1 * ((p - 0.06) / 0.54);
}

/**
 * Streaming source of the three demo traces. Rates apply from the next beat or
 * breath, so moving a slider never breaks the trace that is being drawn.
 */
export class PatientSignal {
  constructor({ hr, rr, etco2 }) {
    Object.assign(this, { hr, rr, etco2 });
    this.beat = 0;
    this.cycle = 60 / hr;
    this.sincePeak = [];
    this.breath = 0;
    this.breathRate = rr;
  }

  /** Advances by `dt` seconds and returns { ecg (mV), pleth (0..1), co2 (mmHg) }. */
  next(dt) {
    const before = this.beat;
    this.beat += dt;
    this.sincePeak = this.sincePeak.map((t) => t + dt).filter((t) => t < 1);
    if (before < rPeakTime && this.beat >= rPeakTime) this.sincePeak.push(this.beat - rPeakTime);
    if (this.beat >= this.cycle) {
      this.beat -= this.cycle;
      this.cycle = 60 / this.hr;
    }
    this.breath += (this.breathRate / 60) * dt;
    if (this.breath >= 1) {
      this.breath -= 1;
      this.breathRate = this.rr;
    }
    return {
      ecg: sinusBeat(this.beat, this.cycle),
      pleth: this.sincePeak.reduce((sum, t) => sum + plethPulse(t), 0),
      co2: capnoShape(this.breath) * this.etco2,
    };
  }
}
