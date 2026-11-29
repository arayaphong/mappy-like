#pragma once

#include <array>
#include <cstdint>
#include <span>

namespace mappy {

class Video {
public:
    static constexpr int width = 288;
    static constexpr int height = 224;
    using Frame = std::array<std::uint32_t, width * height>;

    // Pass the raw character ROM and the two sprite ROMs interleaved by byte.
    Video(std::span<const std::uint8_t> chars, std::span<const std::uint8_t> sprites,
          std::span<const std::uint8_t> palette_prom, std::span<const std::uint8_t> tile_lookup,
          std::span<const std::uint8_t> sprite_lookup);

    // The board produces an unrotated raster in 0xAARRGGBB format.
    const Frame& render(std::span<const std::uint8_t> vram,
                        std::span<const std::uint8_t> work_ram, std::uint8_t scroll,
                        bool flipped);

private:
    std::array<std::array<std::uint8_t, 64>, 256> chars_{};
    std::array<std::array<std::uint8_t, 256>, 128> sprites_{};
    std::array<std::uint32_t, 32> palette_{};
    std::array<std::uint8_t, 256> tile_lookup_{};
    std::array<std::uint8_t, 256> sprite_lookup_{};
    std::array<bool, width * height> foreground_{};
    Frame frame_{};

    void draw_tiles(std::span<const std::uint8_t> vram, std::uint8_t scroll, bool flipped);
    void draw_sprites(std::span<const std::uint8_t> work_ram, bool flipped);
    void draw_sprite(int code, int color, int x, int y, bool flip_x, bool flip_y);
};

}  // namespace mappy
