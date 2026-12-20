#include "tui/setup_app.hpp"

#include <SDL.h>

#include <algorithm>
#include <array>
#include <cmath>
#include <iomanip>
#include <sstream>
#include <vector>

namespace mappy {

namespace {

constexpr std::array<JoyAction, 6> kWizardOrder = {
    JoyAction::P1Left,
    JoyAction::P1Right,
    JoyAction::P1Button,
    JoyAction::Coin1,
    JoyAction::Start1,
    JoyAction::Start2,
};

struct AnsiTheme {
    const char* reset = "";
    const char* bold = "";
    const char* dim = "";
    const char* cyan = "";
    const char* green = "";
    const char* yellow = "";
    const char* red = "";
    const char* invert = "";
};

AnsiTheme make_theme(bool ansi_color) {
    AnsiTheme t;
    if (ansi_color) {
        t.reset = "\x1b[0m";
        t.bold = "\x1b[1m";
        t.dim = "\x1b[2m";
        t.cyan = "\x1b[36m";
        t.green = "\x1b[32m";
        t.yellow = "\x1b[33m";
        t.red = "\x1b[31m";
        t.invert = "\x1b[7m";
    }
    return t;
}

std::string format_double_2(double val) {
    std::ostringstream oss;
    oss << std::fixed << std::setprecision(2) << val;
    return oss.str();
}

std::string render_deadzone_bar(double deadzone) {
    const int width = 20;
    const int filled = std::clamp(static_cast<int>(std::lround(clamp_deadzone(deadzone) * width)), 0, width);
    std::string bar = "[";
    for (int i = 0; i < width; ++i) {
        bar += (i < filled) ? "█" : "░";
    }
    bar += "]";
    return bar;
}

std::string render_axis_bar(int16_t raw_val) {
    // 11-cell centered bar: 5 left, center '|', 5 right.
    const int half = 5;
    const int scaled = std::clamp(static_cast<int>(std::lround((static_cast<double>(raw_val) / 32767.0) * half)),
                                  -half, half);
    std::string bar = "[";
    for (int i = -half; i <= half; ++i) {
        if (i == 0) {
            bar += '|';
        } else if (i < 0) {
            bar += (scaled <= i) ? '#' : '.';
        } else {
            bar += (scaled >= i) ? '#' : '.';
        }
    }
    bar += "]";
    return bar;
}

std::string format_hat_state(uint8_t mask) {
    if (mask == SDL_HAT_CENTERED) {
        return "CENTER";
    }
    std::string s;
    if ((mask & SDL_HAT_UP) != 0) s += "UP+";
    if ((mask & SDL_HAT_DOWN) != 0) s += "DOWN+";
    if ((mask & SDL_HAT_LEFT) != 0) s += "LEFT+";
    if ((mask & SDL_HAT_RIGHT) != 0) s += "RIGHT+";
    if (!s.empty()) {
        s.pop_back();
    }
    return s;
}

}  // namespace

SetupApp::SetupApp(const std::filesystem::path& config_path,
                   const JoystickConfig& initial_config,
                   bool file_existed)
    : config_path_(config_path),
      working_config_(initial_config),
      file_existed_(file_existed) {
    refresh_active_profile_view();
    if (!file_existed_) {
        set_status("ยังไม่มีไฟล์คอนฟิก — กด W ตั้งค่าเร็ว หรือ S เพื่อสร้างไฟล์ใหม่");
    } else {
        set_status("โหลดไฟล์คอนฟิกแล้ว — พร้อมตั้งค่าและทดสอบจอยสติ๊ก");
    }
}

void SetupApp::set_device_state(int device_count,
                                int active_index,
                                const RawJoystickSnapshot& snap,
                                const ControllerHintMap& hints,
                                const JoyProfile& preset,
                                const JoyBinding& auto_dpad_left,
                                const JoyBinding& auto_dpad_right) {
    const bool device_changed =
        (current_snap_.connected != snap.connected) ||
        (current_snap_.instance_id != snap.instance_id) ||
        (current_snap_.guid != snap.guid);

    device_count_ = device_count;
    active_device_index_ = active_index;
    current_snap_ = snap;
    current_hints_ = hints;
    current_preset_ = preset;
    auto_dpad_left_ = auto_dpad_left;
    auto_dpad_right_ = auto_dpad_right;

    if (device_changed) {
        evaluator_.reset();
        if (mode_ == SetupMode::CaptureSingle || mode_ == SetupMode::CaptureWizard) {
            capturer_.cancel();
            mode_ = SetupMode::Navigate;
            set_status("อุปกรณ์จอยสติ๊กเปลี่ยน — ยกเลิกการจับปุ่มชั่วคราว");
        }
    }

    refresh_active_profile_view();
    evaluated_ = evaluator_.evaluate(active_profile_view(), current_snap_, auto_dpad_left_, auto_dpad_right_);
}

void SetupApp::refresh_active_profile_view() {
    using_fallback_preset_ = false;
    if (current_snap_.connected && !current_snap_.guid.empty()) {
        if (const JoyProfile* saved = working_config_.find_profile(current_snap_.guid)) {
            preview_profile_ = *saved;
            return;
        }
        if (current_snap_.is_game_controller) {
            preview_profile_ = current_preset_;
            using_fallback_preset_ = true;
            return;
        }
        preview_profile_ = JoyProfile{};
        preview_profile_.guid = current_snap_.guid;
        preview_profile_.name = current_snap_.name;
        preview_profile_.deadzone = kDefaultDeadzone;
        return;
    }

    if (!working_config_.preferred_guid.empty()) {
        if (const JoyProfile* pref = working_config_.find_profile(working_config_.preferred_guid)) {
            preview_profile_ = *pref;
            return;
        }
    }
    if (!working_config_.profiles.empty()) {
        preview_profile_ = working_config_.profiles.front();
        return;
    }
    preview_profile_ = JoyProfile{};
}

const JoyProfile& SetupApp::active_profile_view() const {
    return preview_profile_;
}

JoyProfile& SetupApp::ensure_editable_profile() {
    if (current_snap_.connected && !current_snap_.guid.empty()) {
        if (JoyProfile* existing = working_config_.find_profile_mut(current_snap_.guid)) {
            if (!current_snap_.name.empty()) {
                existing->name = current_snap_.name;
            }
            working_config_.preferred_guid = normalize_guid(current_snap_.guid);
            return *existing;
        }
        JoyProfile& created = working_config_.upsert_profile(current_snap_.guid, current_snap_.name);
        if (using_fallback_preset_) {
            created = current_preset_;
            created.guid = normalize_guid(current_snap_.guid);
            created.name = current_snap_.name;
            using_fallback_preset_ = false;
        }
        working_config_.preferred_guid = created.guid;
        return created;
    }
    if (!working_config_.preferred_guid.empty()) {
        if (JoyProfile* pref = working_config_.find_profile_mut(working_config_.preferred_guid)) {
            return *pref;
        }
    }
    if (!working_config_.profiles.empty()) {
        return working_config_.profiles.front();
    }
    JoyProfile& created = working_config_.upsert_profile("00000000000000000000000000000000", "Unassigned Joystick");
    working_config_.preferred_guid = created.guid;
    return created;
}

void SetupApp::set_status(const std::string& msg) {
    status_message_ = msg;
}

void SetupApp::begin_wizard() {
    if (!current_snap_.connected) {
        set_status("ยังไม่ได้เชื่อมต่อจอยสติ๊ก — เสียบจอยก่อนเริ่ม Quick Setup Wizard");
        return;
    }
    mode_ = SetupMode::CaptureWizard;
    wizard_step_ = 0;
    cursor_row_ = static_cast<int>(kWizardOrder[0]);
    cursor_col_ = 0;
    capturer_.begin();
    set_status(std::string("Wizard [1/6]: กดปุ่มหรือโยกจอยสำหรับ \"") + joy_action_label(kWizardOrder[0]) + "\"");
}

void SetupApp::advance_wizard(const JoyBinding& wait_release_of) {
    ++wizard_step_;
    if (wizard_step_ >= static_cast<int>(kWizardOrder.size())) {
        capturer_.cancel();
        mode_ = SetupMode::Navigate;
        set_status("ตั้งค่าครบทั้ง 6 ปุ่มหลักแล้ว! กด S เพื่อบันทึก หรือปรับปุ่มลัดเพิ่มเติมได้");
        return;
    }
    const JoyAction next_action = kWizardOrder[static_cast<std::size_t>(wizard_step_)];
    cursor_row_ = static_cast<int>(next_action);
    cursor_col_ = 0;
    capturer_.begin(wait_release_of);
    set_status("Wizard [" + std::to_string(wizard_step_ + 1) + "/6]: กดปุ่มหรือโยกจอยสำหรับ \"" +
               joy_action_label(next_action) + "\"");
}

void SetupApp::clear_selected_binding() {
    if (cursor_row_ >= static_cast<int>(kJoyActionCount)) {
        return;
    }
    if (!current_snap_.connected && working_config_.profiles.empty()) {
        set_status("ยังไม่มีโปรไฟล์จอยสติ๊กสำหรับล้างปุ่ม");
        return;
    }
    JoyProfile& profile = ensure_editable_profile();
    const auto action = static_cast<JoyAction>(cursor_row_);
    profile.assign_binding(action, cursor_col_, JoyBinding{});
    dirty_ = true;
    refresh_active_profile_view();
    set_status(std::string("ล้างค่า ") + joy_action_key(action) +
               (cursor_col_ == 0 ? " (ช่องหลัก)" : " (ช่องรอง)") + " แล้ว");
}

void SetupApp::adjust_deadzone(double delta) {
    if (!current_snap_.connected && working_config_.profiles.empty()) {
        set_status("ยังไม่มีโปรไฟล์จอยสติ๊กสำหรับปรับค่า Deadzone");
        return;
    }
    JoyProfile& profile = ensure_editable_profile();
    const double next = clamp_deadzone(std::round((profile.deadzone + delta) * 100.0) / 100.0);
    if (std::abs(next - profile.deadzone) > 1e-6) {
        profile.deadzone = next;
        dirty_ = true;
        refresh_active_profile_view();
    }
    set_status("ปรับค่า Deadzone เป็น " + format_double_2(profile.deadzone));
}

void SetupApp::toggle_rumble() {
    if (!current_snap_.connected && working_config_.profiles.empty()) {
        set_status("ยังไม่มีโปรไฟล์จอยสติ๊กสำหรับตั้งค่า Rumble");
        return;
    }
    JoyProfile& profile = ensure_editable_profile();
    profile.rumble_enabled = !profile.rumble_enabled;
    dirty_ = true;
    refresh_active_profile_view();
    set_status(std::string("ตั้งค่า Rumble เป็น ") + (profile.rumble_enabled ? "เปิด (ON)" : "ปิด (OFF)") +
               " แล้ว (กด S เพื่อบันทึก)");
}

void SetupApp::request_test_rumble() {
    if (!current_snap_.connected) {
        set_status("ยังไม่ได้เชื่อมต่อจอยสติ๊ก — ไม่สามารถทดสอบสั่นได้");
        return;
    }
    if (!current_snap_.has_rumble) {
        set_status("จอยนี้ไม่รองรับการสั่น (Rumble)");
        return;
    }
    if (!active_profile_view().rumble_enabled) {
        set_status("Rumble ปิดอยู่ — เปิดที่แถว Rumble ก่อนเพื่อทดสอบสั่น");
        return;
    }
    const int idx = next_test_rumble_index_;
    const auto ev = static_cast<RumbleEvent>(idx);
    next_test_rumble_index_ = (idx + 1) % kRumbleEventCount;
    test_rumble_event_ = ev;
    test_rumble_requested_ = true;
    const RumbleProfileSpec spec = rumble_spec_for(ev);
    set_status("ทดสอบสั่น [" + std::to_string(idx + 1) + "/" + std::to_string(kRumbleEventCount) +
               "]: " + spec.label + " (" + std::to_string(spec.duration_ms) + " ms)");
}

void SetupApp::load_preset_into_profile() {
    if (!current_snap_.connected) {
        set_status("ยังไม่ได้เชื่อมต่อจอยสติ๊ก — ไม่สามารถโหลดค่ามาตรฐานได้");
        return;
    }
    JoyProfile& profile = ensure_editable_profile();
    const double prev_dz = profile.deadzone;
    const bool prev_rumble = profile.rumble_enabled;
    profile = current_preset_;
    profile.guid = normalize_guid(current_snap_.guid);
    profile.name = current_snap_.name;
    profile.deadzone = clamp_deadzone(prev_dz);
    profile.rumble_enabled = prev_rumble;
    dirty_ = true;
    refresh_active_profile_view();
    set_status("โหลดค่ามาตรฐานสำหรับ \"" + profile.name + "\" แล้ว (ไม่ผูกปุ่มลัดหน้าต่างอัตโนมัติ)");
}

void SetupApp::request_quit() {
    if (dirty_) {
        mode_ = SetupMode::ConfirmQuit;
        set_status("มีการเปลี่ยนแปลงที่ยังไม่บันทึก — S/Y บันทึกและออก, Q/N ทิ้งและออก, Esc ยกเลิก");
    } else {
        should_quit_ = true;
    }
}

void SetupApp::handle_key(const TuiKeyEvent& key) {
    if (key.kind == TuiKeyKind::None) {
        return;
    }

    if (mode_ == SetupMode::ConfirmQuit) {
        if (key.kind == TuiKeyKind::Escape) {
            mode_ = SetupMode::Navigate;
            set_status("ยกเลิกการออก — กลับสู่หน้าตั้งค่า");
        } else if (key.kind == TuiKeyKind::Char &&
                   (key.ch == 's' || key.ch == 'S' || key.ch == 'y' || key.ch == 'Y')) {
            if (current_snap_.connected) {
                (void)ensure_editable_profile();
            }
            save_requested_ = true;
            should_quit_ = true;
        } else if (key.kind == TuiKeyKind::Char &&
                   (key.ch == 'q' || key.ch == 'Q' || key.ch == 'n' || key.ch == 'N')) {
            should_quit_ = true;
        }
        return;
    }

    if (mode_ == SetupMode::CaptureSingle) {
        if (key.kind == TuiKeyKind::Escape) {
            capturer_.cancel();
            mode_ = SetupMode::Navigate;
            set_status("ยกเลิกการจับปุ่ม");
        } else if (key.kind == TuiKeyKind::Delete || key.kind == TuiKeyKind::Backspace) {
            capturer_.cancel();
            mode_ = SetupMode::Navigate;
            clear_selected_binding();
        }
        return;
    }

    if (mode_ == SetupMode::CaptureWizard) {
        if (key.kind == TuiKeyKind::Escape) {
            capturer_.cancel();
            mode_ = SetupMode::Navigate;
            set_status("ออกจาก Quick Setup Wizard (ค่าที่ผูกไปแล้วยังคงอยู่ กด S เพื่อบันทึก)");
        } else if (key.kind == TuiKeyKind::Tab || (key.kind == TuiKeyKind::Char && key.ch == ' ')) {
            advance_wizard(JoyBinding{});
        } else if (key.kind == TuiKeyKind::Delete || key.kind == TuiKeyKind::Backspace) {
            JoyProfile& profile = ensure_editable_profile();
            profile.assign_binding(kWizardOrder[static_cast<std::size_t>(wizard_step_)], 0, JoyBinding{});
            dirty_ = true;
            refresh_active_profile_view();
            advance_wizard(JoyBinding{});
        }
        return;
    }

    // Navigate mode.
    switch (key.kind) {
        case TuiKeyKind::Up:
            cursor_row_ = (cursor_row_ + kTotalRows - 1) % kTotalRows;
            break;
        case TuiKeyKind::Down:
            cursor_row_ = (cursor_row_ + 1) % kTotalRows;
            break;
        case TuiKeyKind::Left:
            if (cursor_row_ == kDeadzoneRow) {
                adjust_deadzone(-0.05);
            } else if (cursor_row_ == kRumbleRow) {
                toggle_rumble();
            } else {
                cursor_col_ = 0;
            }
            break;
        case TuiKeyKind::Right:
            if (cursor_row_ == kDeadzoneRow) {
                adjust_deadzone(0.05);
            } else if (cursor_row_ == kRumbleRow) {
                toggle_rumble();
            } else {
                cursor_col_ = 1;
            }
            break;
        case TuiKeyKind::Enter:
            if (cursor_row_ == kRumbleRow) {
                toggle_rumble();
            } else if (cursor_row_ < static_cast<int>(kJoyActionCount)) {
                if (!current_snap_.connected) {
                    set_status("ยังไม่ได้เชื่อมต่อจอยสติ๊ก — เสียบจอยก่อนกด Enter จับปุ่ม");
                } else {
                    mode_ = SetupMode::CaptureSingle;
                    capturer_.begin();
                    const auto action = static_cast<JoyAction>(cursor_row_);
                    set_status(std::string("กำลังรอสัญญาณจอยสำหรับ ") + joy_action_label(action) +
                               (cursor_col_ == 0 ? " [ช่องหลัก]" : " [ช่องรอง]") + " (Esc ยกเลิก)");
                }
            }
            break;
        case TuiKeyKind::Delete:
        case TuiKeyKind::Backspace:
            clear_selected_binding();
            break;
        case TuiKeyKind::Escape:
            request_quit();
            break;
        case TuiKeyKind::Char:
            if (key.ch == 'k' || key.ch == 'K') {
                cursor_row_ = (cursor_row_ + kTotalRows - 1) % kTotalRows;
            } else if (key.ch == 'j' || key.ch == 'J') {
                cursor_row_ = (cursor_row_ + 1) % kTotalRows;
            } else if (key.ch == 'h' || key.ch == 'H') {
                if (cursor_row_ == kDeadzoneRow) adjust_deadzone(-0.05);
                else if (cursor_row_ == kRumbleRow) toggle_rumble();
                else cursor_col_ = 0;
            } else if (key.ch == 'l' || key.ch == 'L') {
                if (cursor_row_ == kDeadzoneRow) adjust_deadzone(0.05);
                else if (cursor_row_ == kRumbleRow) toggle_rumble();
                else cursor_col_ = 1;
            } else if (key.ch == ' ' && cursor_row_ == kRumbleRow) {
                toggle_rumble();
            } else if (key.ch == 't' || key.ch == 'T') {
                request_test_rumble();
            } else if (key.ch == 'x' || key.ch == 'X') {
                clear_selected_binding();
            } else if (key.ch == 'w' || key.ch == 'W') {
                begin_wizard();
            } else if (key.ch == 'p' || key.ch == 'P') {
                load_preset_into_profile();
            } else if (key.ch == '[') {
                if (device_count_ > 1) {
                    device_cycle_delta_ -= 1;
                } else {
                    set_status("มีจอยสติ๊กเชื่อมต่ออยู่เพียงตัวเดียวหรือไม่มีจอย");
                }
            } else if (key.ch == ']') {
                if (device_count_ > 1) {
                    device_cycle_delta_ += 1;
                } else {
                    set_status("มีจอยสติ๊กเชื่อมต่ออยู่เพียงตัวเดียวหรือไม่มีจอย");
                }
            } else if (key.ch == 's' || key.ch == 'S') {
                if (current_snap_.connected) {
                    (void)ensure_editable_profile();
                }
                save_requested_ = true;
            } else if (key.ch == 'q' || key.ch == 'Q') {
                request_quit();
            }
            break;
        case TuiKeyKind::Tab:
        case TuiKeyKind::None:
            break;
    }
}

void SetupApp::update_joystick(const RawJoystickSnapshot& snap) {
    current_snap_ = snap;
    evaluated_ = evaluator_.evaluate(active_profile_view(), current_snap_, auto_dpad_left_, auto_dpad_right_);

    if (mode_ != SetupMode::CaptureSingle && mode_ != SetupMode::CaptureWizard) {
        return;
    }

    JoyBinding captured;
    const double dz = active_profile_view().deadzone;
    if (!capturer_.poll(current_snap_, dz, captured)) {
        return;
    }

    JoyProfile& profile = ensure_editable_profile();
    if (mode_ == SetupMode::CaptureSingle) {
        const auto action = static_cast<JoyAction>(cursor_row_);
        profile.assign_binding(action, cursor_col_, captured);
        dirty_ = true;
        refresh_active_profile_view();
        evaluated_ = evaluator_.evaluate(active_profile_view(), current_snap_, auto_dpad_left_, auto_dpad_right_);
        mode_ = SetupMode::Navigate;
        set_status(std::string("ผูก ") + joy_action_key(action) +
                   (cursor_col_ == 0 ? " (ช่องหลัก)" : " (ช่องรอง)") +
                   " = " + format_joy_binding_display(captured, current_hints_) + " แล้ว");
    } else if (mode_ == SetupMode::CaptureWizard) {
        const JoyAction action = kWizardOrder[static_cast<std::size_t>(wizard_step_)];
        profile.assign_binding(action, 0, captured);
        dirty_ = true;
        refresh_active_profile_view();
        evaluated_ = evaluator_.evaluate(active_profile_view(), current_snap_, auto_dpad_left_, auto_dpad_right_);
        advance_wizard(captured);
    }
}

bool SetupApp::consume_save_request(JoystickConfig& out_config) {
    if (!save_requested_) {
        return false;
    }
    save_requested_ = false;
    out_config = working_config_;
    return true;
}

void SetupApp::notify_save_result(bool ok, const std::string& detail) {
    if (ok) {
        dirty_ = false;
        file_existed_ = true;
        set_status("บันทึกไฟล์คอนฟิกเรียบร้อยแล้ว: " + config_path_.string());
    } else {
        should_quit_ = false;
        set_status("บันทึกล้มเหลว: " + detail);
    }
}

bool SetupApp::consume_device_cycle_delta(int& out_delta) {
    if (device_cycle_delta_ == 0) {
        return false;
    }
    out_delta = device_cycle_delta_;
    device_cycle_delta_ = 0;
    return true;
}

bool SetupApp::consume_test_rumble_request(RumbleEvent& out_event) {
    if (!test_rumble_requested_) {
        return false;
    }
    test_rumble_requested_ = false;
    out_event = test_rumble_event_;
    return true;
}

std::string SetupApp::render(int cols, int /*rows*/, bool ansi_color) const {
    const int w = std::max(88, std::min(cols, 112));
    const int inner = w - 2;
    const AnsiTheme th = make_theme(ansi_color);

    std::string out;
    out.reserve(4096);

    auto hline = [&](const char* left, const char* fill, const char* right) {
        out += th.cyan;
        out += left;
        for (int i = 0; i < inner; ++i) {
            out += fill;
        }
        out += right;
        out += th.reset;
        out += '\n';
    };

    auto box_line = [&](const std::string& content) {
        out += th.cyan;
        out += "│";
        out += th.reset;
        out += pad_utf8_right(content, inner);
        out += th.cyan;
        out += "│";
        out += th.reset;
        out += '\n';
    };

    const JoyProfile& prof = active_profile_view();
    const bool has_profile_on_disk =
        current_snap_.connected ? (working_config_.find_profile(current_snap_.guid) != nullptr)
                                : !working_config_.profiles.empty();

    // Header
    hline("┌", "─", "┐");
    std::string state_badge = dirty_
        ? (std::string(th.yellow) + "[ยังไม่บันทึก *]" + th.reset)
        : (std::string(th.green) + "[บันทึกแล้ว]" + th.reset);
    box_line(std::string(" ") + th.bold + "Mappy Joystick Setup (TUI)" + th.reset + "   " + state_badge);
    box_line(std::string(" ไฟล์: ") + config_path_.string());

    if (current_snap_.connected) {
        std::string dev_line = " จอย [" + std::to_string(active_device_index_ + 1) + "/" +
                               std::to_string(std::max(1, device_count_)) + "]: " +
                               th.bold + current_snap_.name + th.reset +
                               "  (Axes:" + std::to_string(current_snap_.axes.size()) +
                               " Btn:" + std::to_string(current_snap_.buttons.size()) +
                               " Hat:" + std::to_string(current_snap_.hats.size()) + ")";
        box_line(dev_line);
        std::string prof_note = has_profile_on_disk
            ? " [โปรไฟล์จากไฟล์]"
            : (using_fallback_preset_ ? " [ค่ามาตรฐานในหน่วยความจำ]" : " [ยังไม่มีโปรไฟล์]");
        box_line(" GUID: " + current_snap_.guid + prof_note +
                 (current_snap_.is_game_controller ? "  [GameController]" : "  [Raw Joystick]"));
    } else {
        box_line(std::string(" จอย: ") + th.yellow + "ยังไม่ได้เชื่อมต่อ (เสียบจอยได้ทันที — รองรับ Hotplug)" + th.reset);
        if (!prof.guid.empty()) {
            box_line(" แสดงโปรไฟล์ที่บันทึกไว้: " + prof.name + " (" + prof.guid + ")");
        }
    }

    // Binding table
    hline("├", "─", "┤");
    const int label_w = 26;
    const int bind_w = 22;
    const int status_w = 11;
    box_line(" " + pad_utf8_right("คำสั่ง", label_w) + "  " +
             pad_utf8_right("ช่องหลัก", bind_w) + "  " +
             pad_utf8_right("ช่องรอง", bind_w) + "  " +
             pad_utf8_right("สถานะ", status_w));
    hline("├", "─", "┤");

    for (std::size_t i = 0; i < kJoyActionCount; ++i) {
        if (i == 6) {
            box_line(std::string(" ") + th.dim + "── ปุ่มลัดหน้าต่างเกม (Window Shortcuts) ──" + th.reset);
        }
        const auto action = static_cast<JoyAction>(i);
        const bool row_sel = (cursor_row_ == static_cast<int>(i));
        const bool is_active = evaluated_.active[i];
        const auto conflicts = prof.find_conflicts(action);

        std::string b0 = format_joy_binding_display(prof.bindings[i][0], current_hints_);
        std::string b1 = format_joy_binding_display(prof.bindings[i][1], current_hints_);
        std::string p0 = pad_utf8_right(" " + b0 + " ", bind_w);
        std::string p1 = pad_utf8_right(" " + b1 + " ", bind_w);

        if (row_sel && cursor_col_ == 0) {
            const char* hi = (mode_ == SetupMode::CaptureSingle || mode_ == SetupMode::CaptureWizard)
                ? th.yellow : th.invert;
            p0 = std::string(hi) + p0 + th.reset;
        }
        if (row_sel && cursor_col_ == 1) {
            const char* hi = (mode_ == SetupMode::CaptureSingle) ? th.yellow : th.invert;
            p1 = std::string(hi) + p1 + th.reset;
        }

        std::string live = is_active
            ? (std::string(th.green) + "[●]" + th.reset)
            : (std::string(th.dim) + "[ ]" + th.reset);
        if (!conflicts.empty()) {
            live += std::string(" ") + th.red + "[!ซ้ำ]" + th.reset;
        }

        std::string prefix = row_sel ? ">" : " ";
        box_line(prefix + pad_utf8_right(joy_action_label(action), label_w) + "  " +
                 p0 + "  " + p1 + "  " + pad_utf8_right(live, status_w));
    }

    // Deadzone row
    hline("├", "─", "┤");
    const bool dz_sel = (cursor_row_ == kDeadzoneRow);
    std::string dz_str = (dz_sel ? ">" : " ") + std::string("Deadzone (←/→ ปรับทีละ 0.05): ") +
                         (dz_sel ? th.invert : "") + " " + format_double_2(prof.deadzone) + " " +
                         (dz_sel ? th.reset : "") + "  " + render_deadzone_bar(prof.deadzone);
    box_line(dz_str);

    const bool rumble_sel = (cursor_row_ == kRumbleRow);
    const std::string rumble_badge = prof.rumble_enabled
        ? (std::string(th.green) + " เปิด (ON)  " + th.reset)
        : (std::string(th.dim) + " ปิด (OFF) " + th.reset);
    std::string rumble_cap = "  (ยังไม่ต่อจอย)";
    if (current_snap_.connected) {
        rumble_cap = current_snap_.has_rumble
            ? (std::string("  ") + th.green + "(จอยรองรับ)" + th.reset)
            : (std::string("  ") + th.yellow + "(จอยไม่รองรับ)" + th.reset);
    }
    std::string rumble_line = (rumble_sel ? ">" : " ") +
                              std::string("Rumble สั่นจอย (←/→ สลับ, T ทดสอบ): ") +
                              (rumble_sel ? th.invert : "") + "[" + rumble_badge + "]" +
                              (rumble_sel ? th.reset : "") + rumble_cap;
    box_line(rumble_line);
    box_line(std::string(" ") + th.dim + "หมายเหตุ: แป้น D-Pad ซ้าย/ขวา ทำงานอัตโนมัติเสมอ (ไม่ต้องตั้งค่า)" + th.reset);

    // Live raw monitor & mini preview
    hline("├", "─", "┤");
    if (current_snap_.connected) {
        std::string btn_line = " ปุ่มสด: ";
        bool any_btn = false;
        for (std::size_t b = 0; b < current_snap_.buttons.size(); ++b) {
            if (current_snap_.buttons[b]) {
                btn_line += std::string(th.green) + "[" + std::to_string(b) + "]" + th.reset + " ";
                any_btn = true;
            }
        }
        if (!any_btn) {
            btn_line += std::string(th.dim) + "(ไม่มี)" + th.reset;
        }
        if (!current_snap_.hats.empty()) {
            btn_line += "   Hat0: " + format_hat_state(current_snap_.hats[0]);
        }
        box_line(btn_line);

        const std::size_t n_axes = current_snap_.axes.size();
        for (std::size_t a = 0; a < n_axes; a += 2) {
            std::ostringstream pair;
            pair << " A" << a << " " << std::setw(6) << current_snap_.axes[a] << " "
                 << render_axis_bar(current_snap_.axes[a]);
            if (a + 1 < n_axes) {
                pair << "   A" << (a + 1) << " " << std::setw(6) << current_snap_.axes[a + 1] << " "
                     << render_axis_bar(current_snap_.axes[a + 1]);
            }
            box_line(pair.str());
        }
    } else {
        box_line(std::string(" ") + th.dim + "ค่าดิบสด: (เสียบจอยเพื่อดูปุ่ม / Hat / แกนแอนะล็อกแบบเรียลไทม์)" + th.reset);
    }

    // Mini Mappy preview
    std::string dir = "· IDLE ·";
    if (evaluated_.controls.p1_left) {
        dir = std::string(th.green) + "◄ LEFT  " + th.reset;
    } else if (evaluated_.controls.p1_right) {
        dir = std::string(th.green) + "  RIGHT ►" + th.reset;
    }
    std::string door = evaluated_.controls.p1_button ? (std::string(th.green) + "[ประตู●]" + th.reset) : "[ประตู ]";
    std::string coin = evaluated_.controls.coin1 ? (std::string(th.green) + "[เหรียญ●]" + th.reset) : "[เหรียญ ]";
    std::string st1 = evaluated_.controls.start1 ? (std::string(th.green) + "[1P●]" + th.reset) : "[1P ]";
    std::string st2 = evaluated_.controls.start2 ? (std::string(th.green) + "[2P●]" + th.reset) : "[2P ]";
    box_line(" ทดสอบเกม: [ " + dir + " ]  " + door + " " + coin + " " + st1 + " " + st2);

    // Status & footer
    hline("├", "─", "┤");
    std::string status_color = "";
    if (mode_ == SetupMode::CaptureSingle || mode_ == SetupMode::CaptureWizard || mode_ == SetupMode::ConfirmQuit) {
        status_color = th.yellow;
    }
    std::string status_line = " " + status_color + status_message_ + th.reset;
    if ((mode_ == SetupMode::CaptureSingle || mode_ == SetupMode::CaptureWizard) && !capturer_.is_armed()) {
        status_line += std::string(" ") + th.dim + "(รอปล่อยปุ่ม/ก้าน...)" + th.reset;
    }
    box_line(status_line);

    if (mode_ == SetupMode::CaptureSingle) {
        box_line(" [กดปุ่ม/โยกจอยเพื่อผูก]  Del ล้างช่อง  Esc ยกเลิก");
    } else if (mode_ == SetupMode::CaptureWizard) {
        box_line(" [Quick Wizard] กดปุ่ม/โยกจอยเพื่อผูก  Tab/Space ข้าม  Del ล้าง  Esc ออก");
    } else if (mode_ == SetupMode::ConfirmQuit) {
        box_line(" [ยังไม่บันทึก] S/Y บันทึกและออก  Q/N ทิ้งการแก้ไขและออก  Esc ยกเลิก");
    } else {
        box_line(" ↑↓เลือก ←→ช่อง/Deadzone/Rumble Enterจับ Delล้าง Wตั้งค่าเร็ว Pมาตรฐาน Tสั่น []จอย Sบันทึก Qออก");
    }
    hline("└", "─", "┘");
    return out;
}

}  // namespace mappy
