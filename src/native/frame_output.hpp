#pragma once

#include <array>
#include <cstdint>
#include <iosfwd>
#include <span>
#include <vector>

// Native frame output. The Native game hands one FrameOutput per frame to a
// FrameSink: the play path passes the raster and PCM to the display and audio
// libraries, and the headless path writes the same values to a TraceWriter.
// Nothing here depends on the emulated board.
namespace mappy::native {

inline constexpr int raster_width = 288;   // unrotated, row-major, top to bottom
inline constexpr int raster_height = 224;
inline constexpr int raster_pixels = raster_width * raster_height;

// PCM is the 15XX stream before mixing: one value per internal step at
// 192,000 Hz, the sum over voices of waveform (-8..7) x volume, which is the
// MAME master's sample x 1,024.
inline constexpr std::uint32_t sample_rate = 192'000;
inline constexpr int samples_per_frame = 3'168;

// Virtual clock of 1,536,000 ticks per second, on the timeline of the MAME
// master: tick 0 is the start of a VBlank, VBlank f is at 25,344 (f + 1), and
// the PCM of frame f runs from VBlank f - 1 up to VBlank f.
inline constexpr std::uint64_t clocks_per_frame = 25'344;
inline constexpr std::uint64_t clocks_per_sample = clocks_per_frame / samples_per_frame;  // 8

constexpr std::uint64_t vblank_tick(std::uint64_t frame) { return clocks_per_frame * (frame + 1); }
constexpr std::uint64_t audio_tick(std::uint64_t frame) { return clocks_per_frame * frame; }

struct FrameOutput {
    std::uint64_t frame;        // counted from cold boot
    std::uint64_t raster_tick;  // tick at which the raster was captured
    std::uint64_t audio_tick;   // tick of PCM sample 0
    std::span<const std::uint32_t, raster_pixels> raster;  // 0xAARRGGBB
    std::span<const std::int16_t, samples_per_frame> pcm;
};

class FrameSink {
public:
    virtual ~FrameSink() = default;
    virtual void present(const FrameOutput& output) = 0;
};

// Binary trace for the comparator (MPNF version 2, the MAME master's format),
// little-endian on every host. Each frame is a 40-byte header (magic "MPNF",
// u32 version, u64 frame, u64 raster tick, u64 audio tick, u32 sample rate,
// u32 samples in the frame) followed by the raster and the PCM, with no stream
// header.
inline constexpr std::array<char, 4> trace_magic{'M', 'P', 'N', 'F'};
inline constexpr std::uint32_t trace_version = 2;
inline constexpr std::size_t trace_header_bytes = 40;
inline constexpr std::size_t trace_frame_bytes =
    trace_header_bytes + raster_pixels * 4 + samples_per_frame * 2;

class TraceWriter final : public FrameSink {
public:
    explicit TraceWriter(std::ostream& out);
    void present(const FrameOutput& output) override;
    void finish();  // Flush; throws if any write failed.

private:
    std::ostream& out_;
    std::vector<std::uint8_t> buffer_;
};

// A source whose frame f starts `lead` ticks after VBlank f - 1, as the
// emulated board does (it powers on at line 0, 40 lines after the start of
// VBlank), hands each frame's steps to push(), which returns the steps of the
// shared window: the last `lead` ticks of the previous frame, then the start
// of this one. Steps before power-on are zero.
class PcmAligner {
public:
    explicit PcmAligner(std::uint64_t lead);
    std::span<const std::int16_t, samples_per_frame> push(
        std::span<const std::int16_t, samples_per_frame> steps);

private:
    std::size_t carry_;
    std::array<std::int16_t, samples_per_frame> window_{};
    std::array<std::int16_t, samples_per_frame> previous_{};
};

} // namespace mappy::native
