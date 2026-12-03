#include "world/round_difficulty.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cstddef>

namespace mappy {

namespace {

struct TierSpec {
    int mappy_add = 32;
    int cat_add = 0;
    int stun_steps = 180;
    int hurry1_units = 20;
    int hurry2_units = 17;
    int initial_cats = 3;
};

constexpr std::array<TierSpec, 24> kRoundTiers = {{
    { 32,   0, 180, 20, 17, 3},  // Round 1
    { 32,  16, 162, 15, 17, 3},  // Round 2
    { 48,  56, 162, 17, 13, 4},  // Round 3
    { 48,  64, 162, 17, 13, 4},  // Round 4
    { 48,  96, 150, 15, 12, 4},  // Round 5
    { 64,  80, 138, 10, 12, 5},  // Round 6
    { 64,  96, 138, 10, 12, 5},  // Round 7
    { 64, 112, 120,  7, 16, 5},  // Round 8
    { 80,  96, 120, 10, 11, 6},  // Round 9
    { 80, 112, 120, 10, 11, 6},  // Round 10
    { 80, 128, 102,  7, 12, 6},  // Round 11
    { 96, 128, 102,  7, 11, 7},  // Round 12
    { 96, 144, 102,  7, 11, 7},  // Round 13
    { 96, 160,  90,  4, 10, 7},  // Round 14
    {112, 144,  90,  7, 11, 7},  // Round 15
    {112, 160,  78,  4, 10, 7},  // Round 16
    {112, 192,  90,  7, 11, 7},  // Round 17
    {128, 176,  78,  7, 10, 7},  // Round 18
    {128, 176,  60,  4, 10, 7},  // Round 19
    {128, 192,  78,  7, 10, 7},  // Round 20
    {128, 176,  60,  4, 10, 7},  // Round 21
    {128, 208,  78,  7,  9, 7},  // Round 22
    {128, 224,  78,  7, 10, 7},  // Round 23
    {128, 224,  60,  4, 10, 7},  // Round 24+
}};

constexpr std::array<MeowkySpawnSpec, 7> kDefaultMeowkySpawns = {{
    {385.0,  80.0,  1},
    {193.0, 176.0, -1},
    {246.0, 144.0, -1},
    {339.0, 240.0, -1},
    { 65.0,  80.0,  1},
    {257.0, 240.0, -1},
    {182.0, 112.0,  1},
}};

double subpixel_speed_px_per_sec(int base_subpx, int add_subpx) {
    return (static_cast<double>(base_subpx + add_subpx) / 256.0) / kSimStepSec;
}

}  // namespace

bool is_bonus_round(int round_number) {
    return round_number >= 3 && ((round_number - 3) % 4) == 0;
}

int bonus_round_index(int round_number) {
    if (!is_bonus_round(round_number)) {
        return 0;
    }
    return (round_number - 3) / 4;
}

int normal_round_ordinal(int round_number) {
    if (round_number <= 1) {
        return 1;
    }
    int bonus_count = 0;
    if (round_number >= 3) {
        bonus_count = ((round_number - 3) / 4) + 1;
    }
    return std::max(1, round_number - bonus_count);
}

RoundDifficulty make_round_difficulty(int round_number) {
    const int ord = normal_round_ordinal(round_number);
    const std::size_t idx = static_cast<std::size_t>(
        std::clamp(ord - 1, 0, static_cast<int>(kRoundTiers.size() - 1)));
    const TierSpec& t = kRoundTiers[idx];

    RoundDifficulty d;
    d.mappy_walk_speed_px_per_sec = subpixel_speed_px_per_sec(224, t.mappy_add);
    d.mappy_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(480, t.mappy_add);
    d.microwave_speed_px_per_sec = subpixel_speed_px_per_sec(288, t.mappy_add);

    d.goro_walk_speed_px_per_sec = subpixel_speed_px_per_sec(256, t.cat_add);
    d.goro_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(512, t.cat_add);
    d.meowky_walk_speed_px_per_sec = subpixel_speed_px_per_sec(224, t.cat_add);
    d.meowky_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(480, t.cat_add);
    d.meowky_hurry_boost_px_per_sec = (48.0 / 256.0) / kSimStepSec;

    d.gosenzo_walk_speed_px_per_sec = subpixel_speed_px_per_sec(256 + 32, t.cat_add);
    d.gosenzo_shaft_speed_px_per_sec = subpixel_speed_px_per_sec(512 + 32, t.cat_add);

    d.stun_and_hide_sec = static_cast<double>(t.stun_steps) * kSimStepSec;
    d.hurry_first_sec = static_cast<double>(t.hurry1_units) * 256.0 * kSimStepSec;
    d.hurry_second_sec = static_cast<double>(t.hurry2_units) * 256.0 * kSimStepSec;

    d.initial_meowky_count = std::clamp(t.initial_cats, 1, 7);
    d.meowky_spawns = kDefaultMeowkySpawns;
    return d;
}

}  // namespace mappy
