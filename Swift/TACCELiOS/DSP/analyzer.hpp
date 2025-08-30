#pragma once
#include <cmath>
#include <algorithm>

namespace dspcore {

struct Features {
    double rms = 0.0;
    double envelope = 0.0;
    double zcr = 0.0;
    double periodicity = 0.0;
    bool voiced = false;
    bool syllableOnset = false;
};

struct Config {
    double bandLoHz = 300.0;
    double bandHiHz = 3000.0;
    double envAttackMs = 8.0;
    double envReleaseMs = 80.0;
    double periodicityThr = 0.35;
    double onsetHighFactor = 2.2;  // high gate = baseline * factor
    double onsetLowFactor = 1.3;   // low gate = baseline * factor
    double refractoryMs = 120.0;   // ms
};

class OnePoleTau {
public:
    void setup(double sr, double tauSec) {
        sr_ = sr; tau_ = std::max(1e-6, tauSec);
        double dt = 1.0 / sr_;
        alpha_ = dt / (tau_ + dt);
    }
    inline float process(float x) {
        y_ += static_cast<float>(alpha_) * (x - y_);
        return y_;
    }
    void reset(float v = 0.0f) { y_ = v; }
private:
    double sr_ = 48000.0;
    double tau_ = 0.01;
    double alpha_ = 0.1;
    float y_ = 0.0f;
};

class EnvelopeAR {
public:
    void setup(double sr, double attackMs, double releaseMs) {
        double aTau = std::max(0.0005, attackMs / 1000.0);
        double rTau = std::max(0.001,  releaseMs / 1000.0);
        double dt = 1.0 / sr;
        aAlpha_ = dt / (aTau + dt);
        rAlpha_ = dt / (rTau + dt);
    }
    inline float process(float x) {
        float in = std::fabs(x);
        float alpha = (in > y_) ? static_cast<float>(aAlpha_) : static_cast<float>(rAlpha_);
        y_ += alpha * (in - y_);
        return y_;
    }
    void reset(float v = 0.0f) { y_ = v; }
private:
    double aAlpha_ = 0.2;
    double rAlpha_ = 0.05;
    float y_ = 0.0f;
};

class Biquad {
public:
    void setupBandpass(double sr, double f0, double q) {
        // RBJ bandpass (constant skirt gain, peak gain = Q)
        double w0 = 2.0 * M_PI * (f0 / sr);
        double alpha = std::sin(w0) / (2.0 * q);
        double cosw0 = std::cos(w0);
        double b0 =   q * alpha;
        double b1 =   0.0;
        double b2 =  -q * alpha;
        double a0 =   1 + alpha;
        double a1 =  -2 * cosw0;
        double a2 =   1 - alpha;
        b0_ = b0 / a0; b1_ = b1 / a0; b2_ = b2 / a0; a1_ = a1 / a0; a2_ = a2 / a0;
    }
    inline float process(float x) {
        double y = b0_*x + b1_*x1_ + b2_*x2_ - a1_*y1_ - a2_*y2_;
        x2_ = x1_; x1_ = x; y2_ = y1_; y1_ = y;
        return static_cast<float>(y);
    }
    void reset() { x1_=x2_=y1_=y2_=0.0; }
private:
    double b0_=1, b1_=0, b2_=0, a1_=0, a2_=0;
    double x1_=0, x2_=0, y1_=0, y2_=0;
};

class Analyzer {
public:
    explicit Analyzer(double sr) : sr_(sr) {
        setConfig(cfg_);
    }

    void setConfig(const Config& c) {
        cfg_ = c;
        // Bandpass center/Q from lo/hi (approx)
        double center = std::sqrt(cfg_.bandLoHz * cfg_.bandHiHz);
        double bw = cfg_.bandHiHz - cfg_.bandLoHz;
        double q = (center > 0 && bw > 0) ? (center / bw) : 1.0; // rough
        bp_.setupBandpass(sr_, center, std::max(0.4, q));
        env_.setup(sr_, cfg_.envAttackMs, cfg_.envReleaseMs);
        baseline_.setup(sr_, 0.8); // ~0.8s baseline smoothing
        refractorySamples_ = static_cast<int>(cfg_.refractoryMs * 0.001 * sr_);
    }

    void reset() {
        env_.reset(0.0f);
        baseline_.reset(0.001f);
        bp_.reset();
        sampleCount_ = 0;
        lastOnsetSample_ = -1000000000;
        active_ = false;
        prevSign_ = 0.0f;
    }

    Features process(const float* x, int n) {
        Features f;
        if (!x || n <= 0) return f;

        long double acc2 = 0.0; // RMS
        int zc = 0;             // ZCR
        float prev = prevSign_;
        long double envSum = 0.0;

        for (int i = 0; i < n; ++i) {
            float xi = x[i];
            acc2 += static_cast<long double>(xi) * xi;
            if ((xi >= 0 && prev < 0) || (xi < 0 && prev >= 0)) zc++;
            prev = xi;
            // Bandpass then envelope
            float y = bp_.process(xi);
            float e = env_.process(y);
            envSum += e;
            // Update very-slow baseline
            baseline_.process(e);
        }
        prevSign_ = prev;
        f.rms = std::sqrt(static_cast<double>(acc2 / n));
        f.zcr = static_cast<double>(zc) / static_cast<double>(n);
        f.envelope = static_cast<double>(envSum / n);

        // Periodicity via normalized ACF peak in 70..400 Hz band
        int minLag = std::max(1, static_cast<int>(sr_ / 400.0));
        int maxLag = std::min(n - 1, static_cast<int>(sr_ / 70.0));
        if (maxLag > minLag + 4) {
            long double best = 0.0;
            // Precompute energy cumulative for sliding windows
            // For simplicity, recompute per lag (n is small)
            for (int lag = minLag; lag <= maxLag; ++lag) {
                int count = n - lag;
                const float* x0 = x;
                const float* x1 = x + lag;
                long double dot = 0.0, e0 = 0.0, e1 = 0.0;
                for (int i = 0; i < count; ++i) {
                    float a = x0[i];
                    float b = x1[i];
                    dot += static_cast<long double>(a) * b;
                    e0 += static_cast<long double>(a) * a;
                    e1 += static_cast<long double>(b) * b;
                }
                long double denom = std::sqrt(e0 * e1);
                if (denom > 1e-12L) {
                    long double r = dot / denom;
                    if (r > best) best = r;
                }
            }
            f.periodicity = static_cast<double>(best);
        } else {
            f.periodicity = 0.0;
        }

        // Voiced: periodic and above noise floor
        double base = std::max(0.001, static_cast<double>(baselineValue()));
        double hiGate = std::max(0.008, base * cfg_.onsetHighFactor);
        double loGate = std::max(0.006, base * cfg_.onsetLowFactor);
        bool voiced = (f.periodicity >= cfg_.periodicityThr) && (f.envelope > loGate);
        f.voiced = voiced;

        // Schmitt trigger for syllable onset with refractory
        int now = sampleCount_;
        bool overHigh = (f.envelope > hiGate) && voiced;
        f.syllableOnset = false;
        if (!active_) {
            if (overHigh && (now - lastOnsetSample_ > refractorySamples_)) {
                active_ = true;
                f.syllableOnset = true;
                lastOnsetSample_ = now;
            }
        } else {
            // drop active when below low or unvoiced
            if ((f.envelope < loGate) || !voiced) {
                active_ = false;
            }
        }

        sampleCount_ += n;
        return f;
    }

    float baselineValue() const { return baseline_.process(0.0f); /* returns last y */ }

private:
    double sr_ = 48000.0;
    Config cfg_{};
    Biquad bp_;
    EnvelopeAR env_;
    OnePoleTau baseline_;

    int sampleCount_ = 0;
    int lastOnsetSample_ = -1000000000;
    int refractorySamples_ = 4800;
    bool active_ = false;
    float prevSign_ = 0.0f;
};

} // namespace dspcore
