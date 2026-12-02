#ifndef MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
#define MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// Police-chasing cat enemy (Meowky or Boss Goro).
class CatActor {
public:
    enum class Kind { Meowky, Goro };
    enum class State { Inactive, Idle, Walk, Knockback, Stunned, SweptByMicrowave };

    void reset();
    void spawn(Kind kind, double wx, double uy, bool facing_right);
    void spawn_idle(Kind kind, double wx, double uy, bool facing_right);

    void hit_by_door(int dir);
    void sweep_by_microwave(int dir);
    void nudge_x(double dx);
    void update(double dt_frames);

    bool is_active() const { return state_ != State::Inactive; }
    bool is_swept() const { return state_ == State::SweptByMicrowave; }
    State state() const { return state_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    Kind kind_ = Kind::Meowky;
    State state_ = State::Inactive;
    double wx_ = 0.0;
    double uy_ = 240.0;
    bool facing_right_ = false;
    int dir_ = -1;
    double state_frames_ = 0.0;
    double sweep_start_wx_ = 0.0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_CAT_ACTOR_HPP
