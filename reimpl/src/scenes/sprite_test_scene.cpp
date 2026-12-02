#include "scenes/sprite_test_scene.hpp"

#include "core/arcade_constants.hpp"

#include <algorithm>
#include <fstream>
#include <sstream>

namespace mappy {

namespace {
constexpr int kGfxOffsets[2][2] = {{0, 1}, {2, 3}};
}  // namespace

bool SpriteTestScene::load(const std::filesystem::path& tsv_path, std::string& error) {
    std::ifstream in(tsv_path);
    if (!in) {
        error = "cannot open " + tsv_path.string();
        return false;
    }

    steps_.clear();
    unit_w_ = 16.0 / 224.0;
    unit_h_ = 16.0 / 288.0;
    num_slots_ = 64;

    std::string line;
    std::size_t line_no = 0;
    std::size_t expected_deltas = 0;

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
        if (tag == "UNIT_SIZE") {
            if (!(iss >> unit_w_ >> unit_h_)) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": bad UNIT_SIZE";
                return false;
            }
        } else if (tag == "SLOTS") {
            if (!(iss >> num_slots_) || num_slots_ == 0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": bad SLOTS";
                return false;
            }
        } else if (tag == "STEP") {
            if (expected_deltas != 0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": incomplete previous STEP";
                return false;
            }
            TimedStep step;
            if (!(iss >> step.hold_sec >> expected_deltas) || step.hold_sec <= 0.0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": bad STEP header";
                return false;
            }
            step.deltas.reserve(expected_deltas);
            steps_.push_back(std::move(step));
        } else if (tag == "DELTA") {
            if (steps_.empty() || expected_deltas == 0) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": unexpected DELTA";
                return false;
            }
            SlotDelta d;
            int vis = 0, fh = 0, fv = 0;
            if (!(iss >> d.slot >> d.d_rel_x >> d.d_rel_y >> vis >> d.sprite >> d.color
                  >> d.cols >> d.rows >> fh >> fv)
                || d.slot < 0 || static_cast<std::size_t>(d.slot) >= num_slots_) {
                error = tsv_path.string() + ":" + std::to_string(line_no) + ": malformed DELTA";
                return false;
            }
            d.visible = (vis != 0);
            d.flip_h = (fh != 0);
            d.flip_v = (fv != 0);
            steps_.back().deltas.push_back(d);
            --expected_deltas;
        } else {
            error = tsv_path.string() + ":" + std::to_string(line_no) + ": unknown keyword " + tag;
            return false;
        }
    }

    if (expected_deltas != 0 || steps_.empty()) {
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
    slots_.assign(num_slots_, SpriteSlotState{});
    active_ = !steps_.empty();
    if (active_) {
        apply_step(0);
    }
}

void SpriteTestScene::apply_step(std::size_t index) {
    for (const SlotDelta& d : steps_[index].deltas) {
        SpriteSlotState& st = slots_[static_cast<std::size_t>(d.slot)];
        st.rel_x += d.d_rel_x;
        st.rel_y += d.d_rel_y;
        st.visible = d.visible;
        st.sprite = d.sprite;
        st.color = d.color;
        st.cols = d.cols;
        st.rows = d.rows;
        st.flip_h = d.flip_h;
        st.flip_v = d.flip_v;
    }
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
        if (step_index_ < steps_.size()) {
            apply_step(step_index_);
        } else {
            active_ = false;
            finished_ = true;
            slots_.assign(num_slots_, SpriteSlotState{});
            return std::max(0.0, step_elapsed_sec_);
        }
    }
    return 0.0;
}

void SpriteTestScene::collect_draw_commands(FrameDrawList& out) const {
    if (!active_) {
        return;
    }

    for (const SpriteSlotState& st : slots_) {
        if (!st.visible) {
            continue;
        }
        for (int r = 0; r < st.rows; ++r) {
            for (int c = 0; c < st.cols; ++c) {
                const int by = ((st.cols - 1) - c) ^ ((st.cols - 1) * (st.flip_h ? 1 : 0));
                const int bx = r ^ ((st.rows - 1) * (st.flip_v ? 1 : 0));
                const int sub_sprite = (st.sprite + kGfxOffsets[by & 1][bx & 1]) & 0x3F;

                ImageDrawCmd cmd;
                cmd.image = "sprites/mappy";
                cmd.frame_index = sub_sprite;
                cmd.frame_w = 16;
                cmd.rel_x = st.rel_x + static_cast<double>(c) * unit_w_;
                cmd.rel_y = st.rel_y + static_cast<double>(r) * unit_h_;
                cmd.rel_w = unit_w_;
                cmd.rel_h = unit_h_;
                cmd.flip_h = st.flip_h;
                cmd.flip_v = st.flip_v;
                out.sprites.push_back(std::move(cmd));
            }
        }
    }
}

}  // namespace mappy
