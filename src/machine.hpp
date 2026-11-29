#pragma once

#include "cpu6809.hpp"
#include "peripherals.hpp"
#include "video.hpp"

#include <array>
#include <cstdint>
#include <filesystem>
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

class Machine {
public:
    static constexpr unsigned clock = 1'536'000;
    static constexpr unsigned clocks_per_line = 96;
    static constexpr unsigned clocks_per_frame = clocks_per_line * 264;
    static constexpr unsigned sample_rate = 48'000;
    static constexpr unsigned samples_per_frame = sample_rate * clocks_per_frame / clock;
    static constexpr auto frame_nanoseconds = 16'500'000;

    explicit Machine(const Assets& assets);
    void reset();
    void advance_frame(const InputState& input);
    const Video::Frame& frame() const { return *frame_; }
    std::span<const std::int16_t> audio() const { return samples_; }

private:
    static std::uint8_t read_main(void* machine, std::uint16_t address);
    static std::uint8_t read_sound(void* machine, std::uint16_t address);
    static void write_main(void* machine, std::uint16_t address, std::uint8_t data);
    static void write_sound(void* machine, std::uint16_t address, std::uint8_t data);

    void set_latch(std::uint16_t address);
    void reset_board();
    void vblank();
    void run_until(std::uint64_t end, const InputState& input);

    std::array<std::uint8_t, 0x1000> vram_{};
    std::array<std::uint8_t, 0x1800> work_ram_{};
    Video video_;
    NamcoIo io_;
    NamcoSound sound_;
    Cpu6809 main_cpu_;
    Cpu6809 sound_cpu_;
    std::array<std::int16_t, samples_per_frame> samples_{};
    const Video::Frame* frame_ = nullptr;
    unsigned sample_index_ = 0;
    unsigned watchdog_ = 0;
    std::uint8_t latch_ = 0;
    std::uint8_t scroll_ = 0;
    std::uint64_t time_ = 0;
    std::uint64_t main_time_ = 0;
    std::uint64_t sound_time_ = 0;
    std::uint64_t io_time_ = 0;
    std::uint64_t sample_time_ = 0;
    std::uint64_t vblank_time_ = 0;
};

} // namespace mappy
