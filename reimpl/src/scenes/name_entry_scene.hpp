#ifndef MAPPY_REIMPL_SCENES_NAME_ENTRY_SCENE_HPP
#define MAPPY_REIMPL_SCENES_NAME_ENTRY_SCENE_HPP

#include "core/hud.hpp"
#include "core/input.hpp"
#include "core/scene.hpp"
#include "scenes/top5_scene.hpp"

#include <array>
#include <string>
#include <vector>

namespace mappy {

// After a game over with a TOP 5 score: the board scrolls in with Goro walking on its roof, the
// player picks three initials (lever left/right through A-Z and '.', button to set each), then the
// board scrolls away while Goro walks off the roof. Ends when the screen is empty again.
class NameEntryScene final : public Scene {
public:
    // entries already hold the new score at rank (insert_high_score).
    // goro_anim_count: Goro's walk animation counter as the game left it (it carries over).
    // Test hook (headless MAPPY_TEST_POKE "goroanim"): Goro's walk animation counter.
    void drain_sfx(std::vector<std::string>& out) override;
    void test_set_goro_count(int count) { goro_count_ = count & 0xFF; }
    // Test hook ("nametick"): the free-running countdown the lever is read against.
    void test_set_tick(int tick) { tick_ = tick & 0xFF; }
    void begin(const std::array<HighScoreEntry, 5>& entries, int rank, const HudState& hud,
               int goro_anim_count);
    void set_has_credits(bool has_credits) { has_credits_ = has_credits; }

    const char* name() const override { return "name-entry"; }
    void reset() override;
    double advance(double dt_sec) override;
    bool is_finished() const override { return finished_; }
    void collect_draw_commands(FrameDrawList& out) const override;

    // Held lever and the button's press edge for the next step.
    void set_controls(const PlayerInput& input, bool button_pressed);

    const std::array<HighScoreEntry, 5>& entries() const { return entries_; }
    int rank() const { return rank_; }
    bool entry_done() const { return entry_done_step_ >= 0; }

private:
    enum class GoroMode { Stand, Walk, Settle, Leave, Hop, Fall, Gone };

    void step_once();
    void step_goro();
    char current_letter() const;
    double board_dx() const;

    std::array<HighScoreEntry, 5> entries_{};
    int rank_ = 0;
    HudState hud_{};
    int step_ = 0;
    double carry_sec_ = 0.0;
    bool finished_ = false;

    int cursor_ = 0;              // initial being chosen (0-2)
    int entry_done_step_ = -1;    // step the third initial was set (or the time ran out)
    int tick_ = 0;                // countdown by one a step (0-255), cleared when a letter changes
    bool prompt_alt_ = false;     // prompt colour (green / blue)
    bool row_alt_ = true;         // the new row's colour after the entry (green / blue)
    bool row_blink_started_ = false;  // the row has changed colour since the entry
    PlayerInput input_{};
    bool button_pressed_ = false;

    GoroMode goro_mode_ = GoroMode::Stand;
    double goro_x_ = 0.0;
    double goro_y_ = 0.0;
    int goro_dir_ = -1;
    int goro_count_ = 0;
    int goro_count_at_hand_over_ = 0;
    int entry_end_step_ = -1;     // the step the entry ended (entry_done_step_ also counts the lost step)
    std::vector<std::string> pending_sfx_;
    int goro_pose_ = 8;
    bool goro_flip_ = false;
    int goro_mode_steps_ = 0;
    bool has_credits_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_SCENES_NAME_ENTRY_SCENE_HPP
