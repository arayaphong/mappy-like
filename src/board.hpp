#pragma once

#include "peripherals.hpp"
#include "video.hpp"

#include <array>
#include <cstdint>
#include <filesystem>
#include <optional>
#include <span>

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

class Board {
public:
    enum class Bus { main, sound };
    struct LatchChange {
        unsigned index;
        bool on;
    };

    explicit Board(const Assets& assets);
    void clear_ram();
    void reset_devices();
    std::uint8_t read(Bus bus, std::uint16_t address) const;
    std::optional<LatchChange> write(Bus bus, std::uint16_t address, std::uint8_t value);
    bool latch(unsigned index) const { return (latch_ >> index) & 1; }
    bool watchdog_expired() { return ++watchdog_ >= 8; }
    std::uint8_t scroll() const { return scroll_; }
    std::span<const std::uint8_t> video_ram() const { return vram_; }
    std::span<const std::uint8_t> work_ram() const { return work_ram_; }
    std::span<const std::uint8_t> shared_ram() const { return sound_.shared_ram(); }
    std::optional<NamcoIo::ControlSample> tick_io(const InputState& input) { return io_.tick(input); }
    std::int16_t sample() { return sound_.sample(); }
    const Video::Frame& render();

private:
    std::optional<LatchChange> set_latch(std::uint16_t address);

    std::array<std::uint8_t, 0x1000> vram_{};
    std::array<std::uint8_t, 0x1800> work_ram_{};
    Video video_;
    NamcoIo io_;
    NamcoSound sound_;
    unsigned watchdog_ = 0;
    std::uint8_t latch_ = 0;
    std::uint8_t scroll_ = 0;
};

} // namespace mappy
