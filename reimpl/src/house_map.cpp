#include "house_map.hpp"

#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <fstream>
#include <sstream>

namespace mappy {

namespace {

constexpr double kRefW = 224.0;
constexpr double kRefH = 288.0;
constexpr double kTilePx = 8.0;
constexpr double kPlayfieldTopPx = 16.0;  // screen rows 2..33

}  // namespace

bool HouseMap::load(const std::filesystem::path& path, std::string& error) {
    std::ifstream in(path);
    if (!in) {
        error = "failed to open house map: " + path.string();
        return false;
    }

    cols_ = 0;
    rows_ = 0;
    grid_.clear();
    trampolines_.clear();

    std::string line;
    int line_no = 0;
    while (std::getline(in, line)) {
        ++line_no;
        auto hash_pos = line.find('#');
        if (hash_pos != std::string::npos) {
            line.erase(hash_pos);
        }
        std::istringstream iss(line);
        std::string key;
        if (!(iss >> key)) {
            continue;
        }
        if (key == "size") {
            if (!(iss >> cols_ >> rows_) || cols_ <= 0 || rows_ <= 0) {
                error = path.string() + ":" + std::to_string(line_no) + ": invalid size";
                return false;
            }
            grid_.assign(static_cast<size_t>(cols_) * static_cast<size_t>(rows_), 0);
        } else if (key == "trampoline") {
            TrampolineDef def;
            if (!(iss >> def.world_x >> def.screen_y >> def.width)) {
                error = path.string() + ":" + std::to_string(line_no) + ": invalid trampoline";
                return false;
            }
            trampolines_.push_back(def);
        } else if (key == "row") {
            int r = -1;
            if (!(iss >> r) || r < 0 || r >= rows_) {
                error = path.string() + ":" + std::to_string(line_no) + ": invalid row index";
                return false;
            }
            for (int c = 0; c < cols_; ++c) {
                int val = 0;
                if (!(iss >> val)) {
                    error = path.string() + ":" + std::to_string(line_no)
                          + ": expected " + std::to_string(cols_) + " tile values";
                    return false;
                }
                grid_[static_cast<size_t>(r) * static_cast<size_t>(cols_) + static_cast<size_t>(c)] = val;
            }
        } else {
            error = path.string() + ":" + std::to_string(line_no) + ": unknown directive: " + key;
            return false;
        }
    }

    if (cols_ <= 0 || rows_ <= 0) {
        error = path.string() + ": missing size directive";
        return false;
    }
    return true;
}

void HouseMap::emit_tiles(double scroll_rel_x, FrameDrawList& out) const {
    if (cols_ <= 0 || rows_ <= 0) {
        return;
    }
    const double scroll_px = scroll_rel_x * kRefW;
    const int c_min = std::max(0, static_cast<int>(std::floor(scroll_px / kTilePx)) - 1);
    const int c_max = std::min(cols_ - 1, static_cast<int>(std::ceil((scroll_px + kRefW) / kTilePx)) + 1);

    const double tile_rel_w = kTilePx / kRefW;
    const double tile_rel_h = kTilePx / kRefH;

    for (int r = 0; r < rows_; ++r) {
        const double rel_y = (kPlayfieldTopPx + static_cast<double>(r) * kTilePx) / kRefH;
        const size_t row_off = static_cast<size_t>(r) * static_cast<size_t>(cols_);
        for (int c = c_min; c <= c_max; ++c) {
            const int val = grid_[row_off + static_cast<size_t>(c)];
            if (val == 0) {
                continue;
            }
            ImageDrawCmd cmd;
            cmd.image = "house_tiles";
            cmd.frame_index = std::abs(val) - 1;
            cmd.frame_w = 8;
            cmd.rel_x = (static_cast<double>(c) * kTilePx - scroll_px) / kRefW;
            cmd.rel_y = rel_y;
            cmd.rel_w = tile_rel_w;
            cmd.rel_h = tile_rel_h;
            if (val < 0) {
                out.fg_images.push_back(std::move(cmd));
            } else {
                out.bg_images.push_back(std::move(cmd));
            }
        }
    }
}

}  // namespace mappy
