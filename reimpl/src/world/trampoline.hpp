#ifndef MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP
#define MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"

namespace mappy {

// A trampoline in a mansion shaft or the bonus round, drawn as a procedural line.
// Tracks bounce fatigue color: Green (0) -> Blue (1) -> Yellow (2) -> Red (3) -> Broken (4).
// Spec: knowledge/maps/states.yaml trampoline.* and draw rules trampoline.color/dip.
// The count and the picture are kept apart: the picture is redrawn only when the
// count goes up or Mappy lands on a floor, so clearing the count after Mappy fell
// through leaves the torn red picture in place.
class Trampoline {
public:
    Trampoline(double wx, double uy, double width);

    void increment_bounce();
    void reset_bounce();
    // A round (re)starts: no bounce, flat and green.
    void reset_round();
    // Mappy fell through; the count goes back to 0, the picture stays.
    void clear_count_keep_picture() { bounce_count_ = 0; }
    // Before anything moves in a step (MansionWorld): a cat's claim from the step before lands,
    // and a picture cleared at a round (re)start is redrawn. Returns true when a claim landed.
    bool capture_shown();


    // The game's bounce (states.yaml trampoline.bouncer, trampoline.frame): who bounces
    // (0 none, kBouncerMappy, kBouncerCat) and the frame of the bounce (0 idle, 1-10, 11 break).
    static constexpr int kBouncerMappy = 1;
    static constexpr int kBouncerCat = 2;
    int frame() const { return frame_; }
    int bouncer() const { return bouncer_; }
    // An actor takes the trampoline: Mappy always, a cat only when nobody has it.
    void claim(bool mappy);
    // For an actor whose logic runs a step ahead of the game's (the cats): the frame it reads is
    // the one after this step's task, and its claim lands at the start of the next step.
    int frame_after_task() const;
    void claim_next_step() { claim_pending_ = true; }
    // Mappy keeps it his through his dip (each step).
    void hold_for_mappy() { bouncer_ = kBouncerMappy; }
    // Mappy lands on red: the bounce ends at once with the torn picture.
    void break_under_mappy();
    // The trampoline task, after the actors each step: draws the shape of the frame, counts
    // the frame up, and at its end counts Mappy's bounce and lets the trampoline go. Returns true
    // when the bounce sound starts: the step it draws frame 3, whoever bounces.
    bool task_step();

    bool is_broken() const { return bounce_count_ >= 4; }
    int bounce_count() const { return bounce_count_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }
    double width() const { return width_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    RgbColor current_color() const;

    double wx_ = 0.0;
    double uy_ = 261.0;
    double width_ = 28.0;
    int bounce_count_ = 0;
    int drawn_count_ = 0;  // count the picture was last drawn for
    int frame_ = 0;
    int bouncer_ = 0;
    int shape_frame_ = 0;  // the frame the shape was last drawn for
    bool repaint_pending_ = false;
    bool claim_pending_ = false;
};

// One actor's dip on a trampoline as the game runs it: the path is picked by the
// trampoline's frame at the landing, and each step runs to the game's next frame wait.
class TrampolineDipPath {
public:
    struct Step {
        double uy = 0.0;
        bool ended = false;         // the dip is over this step (state 7): the rise starts next
        bool fell_through = false;  // a cat found the trampoline torn (bounces 4)
    };
    // early: the actor runs a step ahead of the game (see Trampoline::frame_after_task).
    void begin(const Trampoline& tr, bool early);
    Step step(Trampoline& tr, bool mappy, double uy, bool early = false);

private:
    enum class At { Odd, OddCheck, OddClaimCheck, Claim, Sink3, Sink2, Sink1, Rise, Late1, Late2 };
    At at_ = At::Odd;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_TRAMPOLINE_HPP
