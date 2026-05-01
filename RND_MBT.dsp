// =============================================================================
// RND_MBT.dsp
// Rupert Neve Designs Master Bus Transformer - Faust DSP Emulation
//
// Emulates the complete MBT signal chain:
//   Input Trim + HPF -> 2-Band Shelf EQ -> Color Comp (Opto) ->
//   Stereo Width -> Super Silk (Transformer Saturation) -> Output Trim
//
// Reference: https://rupertneve.com/products/master-bus-transformer
// =============================================================================

declare name        "RND_MBT";
declare description "Rupert Neve Designs Master Bus Transformer - Faust Emulation";
declare version     "1.0";
declare author      "Blake McKibben";
declare license     "MIT";

import("stdfaust.lib");

// =============================================================================
// UI PARAMETER GROUPS
// =============================================================================

inputG(x) = hgroup("[0] Input", x);
eqG(x)    = hgroup("[1] Equalizer", x);
compG(x)  = hgroup("[2] Color Comp", x);
widthG(x) = hgroup("[3] Width", x);
silkG(x)  = hgroup("[4] Super Silk", x);
outG(x)   = hgroup("[5] Output", x);

// =============================================================================
// UI CONTROLS
// =============================================================================

// --- Input Section ---
in_trim   = inputG(vslider("[0] Trim [unit:dB]", 0, -12, 12, 0.1))                    : si.smoo;
in_hpf_fc = inputG(vslider("[1] HPF Freq [unit:Hz] [scale:log]", 30, 15, 100, 1))     : si.smoo;
in_hpf_on = inputG(checkbox("[2] HPF In"));

// --- Equalizer Section ---
eq_lf    = eqG(vslider("[0] LF [unit:dB]", 0, -9, 9, 0.1))                           : si.smoo;
eq_lf_fc = eqG(vslider("[1] LF Freq [unit:Hz] [scale:log]", 100, 30, 240, 1))         : si.smoo;
eq_hf    = eqG(vslider("[2] HF [unit:dB]", 0, -9, 9, 0.1))                           : si.smoo;
eq_hf_fc = eqG(vslider("[3] HF Freq [unit:Hz] [scale:log]", 8000, 3000, 24000, 100))  : si.smoo;
eq_on    = eqG(checkbox("[4] EQ In"));

// --- Color Comp Section ---
cc_thresh = compG(vslider("[0] Threshold [unit:dBu]", 24, 0, 24, 0.1))                : si.smoo;
cc_sc_fc  = compG(vslider("[1] SC HPF [unit:Hz] [scale:log]", 20, 20, 350, 1))        : si.smoo;
cc_hi     = compG(checkbox("[2] Ratio HI (5:1)"));
cc_rel    = compG(vslider("[3] Release [unit:ms]", 300, 100, 1500, 10))                : si.smoo;
cc_blend  = compG(vslider("[4] Blend [unit:%]", 100, 0, 100, 1))                      : si.smoo;
cc_gain   = compG(vslider("[5] Gain [unit:dB]", 0, 0, 20, 0.1))                      : si.smoo;
cc_on     = compG(checkbox("[6] Comp In"));

// --- Width Section ---
wd_hpf = widthG(vslider("[0] HPF [unit:Hz] [scale:log]", 200, 50, 800, 1))            : si.smoo;
wd_amt = widthG(vslider("[1] Width", 0, 0, 100, 1))                                   : si.smoo;
wd_on  = widthG(checkbox("[2] Width In"));

// --- Super Silk Section ---
sk_blue  = silkG(vslider("[0] Blue", 0, 0, 100, 1))                                   : si.smoo;
sk_red   = silkG(vslider("[1] Red", 0, 0, 100, 1))                                    : si.smoo;
sk_harm  = silkG(vslider("[2] Harmonics", 0, 0, 100, 1))                               : si.smoo;
sk_zener = silkG(checkbox("[3] Zener Drive"));
sk_on    = silkG(checkbox("[4] Silk In"));

// --- Output Section ---
out_trim = outG(vslider("[0] Trim [unit:dB]", 0, -12, 12, 0.1))                       : si.smoo;
byp_all  = outG(checkbox("[1] Bypass All"));


// =============================================================================
// INPUT SECTION
// =============================================================================
// +/-12 dB input trim followed by optional 1st-order (6 dB/oct) HPF

input_sec = par(i, 2, *(ba.db2linear(in_trim)))
          : ba.bypass2(1 - in_hpf_on, par(i, 2, fi.highpass(1, in_hpf_fc)));


// =============================================================================
// EQUALIZER SECTION
// =============================================================================
// Gentle 2-band shelf EQ — LF shelf (30-240 Hz) and HF shelf (3k-24k Hz)
// Designed for minimal phase shift and musical interaction with other sections

eq_sec = ba.bypass2(1 - eq_on, par(i, 2, eq_ch))
with {
    eq_ch = fi.lowshelf(2, eq_lf, eq_lf_fc) : fi.highshelf(2, eq_hf, eq_hf_fc);
};


// =============================================================================
// COLOR COMP — OPTICAL COMPRESSOR SECTION
// =============================================================================
// Stereo-linked opto compressor with:
//   - Program-dependent attack (~20 ms opto cell response)
//   - Variable release (100 ms - 1.5 s)
//   - Selectable ratio: 2:1 (LO) or 5:1 (HI)
//   - Side-chain HPF (20-350 Hz)
//   - Parallel blend (0-100%)
//   - Class-A makeup gain (0-20 dB)

comp_sec = ba.bypass2(1 - cc_on, comp_impl)
with {
    // Map threshold from dBu to dBFS (assuming +24 dBu = 0 dBFS)
    thresh_db = cc_thresh - 24.0;

    // Compression ratio and slope
    ratio = select2(cc_hi, 2.0, 5.0);
    slope = 1.0 - 1.0 / ratio;

    // Opto-style envelope: slow attack, variable release
    att_coeff = ba.tau2pole(0.020);
    rel_coeff = ba.tau2pole(cc_rel / 1000.0);

    // Parallel blend and makeup gain
    blend  = cc_blend / 100.0;
    makeup = ba.db2linear(cc_gain);

    // Peak envelope follower with separate attack / release
    peak_follow = (peak_env ~ _)
    with {
        peak_env(prev, inp) = select2(inp > prev,
            prev * rel_coeff,
            inp + att_coeff * (prev - inp)
        );
    };

    // Gain computer — 1-in, 1-out chain returning linear gain < 1.0
    gc = (_, 1e-30 : max) : ba.linear2db : (_, thresh_db : -)
       : (_, 0 : max) : (_, (0 - slope) : *) : (_, 0 : min) : ba.db2linear;

    // Side chain: HPF -> rectify -> stereo link (max) -> envelope -> gain
    sc = par(i, 2, fi.highpass(1, cc_sc_fc) : abs) : max : peak_follow : gc;

    // Apply gain reduction to one channel: (signal, gr) -> output
    // output = signal * ((1-blend) + gr * makeup * blend)
    gr_factor = *(makeup * blend) : (_, (1.0 - blend) : +);
    apply_ch = (_, gr_factor) : *;

    // Full stereo compressor: 2-in -> 2-out
    // Split to direct path + side-chain, then route GR to both channels
    comp_impl = _,_ <: (_, _, sc)
              : route(3, 4, (1,1), (3,2), (2,3), (3,4))
              : (apply_ch, apply_ch);
};


// =============================================================================
// WIDTH SECTION
// =============================================================================
// M/S stereo width enhancement (additive only).
// HPF on the side signal keeps low frequencies centered.
// Gentle HF taper avoids overemphasizing harsh high frequencies.

width_sec = ba.bypass2(1 - wd_on, width_impl)
with {
    wn = wd_amt / 100.0;

    // M/S encode: L,R -> Mid, Side
    encode = _,_ <: (+, -) : par(i, 2, *(0.5));

    // Side channel processing: add filtered/scaled copy to original
    side_proc = _ <: (_, (fi.highpass(2, wd_hpf) : fi.lowpass(1, 14000) : *(wn * 2.0))) : +;

    // M/S decode: Mid, Side -> L, R
    decode = _,_ <: (+, -);

    width_impl = encode : (_, side_proc) : decode;
};


// =============================================================================
// SUPER SILK — TRANSFORMER SATURATION SECTION
// =============================================================================
// Models Neve bespoke transformer harmonic generation with:
//   - BLUE: accentuates harmonics in the low & low-mid frequencies
//   - RED:  accentuates harmonics in the upper-mid & high frequencies
//   - HARMONICS: controls overall transformer drive / saturation depth
//   - ZENER DRIVE: diode-based soft-clip for more aggressive tonality
//
// Architecture: Pre-emphasis (Blue/Red) -> Waveshaper -> De-emphasis ->
//               Transformer response -> DC blocker -> Zener -> Dry/Wet mix

silk_sec = ba.bypass2(1 - sk_on, par(i, 2, silk_ch))
with {
    blue = sk_blue / 100.0;
    red  = sk_red  / 100.0;
    harm = sk_harm / 100.0;

    // Transformer core waveshaper
    //   Odd harmonics:  symmetric soft limiting via tanh (3rd, 5th, 7th ...)
    //   Even harmonics: asymmetric component characteristic of Neve transformers
    //                   (2nd, 4th ...) bounded by x^2 / (1 + x^2)
    xfmr(x) = odd + even
    with {
        odd  = ma.tanh(x);
        even = 0.12 * x * abs(x) / (1.0 + x * x);
    };

    // Per-channel Silk processing
    silk_ch = _ <: (_, wet_path) : mixer
    with {
        // === Wet path ===
        wet_path = blue_pre : red_pre
                 : drive_sat
                 : blue_post : red_post
                 : xfmr_resp : fi.dcblocker
                 : zener;

        // Blue pre-emphasis: boost lows before the transformer
        blue_pre = fi.lowshelf(2, blue * 8.0, 180)
                 : fi.peak_eq(blue * 5.0, 100, 70);

        // Red pre-emphasis: boost highs before the transformer
        red_pre = fi.highshelf(2, red * 8.0, 5000)
                : fi.peak_eq(red * 5.0, 8000, 4000);

        // Transformer drive stage
        drive = 1.0 + harm * 3.0;
        drive_sat(x) = xfmr(x * drive) / drive;

        // Blue post de-emphasis: compensate LF boost
        blue_post = fi.lowshelf(2, blue * (-4.0), 180);

        // Red post de-emphasis: compensate HF boost
        red_post = fi.highshelf(2, red * (-4.0), 5000);

        // Transformer frequency characteristics:
        //   subtle LF resonance (~55 Hz) and natural HF rolloff
        xfmr_resp = fi.peak_eq(harm * 1.2, 55, 35)
                  : fi.lowpass(1, max(4000, 24000 - harm * 6000));

        // Zener Drive — diode soft-clip (sharper knee than transformer sat)
        zener(x) = select2(sk_zener, x,
            x / sqrt(1.0 + x * x * x * x)
        );

        // Dry/Wet mixer with slight level compensation at high harmonics
        mix_amt    = harm * 0.85 + 0.03;
        level_comp = 1.0 + harm * 0.3;
        mixer = (*(1.0 - mix_amt), *(mix_amt * level_comp)) : +;
    };
};


// =============================================================================
// OUTPUT SECTION
// =============================================================================

output_sec = par(i, 2, *(ba.db2linear(out_trim)));


// =============================================================================
// MAIN PROCESS
// =============================================================================

chain = input_sec : eq_sec : comp_sec : width_sec : silk_sec : output_sec;

process = ba.bypass2(byp_all, chain);
