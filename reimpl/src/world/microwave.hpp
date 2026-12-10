#ifndef MAPPY_REIMPL_WORLD_MICROWAVE_HPP
#define MAPPY_REIMPL_WORLD_MICROWAVE_HPP

#include "core/draw_commands.hpp"
#include "core/hud.hpp"
#include "world/camera.hpp"

namespace mappy {

// Rainbow microwave beam fired from an opened power door (~75.76 px/s, 3 cycling palettes)
// plus its floating wave-sweep score popup.
class MicrowaveBeam {
public:
    struct StepResult {
        bool beam_finished = false;
    };

    void reset();
    void set_speed(double px_per_sec) { speed_px_per_sec_ = px_per_sec; }
    void fire(double wx, double uy, int dir);
    StepResult update(double dt_sec, double scroll_px);

    bool is_active() const { return active_; }
    bool is_score_active() const { return score_active_; }
    int dir() const { return dir_; }
    double wx() const { return wx_; }
    double uy() const { return uy_; }

    bool hits_cat(double cat_wx, double cat_uy, double scroll_px, bool live_cat = true) const;
    // Starts the wave's score sign and returns its points.
    int start_score_popup(int swept_count, bool goro_included, double scroll_px);

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    bool active_ = false;
    double start_wx_ = 0.0;
    double wx_ = 0.0;
    double uy_ = 224.0;
    int dir_ = -1;
    double speed_px_per_sec_ = 0.0;
    double age_sec_ = 0.0;

    bool score_active_ = false;
    int score_dir_ = -1;
    int score_count_idx_ = 1;
    bool score_has_goro_ = false;
    double score_wx_ = 0.0;
    bool score_from_right_edge_ = false;
    bool at_right_edge_ = false;
    // The scroll the last step saw: the left-edge end looks at it before the wave moves.
    double last_scroll_px_ = 0.0;
    // A wave that ended past the left edge: its score holds still for its first step.
    bool score_holds_first_step_ = false;
    // The wave's colour count when it ended: the score's colours go on from it.
    int score_lead_steps_ = 0;
    double score_uy_ = 230.0;
    double score_age_sec_ = 0.0;
    double score_scroll_px_ = 0.0;
    bool score_slot1_active_ = false;
    bool score_slot2_active_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_MICROWAVE_HPP
