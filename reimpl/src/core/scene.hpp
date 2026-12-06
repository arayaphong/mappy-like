#ifndef MAPPY_REIMPL_CORE_SCENE_HPP
#define MAPPY_REIMPL_CORE_SCENE_HPP

#include "core/draw_commands.hpp"

#include <cstddef>
#include <memory>
#include <string>
#include <vector>

namespace mappy {

class Scene {
public:
    virtual ~Scene() = default;

    virtual const char* name() const = 0;
    virtual void reset() = 0;

    // Advance scene clock by real elapsed seconds (dt_sec >= 0).
    // If the scene completes during this advance, marks itself finished and
    // returns unused leftover seconds (>= 0) to carry into the next scene.
    virtual double advance(double dt_sec) = 0;

    virtual bool is_finished() const = 0;
    virtual void collect_draw_commands(FrameDrawList& out) const = 0;
    virtual void drain_sfx(std::vector<std::string>& out) { (void)out; }
};

class SceneSequence {
public:
    void add_scene(std::unique_ptr<Scene> scene) {
        scenes_.push_back(std::move(scene));
    }

    void reset() {
        current_ = 0;
        if (!scenes_.empty()) {
            scenes_[0]->reset();
        }
    }

    void skip_to_next_scene() {
        if (current_ + 1 < scenes_.size()) {
            ++current_;
            scenes_[current_]->reset();
        }
    }

    bool seek_scene(const std::string& scene_name) {
        for (std::size_t i = 0; i < scenes_.size(); ++i) {
            if (scenes_[i]->name() == scene_name) {
                current_ = i;
                scenes_[current_]->reset();
                return true;
            }
        }
        return false;
    }

    Scene* find_scene(const std::string& scene_name) {
        for (auto& scene : scenes_) {
            if (scene->name() == scene_name) {
                return scene.get();
            }
        }
        return nullptr;
    }

    const Scene* current_scene() const {
        return (current_ < scenes_.size()) ? scenes_[current_].get() : nullptr;
    }

    void advance(double dt_sec) {
        if (dt_sec <= 0.0 || scenes_.empty()) {
            return;
        }
        double rem = dt_sec;
        while (current_ < scenes_.size()) {
            Scene& cur = *scenes_[current_];
            if (cur.is_finished()) {
                if (current_ + 1 < scenes_.size()) {
                    ++current_;
                    scenes_[current_]->reset();
                    continue;
                }
                break;
            }
            rem = cur.advance(rem);
            if (cur.is_finished() && current_ + 1 < scenes_.size()) {
                ++current_;
                scenes_[current_]->reset();
                if (rem <= 1e-12) {
                    break;
                }
            } else {
                break;
            }
        }
    }

    void collect_draw_commands(FrameDrawList& out) const {
        out.clear();
        if (current_ < scenes_.size()) {
            scenes_[current_]->collect_draw_commands(out);
        }
    }

    void drain_sfx(std::vector<std::string>& out) {
        for (auto& scene : scenes_) {
            scene->drain_sfx(out);
        }
    }

    bool is_finished() const {
        return scenes_.empty()
            || (current_ + 1 >= scenes_.size() && scenes_[current_]->is_finished());
    }

    std::size_t current_index() const { return current_; }
    std::size_t scene_count() const { return scenes_.size(); }
    const char* current_scene_name() const {
        return (current_ < scenes_.size()) ? scenes_[current_]->name() : "";
    }

private:
    std::vector<std::unique_ptr<Scene>> scenes_;
    std::size_t current_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_SCENE_HPP
