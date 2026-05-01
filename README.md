# rnd-mbt-faust — Faust DSP Emulations

High-fidelity Faust emulations of professional audio hardware processors.

## Requirements

- [Faust](https://faust.grame.fr/) ≥ 2.37

---

## RND MBT — Rupert Neve Designs Master Bus Transformer

Faust DSP emulation of the [Rupert Neve Designs MBT](https://rupertneve.com/products/master-bus-transformer) master bus processor.

### Signal Chain

```
Input Trim → HPF → 2-Band Shelf EQ → Color Comp (Opto) → Stereo Width → Super Silk → Output Trim
```

### Sections

| Section | Description |
|---|---|
| **Input** | ±12 dB trim, switchable 1st-order HPF (15–100 Hz) |
| **Equalizer** | LF shelf (30–240 Hz, ±9 dB) + HF shelf (3k–24k Hz, ±9 dB) |
| **Color Comp** | Stereo-linked opto compressor — 2:1 / 5:1 ratio, SC HPF, parallel blend, makeup gain |
| **Width** | M/S stereo enhancement with side-channel HPF (50–800 Hz) and HF taper |
| **Super Silk** | Transformer saturation with Blue (low emphasis) / Red (high emphasis) voicing, harmonics drive, and Zener soft-clip |
| **Output** | ±12 dB trim, global bypass |

### Build

```bash
faust -o /dev/null RND_MBT.dsp
faust -a minimal.cpp RND_MBT.dsp -o RND_MBT.cpp
faust2jack RND_MBT.dsp
```

---

## EL FATSO — Empirical Labs Full Analog Tape Simulator and Optimizer

Faust DSP emulation of the [Empirical Labs FATSO EL7](https://www.empiricallabs.com/fatso/) tape simulator and compressor.

### Signal Chain

```
Input Trim → Soft Clip → Warmth (HF Sat) → Tranny → Knee Comp → Output Trim
```

### Sections

| Section | Description |
|---|---|
| **Input** | ±12 dB trim, drives level into all downstream sections |
| **Soft Clip** | Always-on broadband tape saturation — gently rounds peaks and transients |
| **Warmth** | Dynamic HF saturation (0–10), simulates analog tape high-frequency softening with sub-ms attack |
| **Tranny** | Switchable transformer & tape head emulation — LF harmonics, sub-bass resonance, midrange presence, HF rolloff |
| **Compressor** | Stereo-linked knee compressor — Track (4:1), Eleven/1176 (20:1), Bus (2:1), Spank (limiter) with fixed timing per type |
| **Output** | ±12 dB trim, global bypass |

### Build

```bash
faust -o /dev/null EL_FATSO.dsp
faust -a minimal.cpp EL_FATSO.dsp -o EL_FATSO.cpp
faust2jack EL_FATSO.dsp
```

---

## License

MIT
