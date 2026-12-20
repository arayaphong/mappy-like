#ifndef MAPPY_REIMPL_CORE_RUMBLE_EVENTS_HPP
#define MAPPY_REIMPL_CORE_RUMBLE_EVENTS_HPP

#include <cstdint>

namespace mappy {

// Semantic controller rumble events emitted during interactive play only.
// Kept separate from SFX queues so intent verification and headless runs stay unaffected.
enum class RumbleEvent : int {
    TrampolineBounce1 = 0,  // Green -> Blue
    TrampolineBounce2 = 1,  // Blue -> Yellow
    TrampolineBounce3 = 2,  // Yellow -> Red (warning)
    TrampolineBreak = 3,    // Red trampoline tears / fall-through
    DoorHitMappy = 4,       // Moving door knocks Mappy back
    Count
};

constexpr int kRumbleEventCount = static_cast<int>(RumbleEvent::Count);

struct RumbleProfileSpec {
    uint16_t low_freq = 0;     // heavy/deep motor (0..65535)
    uint16_t high_freq = 0;    // sharp/buzz motor (0..65535)
    uint32_t duration_ms = 0;
    const char* label = "";
};

constexpr uint16_t kRumbleLowFreq = 36700u;   // ~56% heavy/deep motor
constexpr uint16_t kRumbleHighFreq = 45875u;  // ~70% sharp/buzz motor
constexpr uint32_t kRumbleDurationMs = 115u;

inline RumbleProfileSpec rumble_spec_for(RumbleEvent ev) {
    switch (ev) {
        case RumbleEvent::TrampolineBounce1:
            return RumbleProfileSpec{kRumbleLowFreq, kRumbleHighFreq, kRumbleDurationMs, "เด้งแทรมโปลีน #1 (เขียว)"};
        case RumbleEvent::TrampolineBounce2:
            return RumbleProfileSpec{kRumbleLowFreq, kRumbleHighFreq, kRumbleDurationMs, "เด้งแทรมโปลีน #2 (น้ำเงิน)"};
        case RumbleEvent::TrampolineBounce3:
            return RumbleProfileSpec{kRumbleLowFreq, kRumbleHighFreq, kRumbleDurationMs, "เด้งแทรมโปลีน #3 (เหลือง->แดง!)"};
        case RumbleEvent::TrampolineBreak:
            return RumbleProfileSpec{kRumbleLowFreq, kRumbleHighFreq, kRumbleDurationMs, "แทรมโปลีนแดงขาด!"};
        case RumbleEvent::DoorHitMappy:
            return RumbleProfileSpec{kRumbleLowFreq, kRumbleHighFreq, kRumbleDurationMs, "ประตูฟาดใส่ตัว Mappy!"};
        case RumbleEvent::Count:
            break;
    }
    return RumbleProfileSpec{};
}

inline RumbleEvent trampoline_rumble_for_bounce_count(int prior_bounce_count) {
    if (prior_bounce_count <= 0) {
        return RumbleEvent::TrampolineBounce1;
    }
    if (prior_bounce_count == 1) {
        return RumbleEvent::TrampolineBounce2;
    }
    if (prior_bounce_count == 2) {
        return RumbleEvent::TrampolineBounce3;
    }
    return RumbleEvent::TrampolineBreak;
}

inline int rumble_event_priority(RumbleEvent ev) {
    switch (ev) {
        case RumbleEvent::DoorHitMappy:      return 5;
        case RumbleEvent::TrampolineBreak:   return 4;
        case RumbleEvent::TrampolineBounce3: return 3;
        case RumbleEvent::TrampolineBounce2: return 2;
        case RumbleEvent::TrampolineBounce1: return 1;
        case RumbleEvent::Count:             break;
    }
    return 0;
}

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_RUMBLE_EVENTS_HPP
