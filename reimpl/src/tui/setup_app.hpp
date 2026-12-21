#ifndef MAPPY_REIMPL_TUI_SETUP_APP_HPP
#define MAPPY_REIMPL_TUI_SETUP_APP_HPP

#include "core/rumble_events.hpp"
#include "platform/joystick_config.hpp"
#include "platform/joystick_input.hpp"
#include "tui/terminal.hpp"

#include <filesystem>
#include <string>

namespace mappy {

enum class SetupMode {
    Navigate,
    CaptureSingle,
    CaptureWizard,
    CaptureKeyboard,
    ConfirmQuit
};

enum class SetupPage {
    Joystick,
    Keyboard
};

// Pure state machine for the keyboard and joystick TUI setup application.
// Decoupled from POSIX termios and SDL hardware so all workflows are unit-testable.
class SetupApp {
public:
    SetupApp(const std::filesystem::path& config_path,
             const JoystickConfig& initial_config,
             bool file_existed);

    void set_device_state(
        int device_count,
        int active_index,
        const RawJoystickSnapshot& snap,
        const ControllerHintMap& hints,
        const JoyProfile& preset,
        const JoyBinding& auto_dpad_left = JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1},
        const JoyBinding& auto_dpad_right = JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Right, 1});

    void handle_key(const TuiKeyEvent& key);
    void update_joystick(const RawJoystickSnapshot& snap);

    bool consume_save_request(JoystickConfig& out_config);
    void notify_save_result(bool ok, const std::string& detail = "");

    bool consume_device_cycle_delta(int& out_delta);
    bool consume_test_rumble_request(RumbleEvent& out_event);

    bool should_quit() const { return should_quit_; }
    bool is_dirty() const { return dirty_; }
    SetupMode mode() const { return mode_; }
    SetupPage page() const { return page_; }
    int cursor_row() const { return cursor_row_; }
    int cursor_col() const { return cursor_col_; }
    const JoystickConfig& config() const { return working_config_; }
    const JoyProfile& active_profile_view() const;
    const std::string& status_message() const { return status_message_; }

    std::string render(int cols, int rows, bool ansi_color) const;

private:
    static constexpr int kDeadzoneRow = static_cast<int>(kJoyActionCount);
    static constexpr int kRumbleRow = kDeadzoneRow + 1;
    static constexpr int kTotalRows = kRumbleRow + 1;

    int row_count() const { return page_ == SetupPage::Joystick ? kTotalRows : static_cast<int>(kJoyActionCount); }
    int column_count() const { return page_ == SetupPage::Joystick ? 2 : static_cast<int>(kKeyboardBindingCount); }
    void switch_page();
    JoyProfile& ensure_editable_profile();
    void refresh_active_profile_view();
    void begin_wizard();
    void advance_wizard(const JoyBinding& wait_release_of);
    void clear_selected_binding();
    void adjust_deadzone(double delta);
    void toggle_rumble();
    void request_test_rumble();
    void load_preset_into_profile();
    void request_quit();
    void set_status(const std::string& msg);

    std::filesystem::path config_path_;
    JoystickConfig working_config_;
    bool file_existed_ = false;
    bool dirty_ = false;
    bool save_requested_ = false;
    bool should_quit_ = false;
    int device_cycle_delta_ = 0;
    bool test_rumble_requested_ = false;
    RumbleEvent test_rumble_event_ = RumbleEvent::TrampolineBounce1;

    int device_count_ = 0;
    int active_device_index_ = -1;
    RawJoystickSnapshot current_snap_;
    ControllerHintMap current_hints_;
    JoyProfile current_preset_;
    JoyBinding auto_dpad_left_{JoyBindKind::Hat, 0, JoyHatDir::Left, 1};
    JoyBinding auto_dpad_right_{JoyBindKind::Hat, 0, JoyHatDir::Right, 1};
    JoyProfile preview_profile_;
    bool using_fallback_preset_ = false;

    SetupMode mode_ = SetupMode::Navigate;
    SetupPage page_ = SetupPage::Joystick;
    int cursor_row_ = 0;
    int cursor_col_ = 0;
    int wizard_step_ = 0;
    JoyInputCapturer capturer_;
    JoyProfileEvaluator evaluator_;
    EvaluatedJoyActions evaluated_;
    std::string status_message_;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_TUI_SETUP_APP_HPP
