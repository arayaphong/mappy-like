#include "native/frame_output.hpp"

#include <algorithm>
#include <ostream>
#include <stdexcept>

namespace mappy::native {
namespace {

std::uint8_t* put(std::uint8_t* out, std::uint64_t value, int bytes) {
    for (int i = 0; i < bytes; ++i) {
        *out++ = static_cast<std::uint8_t>(value >> (8 * i));
    }
    return out;
}

} // namespace

TraceWriter::TraceWriter(std::ostream& out) : out_(out), buffer_(trace_frame_bytes) {}

void TraceWriter::present(const FrameOutput& output) {
    auto* out = std::copy(trace_magic.begin(), trace_magic.end(), buffer_.data());
    out = put(out, trace_version, 4);
    out = put(out, output.frame, 8);
    out = put(out, output.raster_tick, 8);
    out = put(out, output.audio_tick, 8);
    for (const auto pixel : output.raster) out = put(out, pixel, 4);
    for (const auto sample : output.pcm) out = put(out, static_cast<std::uint16_t>(sample), 2);
    out_.write(reinterpret_cast<const char*>(buffer_.data()),
               static_cast<std::streamsize>(buffer_.size()));
    if (!out_) throw std::runtime_error("Could not write Native A/V trace");
}

void TraceWriter::finish() {
    if (!out_.flush()) throw std::runtime_error("Could not finish Native A/V trace");
}

} // namespace mappy::native
