#ifndef MAPPY_REIMPL_WORLD_MANSION_LAYOUT_HPP
#define MAPPY_REIMPL_WORLD_MANSION_LAYOUT_HPP

#include <string>
#include <vector>

namespace mappy {

struct FloorSegment {
    int floor_index = 0;  // 0 = bottom (uy=240), 1 = uy=208, 2 = uy=176, ...
    double uy = 240.0;
    double x_min = 29.0;
    double x_max = 412.0;
};

struct TrampolineShaftDef {
    int id = 0;
    double tramp_wx = 6.0;
    double tramp_uy = 261.0;
    double tramp_w = 28.0;
    double actor_center_wx = 13.0;       // Mappy's world_x while falling/bouncing in this shaft
    bool has_left_floors = false;        // shaft has walkable floors on its left (hop right in, exit left out)
    double left_ledge_wx = 0.0;          // left floor edge wx triggering HopOffLedge
    bool has_right_floors = false;       // shaft has walkable floors on its right (hop left in, exit right out)
    double right_ledge_wx = 0.0;         // right floor edge wx triggering HopOffLedge
    double ceiling_bounce_uy = 76.0;     // top rebound height in this shaft (44.0 when open into attic)
    double bottom_floor_uy = 240.0;      // floor this trampoline lies in (the lowest floor it serves)
    double top_floor_uy = 80.0;          // highest floor this shaft is open to
    bool plain_beam_during_build = false; // free-standing and its map row was continuous floor
};

struct BeamSpan {
    double uy = 192.0;
    double x_left = 32.0;
    double x_right = 424.0;
    bool has_left_cap = true;
    bool has_right_cap = true;
    std::vector<double> notches;        // world_x of normal 8x8 ceiling/floor notches (frame 2)
    std::vector<double> power_notches;  // world_x of wide 8x8 power-door brackets (frame 4)
};

struct FoundationSpan {
    double uy = 256.0;
    double x_left = 32.0;
    double x_right = 424.0;
    bool has_left_cap = true;
    bool has_right_cap = true;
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
};

// A bell hanging above an outer shaft (rounds 8-10), in the cats' world coordinates.
struct BellDef {
    double wx = 0.0;
    double uy = 48.0;
};

// A trap floor (rounds 12-14): its left tile's world column (the right one is column + 1)
// and the floor it lies in.
struct TrapFloorDef {
    int column = 0;
    double uy = 176.0;
};

// One 8x8 piece of `MansionLayout::extra_tiles_image` drawn over the walls and beams
// (trampoline posts above the ground floor, wall joints, the rounds 8-10 attic hatch).
struct TileOverlay {
    double wx = 0.0;
    double uy = 0.0;
    int frame = 0;
    bool trampoline_post = false;  // drawn with the trampolines, after the floors and walls
};

struct MansionLayout {
    // Reusable architectural asset basenames in `assets/`:
    std::string roof_image = "house/roof";
    std::string roof_top_image;  // the row above the roof (the twin roof's tower tips), if any
    std::string walls_image = "house/walls";
    std::string beam_image = "house/beam";
    std::string foundation_image = "house/foundation";
    std::string foundation_caps_image = "house/foundation_caps";
    std::string extra_tiles_image = "house/extra_tiles";

    double roof_uy = 24.0;
    double walls_uy = 64.0;
    double left_wall_wx = 0.0;
    double right_wall_wx = 448.0;
    double world_width = 480.0;
    double max_scroll_px = 232.0;
    int num_floor_levels = 6;
    double top_floor_uy = 80.0;     // highest walkable floor (48.0 with an attic)
    double bottom_floor_uy = 240.0;
    int entry_shaft = 3;            // shaft Mappy hops into from the entry doorway

    std::vector<BeamSpan> beams;
    std::vector<FoundationSpan> foundations;
    std::vector<FloorSegment> floors;
    std::vector<TrampolineShaftDef> shafts;
    std::vector<DoorDef> doors;
    std::vector<ItemDef> items;
    std::vector<BellDef> bells;
    std::vector<TrapFloorDef> trap_floors;
    std::vector<TileOverlay> overlays;
};

class Trampoline;

// True when the shaft is open to the floor at `uy` (shafts stacked in one column serve
// different floors).
bool shaft_serves_floor(const TrampolineShaftDef& shaft, double uy);

// When an upper trampoline in the same column is torn, its opening merges into the shaft below
// so a rise continues upward through the torn gap.
TrampolineShaftDef effective_rise_shaft(const MansionLayout& layout,
                                        std::size_t shaft_idx,
                                        const std::vector<Trampoline>& trampolines);

// Where something dropped straight down at `wx` (Mappy's coordinates) from `from_uy` stops:
// the uy of the first floor under it, or -1 when it falls into a shaft, whose index is then
// written to `shaft_out` (left unchanged if there is none).
double drop_landing_uy(const MansionLayout& layout, double wx, double from_uy, std::size_t& shaft_out);

// Build the 3-floor attract `howto` mansion layout (2 shafts, 2 doors, 10 items).
MansionLayout make_howto_layout();

// Build the 6-floor Round 1 / `demo-play` mansion layout using the same 5 reusable house assets.
MansionLayout make_round1_layout();

// Build the Round N playable mansion layout (roof palette, door layout, and optional attic floor).
MansionLayout make_round_layout(int round_number);

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MANSION_LAYOUT_HPP
