#include "StereoRouting.h"
#include <cassert>
#include <cstdio>

struct Buffers {
    UInt32 count;
    AudioBuffer buffers[4];
};

static AudioBufferList *list(Buffers &buffers) {
    return reinterpret_cast<AudioBufferList *>(&buffers);
}

static void fill(float *samples, UInt32 count, float value) {
    for (UInt32 i = 0; i < count; ++i) samples[i] = value;
}

int main() {
    const float input[] = {1, 2, 3, 4};

    // Four interleaved channels, pre-filled with garbage. Only channels 1-2
    // may be written; channels 3-4 must be cleared to silence.
    {
        float interleaved[8];
        fill(interleaved, 8, 9);
        Buffers a{1, {{4, sizeof(interleaved), interleaved}}};
        clearOutputBuffers(list(a));
        assert(interleaved[2] == 0 && interleaved[3] == 0);
        assert(interleaved[6] == 0 && interleaved[7] == 0);
        mixStereoToFirstPair(input, 2, 2, list(a), 0.5f, 0.25f);
        assert(interleaved[0] == 0.5f && interleaved[1] == 0.5f);
        assert(interleaved[4] == 1.5f && interleaved[5] == 1.0f);
        assert(interleaved[2] == 0 && interleaved[3] == 0);
        assert(interleaved[6] == 0 && interleaved[7] == 0);
    }

    // Four separate mono buffers: first pair gets audio, rest stay silent.
    {
        float mono[4][2];
        fill(&mono[0][0], 8, 9);
        Buffers b{4, {}};
        for (int i = 0; i < 4; ++i) b.buffers[i] = {1, sizeof(mono[i]), mono[i]};
        clearOutputBuffers(list(b));
        mixStereoToFirstPair(input, 2, 2, list(b), 0.5f, 0.25f);
        assert(mono[0][0] == 0.5f && mono[0][1] == 1.5f);
        assert(mono[1][0] == 0.5f && mono[1][1] == 1.0f);
        assert(mono[2][0] == 0 && mono[2][1] == 0);
        assert(mono[3][0] == 0 && mono[3][1] == 0);
    }

    // Stereo pairs: second pair is never touched.
    {
        float pair1[4], pair2[4];
        fill(pair1, 4, 9);
        fill(pair2, 4, 9);
        Buffers c{2, {{2, sizeof(pair1), pair1}, {2, sizeof(pair2), pair2}}};
        clearOutputBuffers(list(c));
        mixStereoToFirstPair(input, 2, 2, list(c), 1.0f, 1.0f);
        assert(pair1[0] == 1.0f && pair1[1] == 2.0f);
        assert(pair1[2] == 3.0f && pair1[3] == 4.0f);
        assert(pair2[0] == 0 && pair2[1] == 0 && pair2[2] == 0 && pair2[3] == 0);
    }

    // Zero gain is silence, not the original signal.
    {
        float pair1[4], pair2[4];
        fill(pair1, 4, 9);
        fill(pair2, 4, 9);
        Buffers c{2, {{2, sizeof(pair1), pair1}, {2, sizeof(pair2), pair2}}};
        clearOutputBuffers(list(c));
        mixStereoToFirstPair(input, 2, 2, list(c), 0, 0);
        assert(pair1[0] == 0 && pair1[1] == 0 && pair1[2] == 0 && pair1[3] == 0);
        assert(pair2[0] == 0 && pair2[1] == 0 && pair2[2] == 0 && pair2[3] == 0);
    }

    // Frame count is bounded by the destination buffer, not the input.
    {
        float pair1[2] = {9, 9};
        Buffers d{1, {{2, sizeof(pair1), pair1}}};
        clearOutputBuffers(list(d));
        mixStereoToFirstPair(input, 2, 2, list(d), 1.0f, 1.0f);
        assert(pair1[0] == 1.0f && pair1[1] == 2.0f);
    }

    // Clearing a buffer with no storage, and a zero-buffer list, must not crash.
    {
        Buffers e{1, {{2, 16, nullptr}}};
        clearOutputBuffers(list(e));
        Buffers empty{0, {}};
        clearOutputBuffers(list(empty));
    }

    puts("PASS: interleaved, mono buffers, stereo pairs, silent unused channels, zero gain, bounded frames");
    return 0;
}
