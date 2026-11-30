#pragma once

#include <array>
#include <cstdint>
#include <optional>
#include <span>

namespace mappy {

struct InputState {
    bool left{}, right{}, action{};
    bool start1{}, start2{}, coin1{}, coin2{};
    bool service{}, service_mode{};
    bool p2_left{}, p2_right{}, p2_action{};
};

// Two Namco 58XX controllers, each with sixteen 4-bit host registers.
class NamcoIo {
public:
    struct ControlSample {
        std::uint8_t mode;
        std::array<unsigned, 4> ports;
    };

    std::uint8_t read(std::uint16_t offset) const;
    void write(std::uint16_t offset, std::uint8_t value);
    void set_reset(bool asserted);
    std::optional<ControlSample> tick(const InputState& inputs);

private:
    struct Controller {
        std::array<std::uint8_t, 16> registers{};
        std::array<int, 2> pending_coins{};
        std::array<int, 2> coins_per_credit{1, 1};
        std::array<int, 2> credits_per_coin{1, 1};
        int credits{};
        unsigned previous_coins{}, previous_buttons{};
    };

    static void process_controls(Controller& chip, const std::array<unsigned, 4>& ports);
    static void self_test(Controller& chip);

    std::array<Controller, 2> chips_{};
    bool reset_{true};
};

// Eight mono wavetable voices and the RAM shared by both processors.
class NamcoSound {
public:
    explicit NamcoSound(std::span<const std::uint8_t, 256> waveforms);

    std::uint8_t read(std::uint16_t offset) const;
    void write(std::uint16_t offset, std::uint8_t value);
    void set_enabled(bool enabled);
    std::span<const std::uint8_t> shared_ram() const { return memory_; }
    std::int16_t sample(); // 48 kHz, signed mono PCM
    // The four internal steps behind the last sample(), at 192 kHz: the sum over
    // voices of waveform (-8..7) x volume, so sample() is 8 x their sum.
    std::span<const std::int16_t, 4> steps() const { return steps_; }

private:
    std::array<std::uint8_t, 256> waveforms_{};
    std::array<std::uint8_t, 1024> memory_{};
    std::array<std::uint32_t, 8> phase_{};
    std::array<std::int16_t, 4> steps_{};
    bool enabled_{};
};

} // namespace mappy
