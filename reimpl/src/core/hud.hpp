#ifndef MAPPY_REIMPL_CORE_HUD_HPP
#define MAPPY_REIMPL_CORE_HUD_HPP

#include "core/constants.hpp"
#include "core/draw_commands.hpp"

#include <string>
#include <vector>

namespace mappy {

struct HudState {
    int score_1up = 0;
    int high_score = 20000;
    int credits = 0;
    int round_number = 0;
    int reserve_lives = 0;
    bool show_lives = false;
    // Without the lives, the CREDIT line is drawn in their place unless this is off (name entry).
    bool show_credit_line = true;
    // The CREDIT line counts a coin in the frame of the step that takes it (the PUSH START screen
    // once it is up); elsewhere a new count shows a frame later.
    bool credit_same_frame = false;
    bool show_1up_label = true;
    bool score_enabled = true;
    // How many of the bonus-life scores have been reached (kBonusLifeScores in hud.cpp).
    int bonus_lives_given = 0;
    // A test that sets the score or the lives straight leaves the old ones on the screen, as the
    // game draws them only when they change its own way: the score when points are added, the
    // badges when a life is given or taken and when a round is laid out. -1: none left over.
    int stale_score = -1;
    int stale_badges = -1;
};

// Adds points to the score the one way the game does: only while scoring is on; the high
// score follows once it is passed; reaching the next bonus-life score gives a life. Returns
// true when a life was given (the caller plays sfx_extra_life).
bool add_score(HudState& hud, int points);

// The bonus-life lines of the coin screen and the self test, from the same bonus-life scores
// add_score uses: "1ST BONUS FOR  20000 PTS." (the hundred-thousands digit is '1' or blank,
// the ten-thousands and thousands digits are always drawn).
int bonus_life_line_count();
std::string bonus_life_line(int index);

// Place UTF-8 text on the upright 28x36 portrait character grid.
void put_grid_text(std::vector<TextDrawCmd>& dst,
                   int col,
                   int row,
                   RgbColor color,
                   const std::string& text);

// Place UTF-8 text shifted by the horizontal stage text alignment offset (-1/8 cell).
void put_stage_text(std::vector<TextDrawCmd>& dst,
                    int col,
                    int row,
                    RgbColor color,
                    const std::string& text);

// Emit the persistent top ("1UP   HIGH SCORE" + values) and bottom ("CREDIT N") HUD.
// The score digits and the trampolines' shapes are tiles: the game writes them and they show in
// the same frame, while each sprite shows what the step before left. A frame drawn before a step
// takes its score row (1UP and high score digits) and the trampolines' shapes from the list
// drawn after that step (the score row only in a game: elsewhere it is redrawn a frame later).
// A row whose shown text is marked same_frame is taken from the after list too.
void take_same_frame_tiles(FrameDrawList& shown, const FrameDrawList& after, bool score_row);

void emit_hud(FrameDrawList& out, const HudState& hud = HudState{});

// The HUD of the attract screens between games: the last game's score stays on show after it
// ends (00 from power-on). GameSession sets it when a game ends.
const HudState& attract_hud();
void set_attract_score(int score);

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_HUD_HPP
