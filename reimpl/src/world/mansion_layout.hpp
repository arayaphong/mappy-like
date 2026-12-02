#ifndef MAPPY_REIMPL_WORLD_MANSION_LAYOUT_HPP
#define MAPPY_REIMPL_WORLD_MANSION_LAYOUT_HPP

#include <string>
#include <vector>

namespace mappy {

struct FloorSegment {
    int floor_index = 0;  // 0 = bottom (uy=240), 1 = middle (uy=208), 2 = upper (uy=176), ...
    double uy = 240.0;
    double x_min = 29.0;
    double x_max = 412.0;
};

struct TrampolineShaftDef {
    int id = 0;
    double tramp_wx = 6.0;
    double tramp_uy = 261.0;
    double tramp_w = 28.0;
    double actor_center_wx = 13.0;  // Mappy's world_x while falling/bouncing in this shaft
    bool opens_right_from_floor = true;  // true if shaft is left of floors (bounce right onto floor)
    double floor_ledge_wx = 28.0;        // world_x on floor where Mappy hops off / lands
};

struct DoorDef {
    double wx = 80.0;
    double uy = 232.0;
    bool is_power = false;
    bool opens_right = true;
};

struct ItemDef {
    int item_type = 0;  // 0=Radio, 1=TV, 2=Computer, 3=Painting, 4=Safe
    int pair_id = 0;
    double wx = 0.0;
    double uy = 0.0;
    double score_wx = 0.0;
    double score_uy = 0.0;
    double pickup_left_ext = 5.0;
    double pickup_right_ext = 2.0;
    double blink_delay_frames = 0.0;
    int mult_phase_frames = 0;
};

struct MansionLayout {
    std::string bg_image;
    std::string roof_image;
    double bg_uy = 64.0;
    double roof_uy = 24.0;
    double world_width = 480.0;
    double max_scroll_px = 232.0;
    std::vector<FloorSegment> floors;
    std::vector<TrampolineShaftDef> shafts;
    std::vector<DoorDef> doors;
    std::vector<ItemDef> items;
};

// Build the 3-floor attract `howto` mansion layout (with 2 shafts, 2 doors, 10 items).
MansionLayout make_howto_layout();

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MANSION_LAYOUT_HPP
