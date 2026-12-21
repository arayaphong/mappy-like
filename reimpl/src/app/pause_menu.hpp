#ifndef MAPPY_REIMPL_APP_PAUSE_MENU_HPP
#define MAPPY_REIMPL_APP_PAUSE_MENU_HPP

#include "core/draw_commands.hpp"

namespace mappy {

enum class PauseItem : int {
    Resume = 0,
    EndGame = 1,
    Quit = 2,
};

enum class PauseAction {
    None,
    Resume,
    EndGame,
    Quit,
};

struct PauseMenuInput {
    bool up_pressed = false;
    bool down_pressed = false;
    bool confirm_pressed = false;
    bool cancel_pressed = false;
};

// In-game pause dialog overlay drawn above the frozen play screen in windowed mode.
class PauseMenu {
public:
    bool is_open() const { return open_; }
    PauseItem selected() const { return selected_; }
    int selected_index() const { return static_cast<int>(selected_); }

    void open();
    void close();
    PauseAction handle_input(const PauseMenuInput& in);
    void append_draw_commands(FrameDrawList& out) const;

private:
    bool open_ = false;
    PauseItem selected_ = PauseItem::Resume;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_PAUSE_MENU_HPP
