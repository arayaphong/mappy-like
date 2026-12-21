#ifndef MAPPY_REIMPL_SCENES_CREDIT_SCENE_HPP
#define MAPPY_REIMPL_SCENES_CREDIT_SCENE_HPP

#include "core/scene.hpp"

#include <string>
#include <vector>

namespace mappy {

// Interactive "PUSH START BUTTON" screen and player-start countdown.
class CreditScene final : public Scene {
public:
    const char* name() const override { return "credit"; }

    void reset() override;
    void enter_from_attract(int score_1up = 0);
    void enter_from_game_end(int high_score, int score_1up, int round_number);
    bool try_begin_start_1p();

    void set_high_score(int high_score) { high_score_ = high_score; }

    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;
    void drain_sfx(std::vector<std::string>& out) override;

private:
    enum class Phase {
        IntroClear,
        ScrollIn,
        WaitStart,
        StartCountdown,
    };

    Phase phase_ = Phase::WaitStart;
    double phase_sec_ = 0.0;
    double scroll_offset_px_ = 0.0;
    int high_score_ = 20000;
    int score_1up_ = 0;
    int round_number_ = 0;
    bool show_credit_in_intro_ = true;
    bool finished_ = false;
    std::vector<std::string> pending_sfx_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_CREDIT_SCENE_HPP
