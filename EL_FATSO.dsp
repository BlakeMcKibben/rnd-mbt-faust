// =============================================================================
// EL_FATSO.dsp
// Empirical Labs FATSO — Faust DSP Emulation
//
// Full Analog Tape Simulator and Optimizer with Knee Compressor
// Emulates the complete FATSO signal chain:
//   Input Trim → Soft Clip → Warmth (Dynamic HF Sat) → Tranny →
//   Knee Compressor (Track / Eleven / Bus / Spank) → Output Trim
//
// Reference: https://www.empiricallabs.com/fatso/
// =============================================================================

declare name        "EL_FATSO";
declare description "Empirical Labs FATSO - Full Analog Tape Simulator and Optimizer - Faust Emulation";
declare version     "1.0";
declare author      "Blake McKibben";
declare license     "MIT";

import("stdfaust.lib");

// =============================================================================
// UI PARAMETER GROUPS
// =============================================================================

inputG(x) = hgroup("[0] Input", x);
warmG(x)  = hgroup("[1] Warmth", x);
tranG(x)  = hgroup("[2] Tranny", x);
compG(x)  = hgroup("[3] Compressor", x);
outG(x)   = hgroup("[4] Output", x);

// =============================================================================
// UI CONTROLS
// =============================================================================

// --- Input Section ---
in_trim = inputG(vslider("[0] Trim [unit:dB]", 0, -12, 12, 0.1))                   : si.smoo;

// --- Warmth Section (Dynamic HF Saturation) ---
warm_amt = warmG(vslider("[0] Amount", 0, 0, 10, 0.1))                              : si.smoo;

// --- Tranny Section (Transformer / Tape Head) ---
tr_on = tranG(checkbox("[0] Tranny In"));

// --- Compressor Section ---
comp_type = compG(nentry("[0] Type [style:menu{'Off':0;'Track':1;'Eleven':2;'Bus':3;'Spank':4}]", 0, 0, 4, 1));
comp_gain = compG(vslider("[1] Gain [unit:dB]", 0, 0, 20, 0.1))                     : si.smoo;

// --- Output Section ---
out_trim = outG(vslider("[0] Trim [unit:dB]", 0, -12, 12, 0.1))                     : si.smoo;
byp_all  = outG(checkbox("[1] Bypass All"));


// =============================================================================
// INPUT SECTION
// =============================================================================
// ±12 dB input trim — drives level into all downstream sections

input_sec = par(i, 2, *(ba.db2linear(in_trim)));


// =============================================================================
// SOFT CLIP — BROADBAND TAPE SATURATION
// =============================================================================
// Always-on analog saturation circuit (active except in full bypass).
// Gently rounds peaks and transients, increasing apparent loudness
// without increasing peak level. Smooth clipping up to 20% THD when
// driven hard. Modeled after broadband tape saturation with subtle
// even-harmonic content from tape bias asymmetry.

soft_clip_sec = par(i, 2, tape_sat)
with {
    tape_sat(x) = odd + even
    with {
        drive = 0.4;
        odd   = ma.tanh(x * drive) / drive;
        even  = 0.05 * x * abs(x) / (1.0 + 0.5 * x * x);
    };
};


// =============================================================================
// WARMTH — DYNAMIC HF SATURATION
// =============================================================================
// Simulates the high-frequency softening characteristic of analog tape.
// A fast-acting dynamic processor that attenuates overly bright signals
// and transients. Nearly instant attack (<0.1 ms), fast release (~5 ms).
// As amount increases (0–10), the detection frequency lowers and
// threshold drops, progressively grabbing more HF content.

warmth_sec = ba.bypass2(warm_amt < 0.05, par(i, 2, warmth_ch))
with {
    amt = warm_amt / 10.0;

    det_freq = 18000.0 - amt * 14000.0;

    thresh = ba.db2linear(-2.0 - amt * 16.0);

    att_c = ba.tau2pole(0.0001);
    rel_c = ba.tau2pole(0.005);

    env_follow = (env_step ~ _)
    with {
        env_step(prev, inp) = select2(inp > prev,
            prev * rel_c,
            inp + att_c * (prev - inp)
        );
    };

    gr(level) = select2(level > thresh, 1.0, thresh / max(level, 1e-30));

    warmth_ch = _ <: (_, (fi.highpass(2, det_freq) : abs : env_follow : gr)) : *;
};


// =============================================================================
// TRANNY — TRANSFORMER & TAPE HEAD EMULATION
// =============================================================================
// Emulates iron-core transformer characteristics of classic devices
// (Neve, API, etc.) combined with tape head frequency response:
//   - Even harmonic generation from asymmetric iron core
//   - LF enhancement and sub-bass resonance (~55 Hz)
//   - Midrange presence boost (~2.5 kHz)
//   - Natural HF rolloff (transformer bandwidth limiting)
//   - Adds harmonic content to bass frequencies below 150 Hz

tranny_sec = ba.bypass2(1 - tr_on, par(i, 2, tranny_ch))
with {
    xfmr(x) = odd + even
    with {
        odd  = ma.tanh(x);
        even = 0.18 * x * abs(x) / (1.0 + x * x);
    };

    drive = 1.8;
    wet = 0.6;

    tranny_ch(x) = x * (1.0 - wet) + wet * xfmr(x * drive) / drive
                 : xfmr_resp : fi.dcblocker
    with {
        xfmr_resp = fi.lowshelf(2, 2.5, 200)
                  : fi.peak_eq(3.0, 55, 35)
                  : fi.peak_eq(1.5, 2500, 1500)
                  : fi.lowpass(1, 18000);
    };
};


// =============================================================================
// COMPRESSOR — KNEE COMPRESSOR SECTION
// =============================================================================
// Four compression types with fixed attack/release timing:
//   TRACK  — Fast grab for tracking, 4:1 ratio (~1 ms att / 100 ms rel)
//   ELEVEN — 1176 emulation at 20:1, slow attack, fast release
//   BUS    — Mix bus glue, 2:1 ratio (~10 ms att / 300 ms rel)
//   SPANK  — Hard limiter (~0.04 ms att / 200 ms rel, 100:1)
//
// Threshold is fixed; compression amount is driven by input level.
// Stereo-linked side-chain. Soft-knee characteristic.

comp_sec = ba.bypass2(comp_type < 0.5, comp_impl)
with {
    thresh_db = -10.0;
    makeup = ba.db2linear(comp_gain);

    is_track  = (comp_type > 0.5) * (comp_type < 1.5);
    is_eleven = (comp_type > 1.5) * (comp_type < 2.5);
    is_bus    = (comp_type > 2.5) * (comp_type < 3.5);
    is_spank  = (comp_type > 3.5);

    att_s  = is_track * 0.001  + is_eleven * 0.050  + is_bus * 0.010 + is_spank * 0.00004;
    rel_s  = is_track * 0.100  + is_eleven * 0.050  + is_bus * 0.300 + is_spank * 0.200;
    ratio  = max(1.0, is_track * 4.0 + is_eleven * 20.0 + is_bus * 2.0 + is_spank * 100.0);
    knee_w = max(0.1, is_track * 6.0 + is_eleven * 10.0 + is_bus * 8.0 + is_spank * 2.0);

    slope = 1.0 - 1.0 / ratio;

    att_coeff = ba.tau2pole(att_s);
    rel_coeff = ba.tau2pole(rel_s);

    peak_follow = (peak_env ~ _)
    with {
        peak_env(prev, inp) = select2(inp > prev,
            prev * rel_coeff,
            inp + att_coeff * (prev - inp)
        );
    };

    knee_gc(db) = 0.0 - raw_gr
    with {
        over = db - thresh_db;
        raw_gr = select2(over > knee_w * 0.5,
            select2(over > knee_w * (-0.5),
                0.0,
                slope * (over + knee_w * 0.5) * (over + knee_w * 0.5) / (2.0 * knee_w)
            ),
            slope * over
        );
    };

    gc = (_, 1e-30 : max) : ba.linear2db : knee_gc : ba.db2linear;

    sc = par(i, 2, abs) : max : peak_follow : gc;

    apply_ch = * : *(makeup);

    comp_impl = _,_ <: (_, _, sc)
              : route(3, 4, (1,1), (3,2), (2,3), (3,4))
              : (apply_ch, apply_ch);
};


// =============================================================================
// OUTPUT SECTION
// =============================================================================

output_sec = par(i, 2, *(ba.db2linear(out_trim)));


// =============================================================================
// MAIN PROCESS
// =============================================================================

chain = input_sec : soft_clip_sec : warmth_sec : tranny_sec : comp_sec : output_sec;

process = ba.bypass2(byp_all, chain);
