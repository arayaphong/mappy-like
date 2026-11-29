#pragma once

#include "board.hpp"
#include "processor.hpp"

#include <array>
#include <cstdint>
#include <functional>
#include <span>

namespace mappy {

class Machine {
public:
    struct InputChange {
        std::uint64_t tick;
        InputState state;
    };
    struct Programs {
        std::span<const std::uint8_t> main;
        std::span<const std::uint8_t> sound;
    };

    using VBlankObserver = std::function<void(std::uint64_t tick, const Board&)>;
    using IoObserver = std::function<void(std::uint64_t tick, const NamcoIo::ControlSample&)>;

    static constexpr unsigned clock = 1'536'000;
    static constexpr unsigned clocks_per_line = 96;
    static constexpr unsigned clocks_per_frame = clocks_per_line * 264;
    static constexpr unsigned sample_rate = 48'000;
    static constexpr unsigned samples_per_frame = sample_rate * clocks_per_frame / clock;
    static constexpr auto frame_nanoseconds = 16'500'000;

    explicit Machine(const Assets& assets, VBlankObserver observe_vblank = {},
                     IoObserver observe_io = {});
    // Nonempty program spans cover the complete ROM windows and outlive this machine.
    Machine(const Assets& assets, Programs programs, const Processor::Factory& main,
            const Processor::Factory& sound, VBlankObserver observe_vblank = {},
            IoObserver observe_io = {});
    Machine(const Machine&) = delete;
    Machine& operator=(const Machine&) = delete;
    void reset();
    void advance_frame(InputState input, std::span<const InputChange> changes = {});
    const Video::Frame& frame() const { return *frame_; }
    std::span<const std::int16_t> audio() const { return samples_; }

private:
    static std::uint8_t read_main(void* machine, std::uint16_t address);
    static std::uint8_t read_sound(void* machine, std::uint16_t address);
    static void write_main(void* machine, std::uint16_t address, std::uint8_t data);
    static void write_sound(void* machine, std::uint16_t address, std::uint8_t data);

    void write_board(Board::Bus bus, std::uint16_t address, std::uint8_t data);
    void reset_board();
    void vblank();
    void run_until(std::uint64_t end, const InputState& input);

    Board board_;
    Programs programs_;
    std::unique_ptr<Processor> main_cpu_;
    std::unique_ptr<Processor> sound_cpu_;
    VBlankObserver observe_vblank_;
    IoObserver observe_io_;
    std::array<std::int16_t, samples_per_frame> samples_{};
    const Video::Frame* frame_ = nullptr;
    unsigned sample_index_ = 0;
    std::uint64_t time_ = 0;
    std::uint64_t main_time_ = 0;
    std::uint64_t sound_time_ = 0;
    std::uint64_t io_time_ = 0;
    std::uint64_t sample_time_ = 0;
    std::uint64_t vblank_time_ = 0;
};

} // namespace mappy
