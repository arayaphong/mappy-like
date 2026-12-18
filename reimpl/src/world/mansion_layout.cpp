#include "world/mansion_layout.hpp"

#include "core/constants.hpp"
#include "world/round_difficulty.hpp"
#include "world/trampoline.hpp"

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
        {0, 0, 193.0, 240.0, 205.0, 228.0, 5.0, 2.0},                // Radio #1 (Floor 0)
        {0, 0, 201.0, 208.0, 213.0, 196.0, 5.0, 2.0},                // Radio #2 (Floor 1)
        {1, 1, 241.0, 240.0, 253.0, 228.0, 5.0, 2.0},                // TV #1 (Floor 0)
        {1, 1, 289.0, 240.0, 301.0, 228.0, 5.0, 2.0},                // TV #2 (Floor 0)
        {2, 2, 385.0, 240.0, 397.0, 228.0, 6.0, 2.0},                // Computer #1 (Floor 0)
        {2, 2, 393.0, 208.0, 405.0, 196.0, 5.0, 2.0},                // Computer #2 (Floor 1)
        {3, 3, 337.0, 240.0, 349.0, 228.0, 5.0, 2.0},                // Painting #1 (Floor 0)
        {3, 3, 345.0, 208.0, 357.0, 196.0, 5.0, 2.0},                // Painting #2 (Floor 1)
        {4, 4, 249.0, 208.0, 261.0, 196.0, 5.0, 2.0},  // Safe #2 (Floor 1)
        {4, 4, 297.0, 208.0, 309.0, 196.0, 5.0, 2.0},                // Safe #1 (Floor 1)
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
        {0, 0, 385.0, 80.0,  397.0, 68.0,  6.0, 2.0},  // Radio #1
        {0, 0, 193.0, 176.0, 205.0, 164.0, 6.0, 2.0},  // Radio #2
        {1, 1, 246.0, 144.0, 258.0, 132.0, 6.0, 2.0},  // TV #1
        {1, 1, 339.0, 240.0, 351.0, 228.0, 6.0, 2.0},  // TV #2
        {2, 2, 65.0,  80.0,  77.0,  68.0,  6.0, 2.0},  // Computer #1
        {2, 2, 257.0, 240.0, 269.0, 228.0, 6.0, 2.0},  // Computer #2
        {3, 3, 182.0, 112.0, 194.0, 100.0, 6.0, 2.0},  // Painting #1
        {3, 3, 49.0,  240.0, 61.0,  228.0, 6.0, 2.0},  // Painting #2
        {4, 4, 390.0, 144.0, 402.0, 132.0, 6.0, 2.0},  // Safe #1
        {4, 4, 49.0,  144.0, 61.0,  132.0, 6.0, 2.0},  // Safe #2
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

// Floor map of each house, rows 6, 10, ..., 26 (row r is the floor at uy 8r, its beam is
// drawn at uy 8r + 16), one character a tile column from the world's left edge:
//   '.' empty   '#' floor   '=' floor with a notch   'x' left end   '*' right end
//   '|' plain wall   'j' wall joint   'h' attic hatch (rounds 8-10)
// Columns 0 and 56 are the outer walls; rows 10-26 leave them empty and the walls show.
using HouseRows = std::array<const char*, 6>;

constexpr HouseRows kHouseA = {{
    "j###=#####=######=###=####*...x####=###=######=#####=###j...",
    "....x#####=######*...x######=######*...x######=#####*.......",
    "....x#####=######*...x######=######*...x######=#####*.......",
    "....x#####=######*...x######=######*...x######=#####*.......",
    "....x#####=######*...x######=######*...x######=#####*.......",
    "....x#####=######*...x######=######*...x######=#####*.......",
}};
constexpr HouseRows kHouseB = {{
    "|...x#####=#####=####=####*...x####=####=#####=#####*...|...",
    "....x####=####=###=#######*...x#######=###=####=####*.......",
    "....x####=####*...x#######*...x#######*...x####=####*.......",
    "....x####=####*...x#######=###=#######*...x####=####*.......",
    "....x####=####*...x#######*...x#######*...x####=####*.......",
    "....x#####=#####=####=####*...x####=####=#####=#####*.......",
}};
constexpr HouseRows kHouseC = {{
    "|...x####=####*...x########hhh########*...x####=####*...|...",
    "....x####=####*...x###################*...x####=####*.......",
    "....x####=####*...x###################*...x####=####*.......",
    "....x####=####*...x###################*...x####=####*.......",
    "....x####=####*...x####=##############*...x####=####*.......",
    "....x####=####*...x#########=#########*...x####=####*.......",
}};
constexpr HouseRows kHouseD = {{
    "|...x#####=#####=####=####*...x####=####=#####=#####*...|...",
    "....x######=###=#####=####*...x####=#####=###=######*.......",
    "....x######*...x#####=####*...x####=#####*...x######*.......",
    "j###=######*...x#####=####*...x####=#####*...x######=###j...",
    "....x######*...x#####=####*...x####=#####*...x######*.......",
    "....x######*...x#####=####*...x####=#####*...x######*.......",
}};

// A trampoline: its shape (0 posts on both sides, 1 on the ground floor, 2 against the
// left wall, 3 against the right wall), the column of its left post and its floor row.
// Its body fills the three columns right of the post.
struct HouseTrampoline {
    int type;
    int column;
    int row;
};

const std::vector<HouseTrampoline>& round_trampolines(int cycle_pos) {
    static const std::vector<HouseTrampoline> kA = {{1, 52, 30}, {1, 35, 30}, {1, 17, 30}, {1, 0, 30}};
    static const std::vector<HouseTrampoline> kA2 = {
        {3, 52, 14}, {1, 52, 30}, {1, 35, 30}, {1, 17, 30}, {2, 0, 22}, {1, 0, 30}};
    static const std::vector<HouseTrampoline> kB = {
        {1, 52, 30}, {0, 38, 22}, {0, 26, 14}, {1, 26, 30}, {0, 14, 22}, {1, 0, 30}};
    static const std::vector<HouseTrampoline> kC8 = {
        {1, 52, 30}, {1, 38, 30}, {0, 26, 14}, {0, 26, 18}, {0, 26, 22}, {1, 14, 30}, {1, 0, 30}};
    static const std::vector<HouseTrampoline> kC = {
        {1, 52, 30}, {1, 38, 30}, {0, 26, 14}, {0, 26, 22}, {1, 14, 30}, {1, 0, 30}};
    static const std::vector<HouseTrampoline> kD = {
        {3, 52, 14}, {1, 52, 30}, {0, 41, 26}, {1, 26, 30}, {0, 11, 26}, {2, 0, 14}, {1, 0, 30}};
    static const std::vector<HouseTrampoline> kD13 = {
        {3, 52, 14}, {1, 52, 30}, {0, 41, 26}, {1, 26, 30}, {0, 26, 18}, {0, 11, 26}, {2, 0, 14}, {1, 0, 30}};
    switch (cycle_pos) {
        case 1: return kA2;
        case 3: case 4: case 5: return kB;
        case 7: return kC8;
        case 8: case 9: return kC;
        case 11: case 13: return kD;
        case 12: return kD13;
        default: return kA;
    }
}

const HouseRows& round_house(int cycle_pos) {
    if (cycle_pos >= 3 && cycle_pos <= 5) {
        return kHouseB;
    }
    if (cycle_pos >= 7 && cycle_pos <= 9) {
        return kHouseC;
    }
    if (cycle_pos >= 11 && cycle_pos <= 13) {
        return kHouseD;
    }
    return kHouseA;
}

constexpr int kCols = 60;
constexpr int kRows = 32;
constexpr int kLeftWallCol = 0;
constexpr int kRightWallCol = 56;

bool is_floor_char(char c) {
    return c == '#' || c == '=' || c == 'x' || c == '*' || c == 'h' || c == 'L' || c == 'R' || c == 'f';
}

// A shaft column is closed at a row by anything but an empty tile: floor, or the body of
// another trampoline above (measured: rising from the bottom of round 2's left shaft turns
// back under the trampoline at row 22).
bool closes_shaft(char c) {
    return c != '.';
}

double col_wx(int col) {
    return 8.0 * static_cast<double>(col);
}

double row_uy(int row) {
    return 8.0 * static_cast<double>(row);
}

// Build the architecture of one house: beams, foundations, floors, shafts and extra tiles.
// Doors, items, bells and trap floors are set by the caller.
void build_house(MansionLayout& layout, const HouseRows& house,
                 const std::vector<HouseTrampoline>& tramps) {
    std::array<std::array<char, kCols>, kRows> grid{};
    for (auto& row : grid) {
        row.fill('.');
    }
    for (int k = 0; k < 6; ++k) {
        for (int c = 0; c < kCols; ++c) {
            grid[static_cast<std::size_t>(6 + 4 * k)][static_cast<std::size_t>(c)] = house[static_cast<std::size_t>(k)][c];
        }
    }
    // Ground floor: foundation everywhere but over the ground-floor trampolines.
    for (int c = 0; c < kCols; ++c) {
        grid[30][static_cast<std::size_t>(c)] = 'f';
    }
    const auto static_grid = grid;
    for (const HouseTrampoline& t : tramps) {
        auto& row = grid[static_cast<std::size_t>(t.row)];
        row[static_cast<std::size_t>(t.column)] = 'L';
        for (int k = 1; k <= 3; ++k) {
            row[static_cast<std::size_t>(t.column + k)] = 'T';
        }
        row[static_cast<std::size_t>(t.column + 4)] = 'R';
    }
    auto at = [&](int row, int col) { return grid[static_cast<std::size_t>(row)][static_cast<std::size_t>(col)]; };

    // Beams (rows 6-26): runs of floor tiles, split by trampolines; their ends are capped
    // where the map has an end tile.
    layout.beams.clear();
    layout.overlays.clear();
    for (int row = 6; row <= 26; row += 4) {
        int c = 0;
        while (c < kCols) {
            const char ch = at(row, c);
            if (ch == 'L' || ch == 'R' || !is_floor_char(ch)) {
                ++c;
                continue;
            }
            const int a = c;
            while (c < kCols && is_floor_char(at(row, c)) && at(row, c) != 'L' && at(row, c) != 'R') {
                ++c;
            }
            const int b = c - 1;
            BeamSpan beam;
            beam.uy = row_uy(row) + 16.0;
            beam.x_left = col_wx(a);
            beam.x_right = col_wx(b + 1);
            beam.has_left_cap = at(row, a) == 'x';
            beam.has_right_cap = at(row, b) == '*';
            for (int k = a; k <= b; ++k) {
                if (at(row, k) == '=') {
                    beam.notches.push_back(col_wx(k));
                } else if (at(row, k) == 'h') {
                    layout.overlays.push_back({col_wx(k), beam.uy, 7});
                }
            }
            layout.beams.push_back(std::move(beam));
        }
        // Wall pieces that differ from the plain wall picture (a joint on row 6, plain on rows 10-26).
        for (int col : {kLeftWallCol, kRightWallCol}) {
            const char ch = static_grid[static_cast<std::size_t>(row)][static_cast<std::size_t>(col)];
            const char plain = (row == 6) ? 'j' : '.';
            if (ch == plain) {
                continue;
            }
            if (ch == 'j') {
                layout.overlays.push_back({col_wx(col), row_uy(row) + 16.0, col == kLeftWallCol ? 4 : 5});
            } else if (ch == '|') {
                layout.overlays.push_back({col_wx(col), row_uy(row) + 16.0, 6});
            }
        }
    }

    // Foundations (row 30): runs between the ground-floor trampolines, capped by their posts;
    // the walls' own columns are part of the wall picture.
    layout.foundations.clear();
    {
        int c = 0;
        while (c < kCols) {
            if (at(30, c) == 'T' || c == kLeftWallCol || c == kRightWallCol) {
                ++c;
                continue;
            }
            const int a = c;
            while (c < kCols && at(30, c) != 'T' && c != kRightWallCol) {
                ++c;
            }
            const int b = c - 1;
            layout.foundations.push_back({row_uy(30) + 16.0, col_wx(a), col_wx(b + 1),
                                          at(30, a) == 'R', at(30, b) == 'L'});
        }
    }

    // Shafts: one per trampoline, open upwards until plain floor closes the column.
    std::vector<HouseTrampoline> sorted = tramps;
    std::sort(sorted.begin(), sorted.end(), [](const HouseTrampoline& l, const HouseTrampoline& r) {
        return l.column != r.column ? l.column < r.column : l.row < r.row;
    });
    layout.shafts.clear();
    int top_row = 30;
    for (const HouseTrampoline& t : sorted) {
        const int g = t.column + 1;
        int row = t.row;
        int ceiling_row = 2;
        int top = t.row;
        bool left = false;
        bool right = false;
        while (row >= 6) {
            if (row != t.row) {
                bool closed = false;
                for (int k = 0; k < 3; ++k) {
                    closed = closed || closes_shaft(at(row, g + k));
                }
                if (closed) {
                    ceiling_row = row;
                    break;
                }
            }
            top = row;
            left = left || (g - 1 > kLeftWallCol && is_floor_char(at(row, g - 1)));
            right = right || (g + 3 < kRightWallCol && is_floor_char(at(row, g + 3)));
            row -= 4;
        }
        top_row = std::min(top_row, top);
        TrampolineShaftDef sh;
        sh.id = static_cast<int>(layout.shafts.size());
        sh.tramp_wx = col_wx(t.column) + 6.0;
        sh.tramp_uy = row_uy(t.row) + 21.0;
        sh.tramp_w = 28.0;
        sh.actor_center_wx = col_wx(t.column) + 11.0;
        sh.has_left_floors = left;
        sh.left_ledge_wx = left ? col_wx(g) - 12.0 : 0.0;
        sh.has_right_floors = right;
        sh.right_ledge_wx = right ? col_wx(g) + 18.0 : 0.0;
        const bool open_gable_ceiling = ceiling_row == 2 &&
            (&house == &kHouseD || (&house == &kHouseC && (t.column <= 2 || t.column >= 50)));
        sh.ceiling_bounce_uy = open_gable_ceiling
            ? 40.0 : (row_uy(ceiling_row) + 28.0);
        sh.bottom_floor_uy = row_uy(t.row);
        sh.top_floor_uy = row_uy(top);
        sh.plain_beam_during_build = t.type == 0;
        for (int k = 0; k <= 4; ++k) {
            sh.plain_beam_during_build = sh.plain_beam_during_build
                && is_floor_char(static_grid[static_cast<std::size_t>(t.row)][static_cast<std::size_t>(t.column + k)]);
        }
        layout.shafts.push_back(sh);
        if (t.type != 1) {
            static constexpr std::array<std::array<int, 2>, 4> kPostFrames = {{{0, 1}, {0, 1}, {2, 1}, {0, 3}}};
            const auto& pf = kPostFrames[static_cast<std::size_t>(t.type)];
            layout.overlays.push_back({col_wx(t.column), row_uy(t.row) + 16.0, pf[0], true});
            layout.overlays.push_back({col_wx(t.column + 4), row_uy(t.row) + 16.0, pf[1], true});
        }
    }
    layout.entry_shaft = 0;
    for (const TrampolineShaftDef& sh : layout.shafts) {
        const TrampolineShaftDef& best = layout.shafts[static_cast<std::size_t>(layout.entry_shaft)];
        if (sh.bottom_floor_uy > best.bottom_floor_uy
            || (sh.bottom_floor_uy == best.bottom_floor_uy && sh.tramp_wx > best.tramp_wx)) {
            layout.entry_shaft = sh.id;
        }
    }

    // Floors: every row some shaft is open to, split at the shafts' columns.
    layout.floors.clear();
    int level = 0;
    for (int row = 30; row >= top_row; row -= 4, ++level) {
        int c = kLeftWallCol + 1;
        while (c < kRightWallCol) {
            const char ch = at(row, c);
            if (ch == 'T' || !is_floor_char(ch)) {
                ++c;
                continue;
            }
            const int a = c;
            while (c < kRightWallCol && at(row, c) != 'T' && is_floor_char(at(row, c))) {
                ++c;
            }
            const int b = c - 1;
            // A floor that runs into a wall stops short of it (measured: 6 and 434).
            const double x_min = (a == kLeftWallCol + 1) ? 6.0 : col_wx(a) - 6.0;
            const double x_max = (b == kRightWallCol - 1) ? 434.0 : col_wx(b + 1) - 12.0;
            layout.floors.push_back({level, row_uy(row), x_min, x_max});
        }
    }
    layout.num_floor_levels = level;
    layout.top_floor_uy = row_uy(top_row);
    layout.bottom_floor_uy = row_uy(30);
}

// Power doors put a bracket in the beam above their hinge.
void add_power_notches(MansionLayout& layout) {
    for (BeamSpan& b : layout.beams) {
        b.power_notches.clear();
    }
    for (const DoorDef& d : layout.doors) {
        if (!d.is_power) {
            continue;
        }
        const double hinge_wx = d.opens_right ? d.wx : (d.wx + 16.0);
        for (BeamSpan& b : layout.beams) {
            if (std::abs(b.uy - (d.uy - 8.0)) < 0.5 && hinge_wx >= b.x_left && hinge_wx < b.x_right) {
                b.notches.erase(std::remove_if(b.notches.begin(), b.notches.end(),
                                               [&](double x) { return std::abs(x - hinge_wx) < 0.5; }),
                                b.notches.end());
                b.power_notches.push_back(hinge_wx);
            }
        }
    }
}

}  // namespace

bool shaft_serves_floor(const TrampolineShaftDef& shaft, double uy) {
    return uy >= shaft.top_floor_uy - 2.0 && uy <= shaft.bottom_floor_uy + 2.0;
}

TrampolineShaftDef effective_rise_shaft(const MansionLayout& layout,
                                        std::size_t shaft_idx,
                                        const std::vector<Trampoline>& trampolines) {
    TrampolineShaftDef merged = layout.shafts[shaft_idx];
    while (true) {
        const TrampolineShaftDef* upper = nullptr;
        for (std::size_t i = 0; i < layout.shafts.size() && i < trampolines.size(); ++i) {
            if (!trampolines[i].is_broken()) {
                continue;
            }
            const TrampolineShaftDef& cand = layout.shafts[i];
            if (std::abs(cand.actor_center_wx - merged.actor_center_wx) <= 3.0
                && std::abs(cand.bottom_floor_uy - (merged.top_floor_uy - 32.0)) <= 2.0) {
                upper = &cand;
                break;
            }
        }
        if (upper == nullptr) {
            break;
        }
        merged.ceiling_bounce_uy = upper->ceiling_bounce_uy;
        merged.top_floor_uy = upper->top_floor_uy;
        if (upper->has_left_floors) {
            merged.has_left_floors = true;
            merged.left_ledge_wx = upper->left_ledge_wx;
        }
        if (upper->has_right_floors) {
            merged.has_right_floors = true;
            merged.right_ledge_wx = upper->right_ledge_wx;
        }
    }
    return merged;
}

double drop_landing_uy(const MansionLayout& layout, double wx, double from_uy, std::size_t& shaft_out) {
    double best = -1.0;
    for (const FloorSegment& f : layout.floors) {
        if (f.uy + 1e-6 >= from_uy && wx >= f.x_min - 1e-6 && wx <= f.x_max + 1e-6
            && (best < 0.0 || f.uy < best)) {
            best = f.uy;
        }
    }
    double best_shaft_top = 1e9;
    for (const TrampolineShaftDef& s : layout.shafts) {
        if (std::abs(wx - s.actor_center_wx) <= s.tramp_w * 0.5 && s.bottom_floor_uy + 1e-6 >= from_uy
            && s.top_floor_uy < best_shaft_top && (best < 0.0 || s.bottom_floor_uy < best)) {
            best_shaft_top = s.top_floor_uy;
            shaft_out = static_cast<std::size_t>(s.id);
        }
    }
    return best_shaft_top < 1e9 ? -1.0 : best;
}

MansionLayout make_round_layout(int round_number) {
    MansionLayout layout = make_round1_layout();
    const int cycle_pos = (round_number - 1) & 15;

    const std::vector<DoorDef>& round_doors = kRoundDoors[static_cast<std::size_t>(cycle_pos)];
    if (!round_doors.empty()) {
        layout.doors = round_doors;
    }
    build_house(layout, round_house(cycle_pos), round_trampolines(cycle_pos));

    // Roof: one picture a house, in colour 4 (blue), 5 (red) or 6 (green) by the round.
    static constexpr std::array<std::array<const char*, 3>, 4> kRoofs = {{
        {"house/roof_blue", "house/roof", "house/roof_green"},
        {"house/roof_attic_blue", "house/roof_attic_red", "house/roof_attic_green"},
        {"house/roof_bell_blue", "house/roof_bell_red", "house/roof_bell_green"},
        {"house/roof_twin_blue", "house/roof_twin_red", "house/roof_twin_green"},
    }};
    const int house_idx = ((cycle_pos + 1) >> 2) & 3;
    const int colour = (cycle_pos + 1) & 3;
    layout.roof_image = kRoofs[static_cast<std::size_t>(house_idx)][static_cast<std::size_t>(colour < 3 ? colour : 0)];
    // Only the twin roof reaches into the row above (its tower tips).
    layout.roof_top_image = (house_idx == 3) ? layout.roof_image + "_top" : std::string();

    // Rounds 8-10 of each 16: a bell hangs above each outer shaft.
    if (cycle_pos >= 7 && cycle_pos <= 9) {
        layout.bells = {{12.0, 48.0}, {428.0, 48.0}};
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

    add_power_notches(layout);
    return layout;
}

}  // namespace mappy
