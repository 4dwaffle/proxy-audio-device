#pragma once
#include <CoreAudio/CoreAudio.h>
#include <algorithm>
#include <cstring>

// Clear every buffer the HAL hands us before rendering. The HAL does not
// guarantee that an IOProc's output buffers contain silence, and a physical
// device may expose more output channels than the two we write. Without this,
// stale samples can leak to unused outputs or be replayed after an underrun.
inline void clearOutputBuffers(AudioBufferList *output) {
    if (!output) return;
    for (UInt32 b = 0; b < output->mNumberBuffers; ++b) {
        AudioBuffer &buffer = output->mBuffers[b];
        if (buffer.mData && buffer.mDataByteSize)
            std::memset(buffer.mData, 0, buffer.mDataByteSize);
    }
}

// Channels are numbered across buffers, not within each buffer. Only physical
// channels 1 and 2 receive system playback, including non-interleaved devices.
// The output buffers must be cleared first (see clearOutputBuffers).
inline void mixStereoToFirstPair(const float *input, UInt32 inputChannels,
                                 UInt32 inputFrames, AudioBufferList *output,
                                 float left, float right) {
    if (!input || !output) return;
    UInt32 channelBase = 0;
    for (UInt32 b = 0; b < output->mNumberBuffers; ++b) {
        auto &buffer = output->mBuffers[b];
        const UInt32 channels = buffer.mNumberChannels;
        if (channels && buffer.mData) {
            auto *samples = static_cast<float *>(buffer.mData);
            const UInt32 frames = std::min(inputFrames, buffer.mDataByteSize / UInt32(sizeof(float) * channels));
            for (UInt32 ch = 0; ch < channels; ++ch) {
                const UInt32 source = channelBase + ch;
                if (source >= std::min(inputChannels, 2u)) continue;
                const float gain = source == 0 ? left : right;
                for (UInt32 frame = 0; frame < frames; ++frame)
                    samples[frame * channels + ch] = input[frame * inputChannels + source] * gain;
            }
        }
        channelBase += channels;
    }
}
