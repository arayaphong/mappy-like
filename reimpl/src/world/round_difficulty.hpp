#ifndef MAPPY_REIMPL_WORLD_ROUND_DIFFICULTY_HPP
#define MAPPY_REIMPL_WORLD_ROUND_DIFFICULTY_HPP

#include <array>

namespace mappy {

struct MeowkySpawnSpec {
    double wx = 385.0;
    double uy = 80.0;
    // 0: the Meowky stands with no direction and its brain picks one on its first step (the
    // chaser towards Mappy, the others a random side).
    int initial_hdir = 0;
};

struct RoundDifficulty {
    double mappy_walk_speed_px_per_sec = 0.0;
    double mappy_shaft_speed_px_per_sec = 0.0;
    double microwave_speed_px_per_sec = 0.0;

    double goro_walk_speed_px_per_sec = 0.0;
    double goro_shaft_speed_px_per_sec = 0.0;
    double meowky_walk_speed_px_per_sec = 0.0;
    double meowky_shaft_speed_px_per_sec = 0.0;
    double meowky_hurry_boost_px_per_sec = 0.0;

    double gosenzo_walk_speed_px_per_sec = 0.0;
    double gosenzo_shaft_speed_px_per_sec = 0.0;

    double stun_and_hide_sec = 0.0;
    double hurry_first_sec = 0.0;
    double hurry_second_sec = 0.0;

    int initial_meowky_count = 3;
    std::array<MeowkySpawnSpec, 7> meowky_spawns{};
};

// Bonus Round helper cadence (Rounds 3, 7, 11, 15, ...).
bool is_bonus_round(int round_number);
int bonus_round_index(int round_number);
int normal_round_ordinal(int round_number);

// Return actor speeds, door-stun duration, Hurry-Up countdowns, and Meowky spawn counts
// for playable rounds 1..24+ (higher rounds clamp to the top difficulty tier).
RoundDifficulty make_round_difficulty(int round_number);

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_ROUND_DIFFICULTY_HPP
