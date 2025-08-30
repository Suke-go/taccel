#import <Foundation/Foundation.h>
#import "DspBridge.h"

// Include C++ core
#include "core.hpp"
#include "analyzer.hpp"

double dsp_compute_rms(const float* data, int length) {
    if (!data || length <= 0) { return 0.0; }
    return dspcore::compute_rms(data, length);
}

float dsp_dot_product(const float* a, const float* b, int length) {
    if (!a || !b || length <= 0) { return 0.0f; }
    return dspcore::dot_product(a, b, length);
}

// Analyzer bridge
DSPHandle dsp_create_analyzer(double sampleRate) {
    if (sampleRate <= 0) return nullptr;
    return reinterpret_cast<DSPHandle>(new dspcore::Analyzer(sampleRate));
}

void dsp_free_analyzer(DSPHandle h) {
    if (!h) return;
    delete reinterpret_cast<dspcore::Analyzer*>(h);
}

int dsp_analyzer_process(DSPHandle h, const float* data, int length, DspFeatures* out) {
    if (!h || !data || length <= 0 || !out) return -1;
    auto* analyzer = reinterpret_cast<dspcore::Analyzer*>(h);
    dspcore::Features f = analyzer->process(data, length);
    out->rms = f.rms;
    out->envelope = f.envelope;
    out->zcr = f.zcr;
    out->periodicity = f.periodicity;
    out->voiced = f.voiced ? 1 : 0;
    out->syllableOnset = f.syllableOnset ? 1 : 0;
    return 0;
}

static inline dspcore::Config toCfg(const DspConfig& c) {
    dspcore::Config cfg;
    cfg.bandLoHz = c.bandpassLoHz;
    cfg.bandHiHz = c.bandpassHiHz;
    cfg.envAttackMs = c.envAttackMs;
    cfg.envReleaseMs = c.envReleaseMs;
    cfg.periodicityThr = c.periodicityThreshold;
    cfg.onsetHighFactor = c.onsetHighFactor;
    cfg.onsetLowFactor = c.onsetLowFactor;
    cfg.refractoryMs = c.refractoryMs;
    return cfg;
}

int dsp_analyzer_set_config(DSPHandle h, const DspConfig* cfg) {
    if (!h || !cfg) return -1;
    auto* analyzer = reinterpret_cast<dspcore::Analyzer*>(h);
    analyzer->setConfig(toCfg(*cfg));
    analyzer->reset();
    return 0;
}

void dsp_analyzer_reset(DSPHandle h) {
    if (!h) return;
    auto* analyzer = reinterpret_cast<dspcore::Analyzer*>(h);
    analyzer->reset();
}
