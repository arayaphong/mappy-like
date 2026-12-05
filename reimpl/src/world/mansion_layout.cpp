#include "world/mansion_layout.hpp"

#include "core/constants.hpp"
#include "world/round_difficulty.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

namespace mappy {

MansionLayout make_howto_layout() {
    MansionLayout layout;
    layout.roof_image = "house/roof";
    layout.walls_image = "house/walls";
    layout.beam_image = "house/beam";
    layout.foundation_image = "house/foundation";
    layout.foundation_caps_image = "house/foundation_caps";
    layout.roof_uy = 24.0;
    layout.walls_uy = 64.0;
    layout.left_wall_wx = 0.0;
    layout.right_wall_wx = 448.0;
    layout.world_width = 480.0;
    layout.max_scroll_px = 232.0;

    // Modular beams (ceiling + 2 upper floors) & single full-width brick foundation:
    layout.beams = {
        {64.0,  8.0,  448.0, false, false, {}, {}},
        {192.0, 32.0, 424.0, true,  true,  {80.0, 128.0, 176.0, 224.0, 272.0, 320.0, 368.0}, {}},
        {224.0, 32.0, 424.0, true,  true,  {80.0, 128.0, 224.0, 272.0, 320.0, 368.0}, {176.0}},
    };
    layout.foundations = {
        {256.0, 32.0, 424.0},
    };

    // 3 accessible floors in the howto mansion (Floor 0 = bottom, 1 = middle, 2 = upper).
    layout.floors = {
        {0, 240.0, 29.0, 412.0},
        {1, 208.0, 29.0, 409.0},
        {2, 176.0, 28.0, 409.0},
    };

    // Left and right outer shafts with trampolines at uy = 261.
    layout.shafts = {
        {0, 6.0,   261.0, 28.0, 13.0,  false, 0.0,   true,  28.0},
        {1, 422.0, 261.0, 28.0, 427.0, true,  412.0, false, 0.0},
    };

    // Floor 0 doors: normal wooden door (opens right) and power microwave door (opens left).
    layout.doors = {
        {80.0,  232.0, false, true},
        {160.0, 232.0, true,  false},
    };

    // 10 items (5 pairs): Radio(100), TV(200), Computer(300), Painting(400), Safe(500).
    // Slot order determines score/blink evaluation order.
    layout.items = {
        {0, 0, 193.0, 240.0, 205.0, 228.0, 5.0, 2.0, 0.0,              0.0},                // Radio #1 (Floor 0)
        {0, 0, 201.0, 208.0, 213.0, 196.0, 5.0, 2.0, 0.0,              0.0},                // Radio #2 (Floor 1)
        {1, 1, 241.0, 240.0, 253.0, 228.0, 5.0, 2.0, 0.0,              0.0},                // TV #1 (Floor 0)
        {1, 1, 289.0, 240.0, 301.0, 228.0, 5.0, 2.0, 0.0,              0.0},                // TV #2 (Floor 0)
        {2, 2, 385.0, 240.0, 397.0, 228.0, 6.0, 2.0, 0.0,              0.0},                // Computer #1 (Floor 0)
        {2, 2, 393.0, 208.0, 405.0, 196.0, 5.0, 2.0, 0.0,              0.0},                // Computer #2 (Floor 1)
        {3, 3, 337.0, 240.0, 349.0, 228.0, 5.0, 2.0, 0.0,              0.0},                // Painting #1 (Floor 0)
        {3, 3, 345.0, 208.0, 357.0, 196.0, 5.0, 2.0, 0.0,              0.0},                // Painting #2 (Floor 1)
        {4, 4, 249.0, 208.0, 261.0, 196.0, 5.0, 2.0, 1.0 * kSimStepSec, 11.0 * kSimStepSec},  // Safe #2 (Floor 1)
        {4, 4, 297.0, 208.0, 309.0, 196.0, 5.0, 2.0, 0.0,              0.0},                // Safe #1 (Floor 1)
    };

    return layout;
}

MansionLayout make_round1_layout() {
    MansionLayout layout;
    layout.roof_image = "house/roof";
    layout.walls_image = "house/walls";
    layout.beam_image = "house/beam";
    layout.foundation_image = "house/foundation";
    layout.foundation_caps_image = "house/foundation_caps";
    layout.roof_uy = 24.0;
    layout.walls_uy = 64.0;
    layout.left_wall_wx = 0.0;
    layout.right_wall_wx = 448.0;
    layout.world_width = 480.0;
    layout.max_scroll_px = 232.0;

    // Top ceiling with central-right attic entry opening (wx 216..240) & verified power brackets:
    layout.beams = {
        {64.0,  8.0,   216.0, false, true,  {32.0, 80.0, 136.0, 168.0}, {}},
        {64.0,  240.0, 448.0, true,  false, {280.0, 312.0, 416.0},       {368.0}},
        {96.0,  32.0,  144.0, true,  true,  {},                          {80.0}},
        {96.0,  168.0, 288.0, true,  true,  {224.0},                     {}},
        {96.0,  312.0, 424.0, true,  true,  {368.0},                     {}},
        {128.0, 32.0,  144.0, true,  true,  {80.0},                      {}},
        {128.0, 168.0, 288.0, true,  true,  {224.0},                     {}},
        {128.0, 312.0, 424.0, true,  true,  {368.0},                     {}},
        {160.0, 32.0,  144.0, true,  true,  {80.0},                      {}},
        {160.0, 168.0, 288.0, true,  true,  {224.0},                     {}},
        {160.0, 312.0, 424.0, true,  true,  {368.0},                     {}},
        {192.0, 32.0,  144.0, true,  true,  {80.0},                      {}},
        {192.0, 168.0, 288.0, true,  true,  {224.0},                     {}},
        {192.0, 312.0, 424.0, true,  true,  {},                          {368.0}},
        {224.0, 32.0,  144.0, true,  true,  {},                          {80.0}},
        {224.0, 168.0, 288.0, true,  true,  {224.0},                     {}},
        {224.0, 312.0, 424.0, true,  true,  {368.0},                     {}},
    };

    // Ground-floor brick foundations below the 3 room columns + right outer extension (wx 456..480):
    layout.foundations = {
        {256.0, 32.0,  144.0, true,  true},
        {256.0, 168.0, 288.0, true,  true},
        {256.0, 312.0, 424.0, true,  true},
        {256.0, 456.0, 480.0, false, false},
    };

    // 18 walkable floor segments (6 levels x 3 room columns: left, middle, right):
    for (int f = 0; f < 6; ++f) {
        const double uy = 240.0 - static_cast<double>(f) * 32.0;
        layout.floors.push_back({f, uy, 26.0,  132.0});
        layout.floors.push_back({f, uy, 162.0, 276.0});
        layout.floors.push_back({f, uy, 306.0, 412.0});
    }

    // Four trampoline shafts (outer left/right + two interior shafts):
    layout.shafts = {
        {0, 6.0,   261.0, 28.0, 11.0,  false, 0.0,   true,  26.0},
        {1, 142.0, 261.0, 28.0, 147.0, true,  132.0, true,  162.0},
        {2, 286.0, 261.0, 28.0, 291.0, true,  276.0, true,  306.0},
        {3, 422.0, 261.0, 28.0, 427.0, true,  412.0, false, 0.0},
    };

    // Ten doors (24x24 swing bounding boxes across the 6 floors):
    layout.doors = {
        {352.0, 72.0,  true,  false},
        {80.0,  72.0,  false, true},
        {224.0, 104.0, false, true},
        {80.0,  104.0, true,  true},
        {352.0, 136.0, false, false},
        {208.0, 168.0, false, false},
        {80.0,  168.0, false, true},
        {352.0, 200.0, true,  false},
        {208.0, 232.0, false, false},
        {80.0,  232.0, true,  true},
    };

    // Ten stolen goods (5 pairs) ordered by evaluation priority:
    layout.items = {
        {0, 0, 385.0, 80.0,  397.0, 68.0,  6.0, 2.0, 0.0, 0.0},  // Radio #1
        {0, 0, 193.0, 176.0, 205.0, 164.0, 6.0, 2.0, 0.0, 0.0},  // Radio #2
        {1, 1, 246.0, 144.0, 258.0, 132.0, 6.0, 2.0, 0.0, 0.0},  // TV #1
        {1, 1, 339.0, 240.0, 351.0, 228.0, 6.0, 2.0, 0.0, 0.0},  // TV #2
        {2, 2, 65.0,  80.0,  77.0,  68.0,  6.0, 2.0, 0.0, 0.0},  // Computer #1
        {2, 2, 257.0, 240.0, 269.0, 228.0, 6.0, 2.0, 0.0, 0.0},  // Computer #2
        {3, 3, 182.0, 112.0, 194.0, 100.0, 6.0, 2.0, 0.0, 0.0},  // Painting #1
        {3, 3, 49.0,  240.0, 61.0,  228.0, 6.0, 2.0, 0.0, 0.0},  // Painting #2
        {4, 4, 390.0, 144.0, 402.0, 132.0, 6.0, 2.0, 0.0, 0.0},  // Safe #1
        {4, 4, 49.0,  144.0, 61.0,  132.0, 6.0, 2.0, 0.0, 0.0},  // Safe #2
    };

    return layout;
}

namespace {

// Door layout of each round in a 16-round cycle (rounds 1-16, then again from 17); empty = bonus round.
// {wx, uy, is_power, opens_right} with wx the left edge of the 24x24 swing box.
const std::array<std::vector<DoorDef>, 16> kRoundDoors = {{
    {  // Round 1
        {352.0, 72.0, true, false},
        {80.0, 72.0, false, true},
        {224.0, 104.0, false, true},
        {80.0, 104.0, true, true},
        {352.0, 136.0, false, false},
        {208.0, 168.0, false, false},
        {80.0, 168.0, false, true},
        {352.0, 200.0, true, false},
        {208.0, 232.0, false, false},
        {80.0, 232.0, true, true},
    },
    {  // Round 2
        {352.0, 72.0, true, false},
        {32.0, 72.0, false, true},
        {264.0, 104.0, false, false},
        {208.0, 136.0, false, false},
        {80.0, 136.0, true, true},
        {312.0, 168.0, false, true},
        {80.0, 168.0, false, true},
        {352.0, 232.0, true, false},
        {224.0, 232.0, false, true},
        {80.0, 232.0, true, true},
    },
    {},  // Round 3: bonus
    {  // Round 4
        {352.0, 72.0, false, false},
        {80.0, 72.0, true, true},
        {360.0, 104.0, true, false},
        {32.0, 104.0, false, true},
        {360.0, 200.0, true, false},
        {352.0, 232.0, false, false},
        {80.0, 232.0, true, true},
    },
    {  // Round 5
        {128.0, 72.0, false, true},
        {360.0, 104.0, true, false},
        {72.0, 104.0, true, true},
        {32.0, 168.0, false, true},
        {400.0, 168.0, false, false},
        {360.0, 200.0, true, false},
        {72.0, 200.0, true, true},
        {352.0, 232.0, false, false},
        {112.0, 232.0, false, false},
    },
    {  // Round 6
        {352.0, 72.0, true, false},
        {80.0, 72.0, true, true},
        {400.0, 104.0, false, false},
        {360.0, 136.0, false, false},
        {32.0, 104.0, false, true},
        {360.0, 200.0, true, false},
        {280.0, 232.0, false, true},
        {80.0, 232.0, true, true},
    },
    {},  // Round 7: bonus
    {  // Round 8
        {360.0, 72.0, false, false},
        {400.0, 104.0, false, false},
        {32.0, 104.0, false, true},
        {360.0, 136.0, true, false},
        {72.0, 136.0, false, true},
        {376.0, 168.0, false, true},
        {72.0, 168.0, true, true},
        {184.0, 200.0, true, true},
        {360.0, 232.0, false, false},
        {72.0, 232.0, true, true},
    },
    {  // Round 9
        {360.0, 72.0, true, false},
        {376.0, 104.0, true, true},
        {72.0, 136.0, false, true},
        {376.0, 200.0, false, true},
        {168.0, 200.0, true, false},
        {32.0, 200.0, false, true},
        {208.0, 232.0, false, false},
        {72.0, 232.0, true, true},
    },
    {  // Round 10
        {56.0, 104.0, true, false},
        {360.0, 104.0, true, false},
        {72.0, 136.0, false, true},
        {376.0, 168.0, false, true},
        {168.0, 200.0, true, false},
        {32.0, 200.0, false, true},
        {208.0, 232.0, true, false},
    },
    {},  // Round 11: bonus
    {  // Round 12
        {264.0, 72.0, false, false},
        {80.0, 72.0, true, true},
        {280.0, 104.0, true, true},
        {152.0, 136.0, true, false},
        {280.0, 168.0, false, true},
        {280.0, 232.0, false, true},
        {168.0, 232.0, true, true},
    },
    {  // Round 13
        {352.0, 72.0, true, false},
        {128.0, 72.0, true, true},
        {312.0, 104.0, false, false},
        {120.0, 136.0, false, true},
        {280.0, 168.0, true, true},
        {32.0, 168.0, false, true},
        {280.0, 232.0, false, true},
        {152.0, 232.0, true, false},
    },
    {  // Round 14
        {280.0, 72.0, true, true},
        {168.0, 72.0, true, true},
        {280.0, 168.0, true, true},
        {152.0, 200.0, true, false},
    },
    {},  // Round 15: bonus
    {  // Round 16
        {352.0, 72.0, false, false},
        {80.0, 72.0, false, true},
        {208.0, 104.0, true, false},
        {352.0, 136.0, false, false},
        {264.0, 136.0, false, false},
        {80.0, 136.0, false, true},
        {224.0, 168.0, true, true},
        {312.0, 200.0, false, true},
        {32.0, 200.0, false, true},
        {352.0, 232.0, true, false},
        {80.0, 232.0, true, true},
    },
}};

bool contains_wx(const std::vector<double>& xs, double wx) {
    for (double x : xs) {
        if (std::abs(x - wx) < 0.5) {
            return true;
        }
    }
    return false;
}

void remove_wx(std::vector<double>& xs, double wx) {
    xs.erase(
        std::remove_if(xs.begin(), xs.end(), [&](double x) { return std::abs(x - wx) < 0.5; }),
        xs.end());
}

void rebuild_beam_notches(MansionLayout& layout) {
    for (BeamSpan& b : layout.beams) {
        b.notches.clear();
        b.power_notches.clear();
    }
    for (const DoorDef& d : layout.doors) {
        const double hinge_wx = d.opens_right ? d.wx : (d.wx + 16.0);
        const double ceil_uy = d.uy - 8.0;
        const double floor_uy = d.uy + 24.0;
        for (BeamSpan& b : layout.beams) {
            if (hinge_wx < b.x_left + 8.0 || hinge_wx >= b.x_right - 8.0) {
                continue;
            }
            if (std::abs(b.uy - ceil_uy) < 0.5) {
                if (d.is_power) {
                    remove_wx(b.notches, hinge_wx);
                    if (!contains_wx(b.power_notches, hinge_wx)) {
                        b.power_notches.push_back(hinge_wx);
                    }
                } else if (!contains_wx(b.power_notches, hinge_wx)
                           && !contains_wx(b.notches, hinge_wx)) {
                    b.notches.push_back(hinge_wx);
                }
            } else if (std::abs(b.uy - floor_uy) < 0.5) {
                if (!contains_wx(b.power_notches, hinge_wx)
                    && !contains_wx(b.notches, hinge_wx)) {
                    b.notches.push_back(hinge_wx);
                }
            }
        }
    }
}

}  // namespace

MansionLayout make_round_layout(int round_number) {
    const int ord = normal_round_ordinal(round_number);
    if (ord <= 1) {
        return make_round1_layout();
    }

    MansionLayout layout = make_round1_layout();

    const std::vector<DoorDef>& round_doors = kRoundDoors[static_cast<std::size_t>((round_number - 1) & 15)];
    if (!round_doors.empty()) {
        layout.doors = round_doors;
    }

    if (ord == 2) {
        layout.roof_image = "house/roof_green";
        rebuild_beam_notches(layout);
        return layout;
    }

    const int cycle_idx = ord - 3;
    const int color_idx = cycle_idx % 3;
    // Rounds 8-10 of each 16: the roof with a bell tower over each outer shaft.
    const int cycle_pos = (round_number - 1) & 15;
    const bool bell_round = cycle_pos >= 7 && cycle_pos <= 9;
    const bool has_attic = bell_round || (cycle_idx % 6) < 3;

    if (has_attic) {
        static constexpr std::array<const char*, 3> kAtticRoofs = {
            "house/roof_attic_blue",
            "house/roof_attic_red",
            "house/roof_attic_green",
        };
        layout.roof_image = kAtticRoofs[static_cast<std::size_t>(color_idx)];
        layout.beams[0] = {64.0, 32.0, 216.0, true, true, {}, {}};
        layout.beams[1] = {64.0, 240.0, 424.0, true, true, {}, {}};
        layout.floors.push_back({6, 48.0, 26.0, 412.0});
        layout.num_floor_levels = 7;
        layout.shafts[0].ceiling_bounce_uy = 44.0;
        layout.shafts[3].ceiling_bounce_uy = 44.0;
        if (bell_round) {
            static constexpr std::array<const char*, 3> kBellRoofs = {
                "house/roof_bell_blue",
                "house/roof_bell_red",
                "house/roof_bell_green",
            };
            layout.roof_image = kBellRoofs[static_cast<std::size_t>((cycle_pos + 1) & 3)];
            layout.bells = {{12.0, 48.0}, {428.0, 48.0}};
        }
    } else {
        static constexpr std::array<const char*, 3> kClassicRoofs = {
            "house/roof_blue",
            "house/roof",
            "house/roof_green",
        };
        layout.roof_image = kClassicRoofs[static_cast<std::size_t>(color_idx)];
    }

    // Rounds 12-14 of each 16: two trap floors. Each is given by its tile cell
    // (column x 32 + row, column counted from the world's right edge).
    if (cycle_pos >= 11 && cycle_pos <= 13) {
        static constexpr std::array<std::array<int, 2>, 3> kTrapCells = {{
            {0x028A, 0x0696},
            {0x0192, 0x0512},
            {0x02AE, 0x0632},
        }};
        for (int cell : kTrapCells[static_cast<std::size_t>(cycle_pos - 11)]) {
            layout.trap_floors.push_back({58 - cell / 32, 8.0 * (cell % 32)});
        }
    }

    rebuild_beam_notches(layout);
    return layout;
}

}  // namespace mappy
