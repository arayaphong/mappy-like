#include "peripherals.hpp"

#include <algorithm>
#include <cstddef>

// Hardware register behavior cross-checked against the BSD-licensed MAME
// documentation in src/mame/namco/{mappy,namcoio}.cpp and src/devices/sound/namco.cpp.
namespace mappy {
namespace {

constexpr unsigned phase_bits = 18;

constexpr unsigned bit(bool value, unsigned index)
{
    return static_cast<unsigned>(value) << index;
}

std::array<unsigned, 4> controls(const InputState& inputs)
{
    return {
        bit(inputs.coin1, 0) | bit(inputs.coin2, 1) | bit(inputs.service, 3),
        bit(inputs.right, 1) | bit(inputs.left, 3),
        bit(inputs.p2_right, 1) | bit(inputs.p2_left, 3),
        bit(inputs.action, 0) | bit(inputs.p2_action, 1) |
            bit(inputs.start1, 2) | bit(inputs.start2, 3)
    };
}

std::array<unsigned, 4> dips(const InputState& inputs)
{
    // The ROM sees active-low board switches inverted by the 58XX. All
    // Mappy factory defaults read zero after inversion, including both DSW2 banks.
    return {0, 0, 0, bit(inputs.service_mode, 3)};
}

constexpr unsigned next_test_bit(unsigned state)
{
    return (state >> 1) ^ ((state & 1) * 0x48);
}

} // namespace

std::uint8_t NamcoIo::read(std::uint16_t offset) const
{
    return 0xf0 | chips_[(offset >> 4) & 1].registers[offset & 0x0f];
}

void NamcoIo::write(std::uint16_t offset, std::uint8_t value)
{
    chips_[(offset >> 4) & 1].registers[offset & 0x0f] = value & 0x0f;
}

void NamcoIo::set_reset(bool asserted)
{
    reset_ = asserted;
    if (asserted) {
        for (auto& chip : chips_) {
            chip.pending_coins = {};
            chip.coins_per_credit = {1, 1};
            chip.credits_per_coin = {1, 1};
            chip.credits = 0;
        }
    }
}

std::optional<NamcoIo::ControlSample> NamcoIo::tick(const InputState& inputs)
{
    if (reset_)
        return std::nullopt;

    std::optional<ControlSample> controls_sample;
    for (std::size_t i = 0; i < chips_.size(); ++i) {
        auto& chip = chips_[i];
        auto& reg = chip.registers;
        const auto ports = i == 1 ? dips(inputs) : controls(inputs);
        const auto mode = reg[8];
        switch (mode) {
        case 1:
            for (std::size_t port = 0; port < ports.size(); ++port)
                reg[4 + port] = static_cast<std::uint8_t>(ports[port]);
            break;
        case 2:
            chip.coins_per_credit = {reg[9], reg[11]};
            chip.credits_per_coin = {reg[10], reg[12]};
            continue;
        case 3:
            process_controls(chip, ports);
            break;
        case 4:
            // Both halves of DSW2 have the same default; the other three
            // ports are wired independently of the multiplexer.
            for (std::size_t port = 0; port < ports.size(); ++port) {
                reg[2 * port] = static_cast<std::uint8_t>(ports[port]);
                reg[2 * port + 1] = reg[2 * port];
            }
            break;
        case 5:
            self_test(chip);
            continue;
        default:
            continue;
        }
        if (i == 0) controls_sample = ControlSample{mode, ports};
    }
    return controls_sample;
}

void NamcoIo::process_controls(Controller& chip, const std::array<unsigned, 4>& ports)
{
    auto& reg = chip.registers;
    const unsigned new_coins = ports[0] & ~chip.previous_coins;
    const unsigned new_buttons = ports[3] & ~chip.previous_buttons;
    chip.previous_coins = ports[0];
    chip.previous_buttons = ports[3];

    int added = 0;
    for (std::size_t slot = 0; slot < chip.pending_coins.size(); ++slot) {
        if ((new_coins & (1u << slot)) == 0)
            continue;

        const int setting = chip.coins_per_credit[slot];
        const int threshold = setting & 7;
        const bool advance_credit = (setting & 8) != 0;
        if (++chip.pending_coins[slot] >= threshold) {
            chip.pending_coins[slot] -= threshold;
            added = chip.credits_per_coin[slot] - static_cast<int>(advance_credit);
        } else if (advance_credit) {
            added = 1;
        }
    }
    if (new_coins & 8)
        added = 1;

    int spent = 0;
    if (reg[9] == 0) {
        if (new_buttons & 4)
            spent = chip.credits >= 1 ? 1 : 0;
        else if (new_buttons & 8)
            spent = chip.credits >= 2 ? 2 : 0;
    }
    chip.credits += added - spent;

    // The CPU acknowledges an increment or decrement by clearing its register.
    if (added != 0)
        reg[0] = static_cast<std::uint8_t>(added & 0x0f);
    if (spent != 0)
        reg[1] = static_cast<std::uint8_t>(spent);
    reg[2] = static_cast<std::uint8_t>((chip.credits / 10) & 0x0f);
    reg[3] = static_cast<std::uint8_t>((chip.credits % 10) & 0x0f);
    reg[4] = static_cast<std::uint8_t>(ports[1]);
    reg[5] = static_cast<std::uint8_t>(((ports[3] & 5) << 1) | (new_buttons & 5));
    reg[6] = static_cast<std::uint8_t>(ports[2]);
    reg[7] = static_cast<std::uint8_t>((ports[3] & 10) | ((new_buttons & 10) >> 1));
}

void NamcoIo::self_test(Controller& chip)
{
    auto& reg = chip.registers;
    unsigned state = 0x22;
    const unsigned advance = (16u * reg[9] + reg[10]) & 0x7f;
    for (unsigned i = 0; i < advance; ++i)
        state = next_test_bit(state);

    const std::array<unsigned, 7> taps = {11, 10, 9, 15, 14, 13, 12};
    reg[0] = reg[9] == 0x0f ? 0x0f : 0;
    for (std::size_t output = 1; output <= taps.size(); ++output) {
        unsigned mask = state;
        unsigned checksum = 0x0f;
        for (const unsigned tap : taps) {
            if (mask & 1)
                checksum ^= reg[tap] ^ 0x0fu;
            mask = next_test_bit(mask);
        }
        reg[output] = static_cast<std::uint8_t>(checksum);
        state = next_test_bit(state);
    }
}

NamcoSound::NamcoSound(std::span<const std::uint8_t, 256> waveforms)
{
    std::copy(waveforms.begin(), waveforms.end(), waveforms_.begin());
}

std::uint8_t NamcoSound::read(std::uint16_t offset) const
{
    return memory_[offset & 0x3ff];
}

void NamcoSound::write(std::uint16_t offset, std::uint8_t value)
{
    const auto index = offset & 0x3ffu;
    if (memory_[index] == value)
        return;

    memory_[index] = value;
    if (index < 64 && (index % 8) == 2) {
        auto& phase = phase_[index / 8];
        phase = (phase & ((1u << phase_bits) - 1)) | ((value & 0x1fu) << phase_bits);
    }
}

void NamcoSound::set_enabled(bool enabled)
{
    enabled_ = enabled;
}

std::int16_t NamcoSound::sample()
{
    steps_.fill(0);
    if (!enabled_)
        return 0;

    std::array<int, 4> mix{};
    for (std::size_t channel = 0; channel < phase_.size(); ++channel) {
        const auto reg = memory_.data() + 8 * channel;
        const int volume = reg[3] & 15;
        if (volume == 0)
            continue;

        const unsigned increment = reg[4] | (reg[5] << 8) | ((reg[6] & 15) << 16);
        const unsigned waveform = ((reg[6] >> 4) & 7) * 32;
        for (int i = 0; i < 4; ++i) {
            const unsigned position = (phase_[channel] >> phase_bits) & 31;
            const int amplitude = (waveforms_[waveform + position] & 15) - 8;
            mix[i] += amplitude * volume;
            phase_[channel] += increment;
        }
    }
    for (int i = 0; i < 4; ++i) steps_[i] = static_cast<std::int16_t>(mix[i]);
    // Average four internal samples and scale the eight voices into 16-bit PCM.
    return static_cast<std::int16_t>((mix[0] + mix[1] + mix[2] + mix[3]) * 8);
}

} // namespace mappy
