#pragma once
#include <cstddef>

namespace dspcore {

// Compute RMS value of a mono signal buffer.
double compute_rms(const float* data, int length);

// Simple dot product utility (e.g., correlation primitive)
float dot_product(const float* a, const float* b, int length);

}

