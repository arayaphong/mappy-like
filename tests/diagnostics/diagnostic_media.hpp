#pragma once

#include "native/machine.hpp"

#include <array>
#include <filesystem>
#include <utility>

namespace mappy::diagnostic {

// Draw a test pattern and enable one synthetic tone on the 15XX.
inline constexpr std::array<std::pair<std::uint16_t, std::uint8_t>, 14> media_writes{{
    {0x0107, 1}, {0x0108, 2}, {0x0109, 1},
    {0x0127, 2}, {0x0128, 1}, {0x0129, 2},
    {0x0147, 1}, {0x0148, 2}, {0x0149, 1},
    {0x3888, 0}, {0x8000, 0},
    {0x4005, 0x2c}, {0x4003, 12}, {0x5007, 0},
}};

std::unique_ptr<Processor> make_media_processor(Processor::Bus bus);
std::unique_ptr<Processor> make_interactive_processor(Processor::Bus bus);
void render_media(Machine& machine, const std::filesystem::path& image,
                  const std::filesystem::path& audio);
std::unique_ptr<Processor> make_idle_processor(Processor::Bus bus);

} // namespace mappy::diagnostic
