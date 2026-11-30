#pragma once

#include <array>
#include <cstdint>
#include <iosfwd>
#include <span>
#include <vector>

// Native frame output. The Native game hands one FrameOutput per frame to a
// FrameSink: the play path passes the raster and PCM to the display and audio
// libraries, and the headless path writes the same values to a TraceWriter.
// Nothing here depends on the Legacy board.
namespace mappy::native {

inline constexpr int raster_width = 288;   // unrotated, row-major, top to bottom
inline constexpr int raster_height = 224;
inline constexpr int raster_pixels = raster_width * raster_height;
inline constexpr int samples_per_frame = 792;  // mono signed 16-bit at 48,000 Hz

// Virtual clock shared with the Legacy reference: 1,536,000 ticks per second.
inline constexpr std::uint64_t clocks_per_frame = 25'344;
inline constexpr std::uint64_t vblank_offset = 21'504;
inline constexpr std::uint64_t clocks_per_sample = clocks_per_frame / samples_per_frame;

constexpr std::uint64_t vblank_tick(std::uint64_t frame) {
    return clocks_per_frame * frame + vblank_offset;
}
constexpr std::uint64_t audio_tick(std::uint64_t frame) { return clocks_per_frame * frame; }

struct FrameOutput {
    std::uint64_t frame;        // counted from cold boot
    std::uint64_t raster_tick;  // virtual tick at which the raster was captured
    std::uint64_t audio_tick;   // virtual tick of PCM sample 0
    std::span<const std::uint32_t, raster_pixels> raster;  // 0xAARRGGBB
    std::span<const std::int16_t, samples_per_frame> pcm;
};

class FrameSink {
public:
    virtual ~FrameSink() = default;
    virtual void present(const FrameOutput& output) = 0;
};

// Binary trace for the comparator, little-endian on every host. Each frame is
// a 32-byte header (magic "MPNF", u32 version, u64 frame, u64 raster tick,
// u64 audio tick) followed by the raster and the PCM, with no stream header.
inline constexpr std::array<char, 4> trace_magic{'M', 'P', 'N', 'F'};
inline constexpr std::uint32_t trace_version = 1;
inline constexpr std::size_t trace_header_bytes = 32;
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

} // namespace mappy::native
