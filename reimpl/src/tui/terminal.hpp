#ifndef MAPPY_REIMPL_TUI_TERMINAL_HPP
#define MAPPY_REIMPL_TUI_TERMINAL_HPP

#include <string>
#include <string_view>

struct termios;

namespace mappy {

enum class TuiKeyKind {
    None,
    Up,
    Down,
    Left,
    Right,
    Enter,
    Escape,
    Backspace,
    Delete,
    Tab,
    Cancel,
    Char
};

struct TuiKeyEvent {
    TuiKeyKind kind = TuiKeyKind::None;
    char ch = '\0';
};

struct TerminalSize {
    int cols = 90;
    int rows = 32;
};

// Pure byte decoder (testable without a TTY).
TuiKeyEvent decode_ansi_input_bytes(std::string_view bytes);

// Pure UTF-8 terminal column width helpers (handles Thai combining marks and ANSI escapes).
int utf8_display_width(std::string_view text);
std::string truncate_utf8_cols(std::string_view text, int max_cols);
std::string pad_utf8_right(std::string_view text, int target_cols);

// RAII POSIX terminal session using cbreak/no-echo mode and alternate screen.
class TerminalSession {
public:
    TerminalSession();
    ~TerminalSession();

    TerminalSession(const TerminalSession&) = delete;
    TerminalSession& operator=(const TerminalSession&) = delete;

    static bool is_interactive_tty();

    bool enter(std::string& error);
    void leave();
    bool is_active() const { return active_; }

    TerminalSize size() const;
    bool consume_resize_flag();
    bool terminate_requested() const;

    TuiKeyEvent poll_key(int timeout_ms);
    void present(const std::string& screen_text);

private:
    bool active_ = false;
    bool saved_termios_valid_ = false;
    unsigned char saved_termios_blob_[128]{};
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_TUI_TERMINAL_HPP
