# RND MBT — Rupert Neve Designs Master Bus Transformer

Faust DSP emulation of the [Rupert Neve Designs MBT](https://rupertneve.com/products/master-bus-transformer) master bus processor.

## Signal Chain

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

## Requirements

- [Faust](https://faust.grame.fr/) ≥ 2.37

## Build

```bash
# Validate compilation
faust -o /dev/null RND_MBT.dsp

# Generate C++ class
faust -a minimal.cpp RND_MBT.dsp -o RND_MBT.cpp

# JACK standalone (Linux)
faust2jack RND_MBT.dsp

# Web Audio (browser)
faust2webaudio RND_MBT.dsp
```

## License

MIT
