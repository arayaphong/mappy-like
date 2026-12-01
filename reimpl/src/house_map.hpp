#ifndef MAPPY_REIMPL_HOUSE_MAP_HPP
#define MAPPY_REIMPL_HOUSE_MAP_HPP

#include "draw_commands.hpp"

#include <filesystem>
#include <string>
#include <vector>

namespace mappy {

struct TrampolineDef {
    double world_x = 0.0;  // left anchor in house pixel coords [0..479]
    double screen_y = 0.0; // flat baseline top pixel in upright screen coords (261)
    double width = 28.0;   // span width in pixels (28)
};

// Loads a clean 60x32 house tilemap (`assets/house_howto.map`) and emits layered
// background/foreground ImageDrawCmds from `assets/house_tiles.png` with camera scroll.
class HouseMap {
public:
    bool load(const std::filesystem::path& path, std::string& error);

    int cols() const { return cols_; }
    int rows() const { return rows_; }
    const std::vector<TrampolineDef>& trampolines() const { return trampolines_; }

    // Emit visible background (+N) and foreground (-N) house tiles for a given
    // horizontal camera offset (in normalized 224-px screen widths).
    void emit_tiles(double scroll_rel_x, FrameDrawList& out) const;

private:
    int cols_ = 0;
    int rows_ = 0;
    std::vector<int> grid_;
    std::vector<TrampolineDef> trampolines_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_HOUSE_MAP_HPP
