#include "CoveMeter.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>

// The device callback is the only writer of filter state. The UI consumes
// peak levels via lock-free exchanges. No PCM buffers leave the callback.
struct CoveMeter {
    float b0[CoveBandCount], a1[CoveBandCount], a2[CoveBandCount];
    float z1[2][CoveBandCount], z2[2][CoveBandCount];
    _Atomic(float) peak[CoveBandCount];
};

CoveMeter *CoveMeterCreate(double sampleRate) {
    if (!isfinite(sampleRate) || sampleRate < 8000) return NULL;
    CoveMeter *m = calloc(1, sizeof(*m));
    if (!m) return NULL;
    // Constant-Q band-pass biquads, logarithmically spaced from bass to air.
    double high = fmin(12500, sampleRate * 0.43);
    for (int b = 0; b < CoveBandCount; b++) {
        double hz = 48 * pow(high / 48, (double)b / (CoveBandCount - 1));
        double w = 2 * M_PI * hz / sampleRate;
        double alpha = sin(w) / (2 * 1.65);
        m->b0[b] = alpha / (1 + alpha);
        m->a1[b] = -2 * cos(w) / (1 + alpha);
        m->a2[b] = (1 - alpha) / (1 + alpha);
        atomic_init(&m->peak[b], 0);
    }
    return m;
}

void CoveMeterFree(CoveMeter *m) { free(m); }

void CoveMeterProcess(CoveMeter *m, const float *samples, unsigned frames,
                      unsigned stride, unsigned channel) {
    if (!samples || !stride || channel > 1) return;
    float peak[CoveBandCount] = {0};
    for (unsigned i = 0; i < frames; i++) {
        float x = samples[i * stride];
        if (!isfinite(x) || fabsf(x) > 32) x = 0;
        for (int b = 0; b < CoveBandCount; b++) {
            float y = m->b0[b] * x + m->z1[channel][b];
            m->z1[channel][b] = m->z2[channel][b] - m->a1[b] * y;
            m->z2[channel][b] = -m->b0[b] * x - m->a2[b] * y;
            peak[b] = fmaxf(peak[b], fabsf(y));
        }
    }
    for (int b = 0; b < CoveBandCount; b++) {
        float prev = atomic_load_explicit(&m->peak[b], memory_order_relaxed);
        while (peak[b] > prev && !atomic_compare_exchange_weak_explicit(
            &m->peak[b], &prev, peak[b], memory_order_relaxed, memory_order_relaxed)) {}
    }
}

float CoveMeterTakePeak(CoveMeter *m, unsigned band) {
    if (band >= CoveBandCount) return 0;
    return atomic_exchange_explicit(&m->peak[band], 0, memory_order_relaxed);
}

OSStatus CoveMeterIO(AudioDeviceID device, const AudioTimeStamp *now,
                     const AudioBufferList *input, const AudioTimeStamp *inputTime,
                     AudioBufferList *output, const AudioTimeStamp *outputTime, void *context) {
    if (!context) return noErr;
    unsigned channel = 0;
    for (unsigned i = 0; i < input->mNumberBuffers && channel < 2; i++) {
        const AudioBuffer *buffer = &input->mBuffers[i];
        unsigned stride = buffer->mNumberChannels;
        if (!buffer->mData || !stride) continue;
        unsigned frames = buffer->mDataByteSize / sizeof(float) / stride;
        for (unsigned c = 0; c < stride && channel < 2; c++, channel++) {
            CoveMeterProcess(context, (const float *)buffer->mData + c, frames, stride, channel);
        }
    }
    return noErr;
}
