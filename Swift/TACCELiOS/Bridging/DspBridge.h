#pragma once

#ifdef __cplusplus
extern "C" {
#endif

// C-callable wrappers around C++ DSP core.
// These are visible to Swift via the bridging header.

// Simple stateless utilities
double dsp_compute_rms(const float* data, int length);
float dsp_dot_product(const float* a, const float* b, int length);

// Streaming analyzer API (opaque handle)
typedef void* DSPHandle;

typedef struct DspFeatures {
    double rms;            // root-mean-square energy
    double envelope;       // smoothed envelope (mean over frame)
    double zcr;            // zero-crossing rate [0..1]
    double periodicity;    // normalized ACF peak strength [0..1]
    int voiced;            // 1 if voiced
    int syllableOnset;     // 1 if syllable onset detected in this frame
} DspFeatures;

typedef struct DspConfig {
    double bandpassLoHz;       // e.g., 300
    double bandpassHiHz;       // e.g., 3000
    double envAttackMs;        // e.g., 8
    double envReleaseMs;       // e.g., 80
    double periodicityThreshold; // e.g., 0.35
    double onsetHighFactor;    // e.g., 2.2
    double onsetLowFactor;     // e.g., 1.3
    double refractoryMs;       // e.g., 120
} DspConfig;

// Create/destroy analyzer
DSPHandle dsp_create_analyzer(double sampleRate);
void dsp_free_analyzer(DSPHandle h);

// Process a frame of mono float32 samples. Returns 0 on success.
int dsp_analyzer_process(DSPHandle h, const float* data, int length, DspFeatures* out);

// Configure analyzer
int dsp_analyzer_set_config(DSPHandle h, const DspConfig* cfg);
void dsp_analyzer_reset(DSPHandle h);

#ifdef __cplusplus
}
#endif
