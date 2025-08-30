#include "core.hpp"
#include <cmath>

namespace dspcore {

double compute_rms(const float* data, int length) {
    if (!data || length <= 0) return 0.0;
    long double acc = 0.0;
    for (int i = 0; i < length; ++i) {
        long double v = static_cast<long double>(data[i]);
        acc += v * v;
    }
    long double mean = acc / static_cast<long double>(length);
    return static_cast<double>(std::sqrt(mean));
}

float dot_product(const float* a, const float* b, int length) {
    if (!a || !b || length <= 0) return 0.0f;
    long double acc = 0.0;
    for (int i = 0; i < length; ++i) {
        acc += static_cast<long double>(a[i]) * static_cast<long double>(b[i]);
    }
    return static_cast<float>(acc);
}

}

