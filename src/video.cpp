#include "video.hpp"

#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace mappy {
namespace {

// Namco's video board maps the 32 scrolling columns separately from the four
// fixed columns used for scores and status. Hardware reference: MAME's BSD-3
// mappy.cpp and mappy_v.cpp by Nicola Salmoria and contributors.
constexpr int tile_address(int column, int row)
{
    if (column >= 2 && column < 34) {
        return row * 32 + column - 2;
    }

    const int hardware_column = (column + 2) % 4;
    return 0x780 + hardware_column * 32 + (row & 0x10) + ((row + 2) & 0x0f);
}

constexpr int pair_pixel(std::uint8_t byte, int column)
{
    const int high_plane = (byte >> (7 - column)) & 1;
    const int low_plane = (byte >> (3 - column)) & 1;
    return high_plane * 2 + low_plane;
}

std::uint32_t resistor_output(std::uint8_t bits, std::span<const int> resistances)
{
    double conductance = 0;
    double high = 0;
    for (const int resistance : resistances) {
        const double input = 1.0 / resistance;
        conductance += input;
        if (bits & 1) {
            high += input;
        }
        bits >>= 1;
    }
    return static_cast<std::uint32_t>(std::lround(255.0 * high / conductance));
}

}  // namespace

Video::Video(std::span<const std::uint8_t> chars, std::span<const std::uint8_t> sprites,
             std::span<const std::uint8_t> palette_prom, std::span<const std::uint8_t> tile_lookup,
             std::span<const std::uint8_t> sprite_lookup)
{
    if (chars.size() != 0x1000 || sprites.size() != 0x4000 || palette_prom.size() != 32 ||
        tile_lookup.size() != tile_lookup_.size() || sprite_lookup.size() != sprite_lookup_.size()) {
        throw std::invalid_argument("Unexpected Namco video asset size");
    }

    // Character ROM bytes are active low and store the right half first.
    for (std::size_t code = 0; code < chars_.size(); ++code) {
        for (int y = 0; y < 8; ++y) {
            for (int x = 0; x < 8; ++x) {
                const std::size_t address = code * 16 + y + (x < 4 ? 8 : 0);
                const auto bits = static_cast<std::uint8_t>(~chars[address]);
                chars_[code][y * 8 + x] = static_cast<std::uint8_t>(pair_pixel(bits, x % 4));
            }
        }
    }

    for (std::size_t code = 0; code < sprites_.size(); ++code) {
        for (int y = 0; y < 16; ++y) {
            for (int x = 0; x < 16; ++x) {
                const std::size_t address = code * 128 + (y % 8) * 2 + (x / 4) * 16 + (y / 8) * 64;
                const int high = pair_pixel(sprites[address], x % 4);
                const int low = pair_pixel(sprites[address + 1], x % 4);
                sprites_[code][y * 16 + x] = static_cast<std::uint8_t>(high * 4 + low);
            }
        }
    }

    constexpr std::array rg_resistors = {1000, 470, 220};
    constexpr std::array b_resistors = {470, 220};
    for (std::size_t i = 0; i < palette_.size(); ++i) {
        const std::uint8_t bits = palette_prom[i];
        const std::uint32_t r = resistor_output(bits, rg_resistors);
        const std::uint32_t g = resistor_output(bits >> 3, rg_resistors);
        const std::uint32_t b = resistor_output(bits >> 6, b_resistors);
        palette_[i] = 0xff000000U | (r << 16) | (g << 8) | b;
    }
    std::transform(tile_lookup.begin(), tile_lookup.end(), tile_lookup_.begin(),
                   [](std::uint8_t byte) { return 16 | (byte & 0x0f); });
    std::transform(sprite_lookup.begin(), sprite_lookup.end(), sprite_lookup_.begin(),
                   [](std::uint8_t byte) { return byte & 0x0f; });
}

const Video::Frame& Video::render(std::span<const std::uint8_t> vram,
                                  std::span<const std::uint8_t> work_ram, std::uint8_t scroll,
                                  bool flipped)
{
    if (vram.size() != 0x1000 || work_ram.size() != 0x1800) {
        throw std::invalid_argument("Unexpected Namco video RAM size");
    }

    draw_tiles(vram, scroll, flipped);
    draw_sprites(work_ram, flipped);
    return frame_;
}

void Video::draw_tiles(std::span<const std::uint8_t> vram, std::uint8_t scroll, bool flipped)
{
    for (int y = 0; y < height; ++y) {
        const int fixed_y = flipped ? height - 1 - y : y;
        const int scrolling_y = (fixed_y + scroll) % 480;
        for (int x = 0; x < width; ++x) {
            const int tile_x = flipped ? width - 1 - x : x;
            const int column = tile_x / 8;
            const int tile_y = (column < 2 || column >= 34) ? fixed_y : scrolling_y;
            const int address = tile_address(column, tile_y / 8);
            const std::uint8_t code = vram[address];
            const std::uint8_t attr = vram[address + 0x800];
            const int pen = chars_[code][(tile_y % 8) * 8 + tile_x % 8];
            const int color = tile_lookup_[(attr & 0x3f) * 4 + pen];
            const int pixel = y * width + x;
            frame_[pixel] = palette_[color];
            foreground_[pixel] = (attr & 0x40) && color != 31;
        }
    }
}

void Video::draw_sprites(std::span<const std::uint8_t> work_ram, bool flipped)
{
    // Each sprite uses two bytes in each of the three shared RAM banks.
    const auto code_ram = work_ram.subspan(0x780, 0x80);
    const auto position_ram = work_ram.subspan(0xf80, 0x80);
    const auto flags_ram = work_ram.subspan(0x1780, 0x80);

    for (std::size_t slot = 0; slot < code_ram.size(); slot += 2) {
        const std::uint8_t position_flags = flags_ram[slot + 1];
        if (position_flags & 2) {
            continue;
        }

        const std::uint8_t sprite_flags = flags_ram[slot];
        const int size_x = (sprite_flags >> 2) & 1;
        const int size_y = (sprite_flags >> 3) & 1;
        const bool flip_x = static_cast<bool>(sprite_flags & 1) != flipped;
        const bool flip_y = static_cast<bool>(sprite_flags & 2) != flipped;
        const int code = code_ram[slot] & ~(size_x | (size_y << 1));
        const int color = code_ram[slot + 1] & 0x0f;
        const int x = position_ram[slot + 1] + (position_flags & 1) * 256 - 40;
        const int y = ((257 - position_ram[slot] - 16 * size_y) & 0xff) - 32;

        for (int cell_y = 0; cell_y <= size_y; ++cell_y) {
            const int rom_y = flip_y ? size_y - cell_y : cell_y;
            for (int cell_x = 0; cell_x <= size_x; ++cell_x) {
                const int rom_x = flip_x ? size_x - cell_x : cell_x;
                draw_sprite(code + 2 * rom_y + rom_x, color, x + 16 * cell_x,
                            y + 16 * cell_y, flip_x, flip_y);
            }
        }
    }
}

void Video::draw_sprite(int code, int color, int x, int y, bool flip_x, bool flip_y)
{
    constexpr int size = 16;
    if (x <= -size || y <= -size || x >= width || y >= height) {
        return;
    }

    const auto& sprite = sprites_[code & 0x7f];
    for (int row = 0; row < size; ++row) {
        const int screen_y = y + row;
        if (screen_y < 0 || screen_y >= height) {
            continue;
        }
        const int rom_y = flip_y ? size - 1 - row : row;
        for (int column = 0; column < size; ++column) {
            const int screen_x = x + column;
            if (screen_x < 0 || screen_x >= width) {
                continue;
            }
            const int pixel = screen_y * width + screen_x;
            const int rom_x = flip_x ? size - 1 - column : column;
            const int pen = sprite[rom_y * size + rom_x];
            const int palette_index = sprite_lookup_[color * 16 + pen];
            if (!foreground_[pixel] && palette_index != 15) {
                frame_[pixel] = palette_[palette_index];
            }
        }
    }
}

}  // namespace mappy
