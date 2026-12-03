#include "scenes/sprite_test_scene.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <fstream>
#include <sstream>

namespace mappy {

bool SpriteTestScene::load(const std::filesystem::path& tsv_path, std::string& error) {
    std::ifstream in(tsv_path);
    if (!in) {
        error = "cannot open " + tsv_path.string();
        return false;
    }

    steps_.clear();

    std::string line;
    std::size_t line_no = 0;
    std::size_t expected_sprites = 0;

    while (std::getline(in, line)) {
        ++line_no;
        auto hash = line.find('#');
        if (hash != std::string::npos) {
            line.erase(hash);
        }
        std::istringstream iss(line);
        std::string tag;
        if (!(iss >> tag)) {
            continue;
        }
        if (tag == "STEP") {
            if (expected_sprites != 0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": incomplete previous STEP";
                return false;
            }
            SpriteKeyframeStep step;
            if (!(iss >> step.hold_sec >> expected_sprites) || step.hold_sec <= 0.0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": bad STEP header";
                return false;
            }
            step.sprites.reserve(expected_sprites);
            steps_.push_back(std::move(step));
        } else if (tag == "SPRITE") {
            if (steps_.empty() || expected_sprites == 0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": unexpected SPRITE";
                return false;
            }
            SpriteKeyframeItem item;
            int fh = 0;
            int fv = 0;
            if (!(iss >> item.rel_x >> item.rel_y >> item.frame_index >> fh >> fv)
                || item.frame_index < 0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": malformed SPRITE";
                return false;
            }
            item.flip_h = (fh != 0);
            item.flip_v = (fv != 0);
            steps_.back().sprites.push_back(item);
            --expected_sprites;
        } else {
            error = tsv_path.string() + ":" + std::to_string(line_no) + ": unknown keyword " + tag;
            return false;
        }
    }

    if (expected_sprites != 0 || steps_.empty()) {
        error = tsv_path.string() + ": empty or truncated step sequence";
        return false;
    }

    reset();
    return true;
}

void SpriteTestScene::reset() {
    elapsed_sec_ = 0.0;
    step_elapsed_sec_ = 0.0;
    step_index_ = 0;
    finished_ = false;
    active_ = !steps_.empty();
}

double SpriteTestScene::advance(double dt_sec) {
    if (dt_sec <= 0.0 || !active_ || finished_ || steps_.empty()) {
        return std::max(0.0, dt_sec);
    }

    elapsed_sec_ += dt_sec;
    step_elapsed_sec_ += dt_sec;

    while (step_index_ < steps_.size()
           && step_elapsed_sec_ + kTimeEpsilon >= steps_[step_index_].hold_sec) {
        step_elapsed_sec_ -= steps_[step_index_].hold_sec;
        ++step_index_;
        if (step_index_ >= steps_.size()) {
            active_ = false;
            finished_ = true;
            return std::max(0.0, step_elapsed_sec_);
        }
    }
    return 0.0;
}

void SpriteTestScene::collect_draw_commands(FrameDrawList& out) const {
    if (!active_ || step_index_ >= steps_.size()) {
        return;
    }

    constexpr double kSpriteRelW = 16.0 / kRefW;
    constexpr double kSpriteRelH = 16.0 / kRefH;

    for (const SpriteKeyframeItem& item : steps_[step_index_].sprites) {
        ImageDrawCmd cmd;
        cmd.image = "sprites/mappy";
        cmd.frame_index = item.frame_index;
        cmd.frame_w = 16;
        cmd.rel_x = item.rel_x;
        cmd.rel_y = item.rel_y;
        cmd.rel_w = kSpriteRelW;
        cmd.rel_h = kSpriteRelH;
        cmd.flip_h = item.flip_h;
        cmd.flip_v = item.flip_v;
        out.sprites.push_back(std::move(cmd));
    }
}

}  // namespace mappy
