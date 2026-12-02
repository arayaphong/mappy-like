#include "world/mansion_layout.hpp"

namespace mappy {

MansionLayout make_howto_layout() {
    MansionLayout layout;
    layout.bg_image = "house_howto_bg";
    layout.roof_image = "house_howto_roof";
    layout.bg_uy = 64.0;
    layout.roof_uy = 24.0;
    layout.world_width = 480.0;
    layout.max_scroll_px = 232.0;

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

}  // namespace mappy
