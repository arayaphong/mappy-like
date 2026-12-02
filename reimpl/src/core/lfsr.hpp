#ifndef MAPPY_REIMPL_CORE_LFSR_HPP
#define MAPPY_REIMPL_CORE_LFSR_HPP

#include <cstdint>

namespace mappy {

// 16-bit arcade LFSR ($13E4-$13E5, $FFAC-$FFC9), updated once per VBlank tick.
class Lfsr16 {
public:
    void reset(std::uint16_t seed = 0x1865) { state_ = seed; }

    std::uint8_t step() {
        const std::uint16_t b15 = static_cast<std::uint16_t>((state_ >> 15) & 1u);
        const std::uint16_t b8 = static_cast<std::uint16_t>((state_ >> 8) & 1u);
        const std::uint16_t fb = static_cast<std::uint16_t>((b15 ^ b8) ^ 1u);
        state_ = static_cast<std::uint16_t>((state_ << 1) | fb);
        return high_byte();
    }

    std::uint16_t state() const { return state_; }
    std::uint8_t high_byte() const { return static_cast<std::uint8_t>((state_ >> 8) & 0xFFu); }
    std::uint8_t low_byte() const { return static_cast<std::uint8_t>(state_ & 0xFFu); }

private:
    std::uint16_t state_ = 0x1865;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_LFSR_HPP
