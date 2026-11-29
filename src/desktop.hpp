#pragma once

#include "video.hpp"

namespace mappy {

class Machine;

struct DesktopOptions {
    const char* title;
    const char* application;
    const char* audio_stream;
    int scale;
    bool mute;
};

inline constexpr int screen_width = Video::height;
inline constexpr int screen_height = Video::width;

inline std::uint32_t screen_pixel(const Video::Frame& frame, int x, int y) {
    return frame[(Video::height - 1 - x) * Video::width + y];
}

void run_desktop(Machine& machine, const DesktopOptions& options);

} // namespace mappy
