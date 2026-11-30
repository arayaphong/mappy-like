#pragma once

#include <array>
#include <cstdint>
#include <filesystem>

namespace mappy {

struct Assets {
    std::array<std::uint8_t, 0x1000> characters;
    std::array<std::uint8_t, 0x4000> sprites;
    std::array<std::uint8_t, 0x20> palette;
    std::array<std::uint8_t, 0x100> tile_lookup;
    std::array<std::uint8_t, 0x100> sprite_lookup;
    std::array<std::uint8_t, 0x100> waveforms;

    static Assets load(const std::filesystem::path& path);
};

} // namespace mappy
