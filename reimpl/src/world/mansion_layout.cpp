#include "world/mansion_layout.hpp"

namespace mappy {

MansionLayout make_howto_layout() {
    MansionLayout layout;
    layout.roof_image = "house_roof";
    layout.walls_image = "house_walls";
    layout.beam_image = "house_beam";
    layout.foundation_image = "house_foundation";
    layout.foundation_caps_image = "house_foundation_caps";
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
        {0, 6.0,   261.0, 28.0, 13.0,  true,  28.0},
        {1, 422.0, 261.0, 28.0, 427.0, false, 412.0},
    };

    // Floor 0 doors: normal wooden door (opens right) and power microwave door (opens left).
    layout.doors = {
        {80.0,  232.0, false, true},
        {160.0, 232.0, true,  false},
    };

    // 10 items (5 pairs): Radio(100), TV(200), Computer(300), Painting(400), Safe(500).
    // Slot order determines score/blink evaluation order.
    layout.items = {
        {0, 0, 193.0, 240.0, 205.0, 228.0, 5.0, 2.0, 0.0,  0},  // Radio #1 (Floor 0)
        {0, 0, 201.0, 208.0, 213.0, 196.0, 5.0, 2.0, 0.0,  0},  // Radio #2 (Floor 1)
        {1, 1, 241.0, 240.0, 253.0, 228.0, 5.0, 2.0, 0.0,  0},  // TV #1 (Floor 0)
        {1, 1, 289.0, 240.0, 301.0, 228.0, 5.0, 2.0, 0.0,  0},  // TV #2 (Floor 0)
        {2, 2, 385.0, 240.0, 397.0, 228.0, 6.0, 2.0, 0.0,  0},  // Computer #1 (Floor 0)
        {2, 2, 393.0, 208.0, 405.0, 196.0, 5.0, 2.0, 0.0,  0},  // Computer #2 (Floor 1)
        {3, 3, 337.0, 240.0, 349.0, 228.0, 5.0, 2.0, 0.0,  0},  // Painting #1 (Floor 0)
        {3, 3, 345.0, 208.0, 357.0, 196.0, 5.0, 2.0, 0.0,  0},  // Painting #2 (Floor 1)
        {4, 4, 249.0, 208.0, 261.0, 196.0, 5.0, 2.0, 1.0, 11},  // Safe #2 (Floor 1)
        {4, 4, 297.0, 208.0, 309.0, 196.0, 5.0, 2.0, 0.0,  0},  // Safe #1 (Floor 1)
    };

    return layout;
}

MansionLayout make_round1_layout() {
    MansionLayout layout;
    layout.roof_image = "house_roof";
    layout.walls_image = "house_walls";
    layout.beam_image = "house_beam";
    layout.foundation_image = "house_foundation";
    layout.foundation_caps_image = "house_foundation_caps";
    layout.roof_uy = 24.0;
    layout.walls_uy = 64.0;
    layout.left_wall_wx = 0.0;
    layout.right_wall_wx = 448.0;
    layout.world_width = 480.0;
    layout.max_scroll_px = 232.0;

    // Top ceiling with central-right attic entry opening (wx 216..240):
    layout.beams.push_back({64.0, 8.0,   216.0, false, true,  {32.0, 80.0, 136.0, 168.0}, {}});
    layout.beams.push_back({64.0, 240.0, 448.0, true,  false, {280.0, 312.0, 416.0}, {368.0}});

    // Five upper/middle floors split across 3 room columns (left 32..144, mid 168..288, right 312..424):
    for (double uy : {96.0, 128.0, 160.0, 192.0, 224.0}) {
        layout.beams.push_back({uy, 32.0,  144.0, true, true, {80.0},  {}});
        layout.beams.push_back({uy, 168.0, 288.0, true, true, {224.0}, {}});
        layout.beams.push_back({uy, 312.0, 424.0, true, true, {368.0}, {}});
    }

    // Ground-floor brick foundations below the 3 room columns:
    layout.foundations = {
        {256.0, 32.0,  144.0},
        {256.0, 168.0, 288.0},
        {256.0, 312.0, 424.0},
    };

    // Four trampoline shafts (outer left/right + two interior shafts):
    layout.shafts = {
        {0, 6.0,   261.0, 28.0, 13.0,  true,  28.0},
        {1, 142.0, 261.0, 28.0, 149.0, false, 140.0},
        {2, 286.0, 261.0, 28.0, 293.0, false, 284.0},
        {3, 422.0, 261.0, 28.0, 427.0, false, 412.0},
    };

    return layout;
}

}  // namespace mappy
