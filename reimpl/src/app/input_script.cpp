#include "app/input_script.hpp"

#include <algorithm>
#include <cstdlib>
#include <fstream>
#include <sstream>

namespace mappy {

namespace {

bool parse_button(const std::string& token, InputScript::Button& out) {
    if (token == "coin1") {
        out = InputScript::Button::Coin1;
    } else if (token == "coin2") {
        out = InputScript::Button::Coin2;
    } else if (token == "service1") {
        out = InputScript::Button::Service1;
    } else if (token == "start1") {
        out = InputScript::Button::Start1;
    } else if (token == "start2") {
        out = InputScript::Button::Start2;
    } else if (token == "p1_left") {
        out = InputScript::Button::P1Left;
    } else if (token == "p1_right") {
        out = InputScript::Button::P1Right;
    } else if (token == "p1_button") {
        out = InputScript::Button::P1Button;
    } else if (token == "p2_left") {
        out = InputScript::Button::P2Left;
    } else if (token == "p2_right") {
        out = InputScript::Button::P2Right;
    } else if (token == "p2_button") {
        out = InputScript::Button::P2Button;
    } else {
        return false;
    }
    return true;
}

}  // namespace

bool InputScript::load(const std::filesystem::path& path, std::string& error) {
    events_.clear();
    reset();

    if (path.empty()) {
        return true;
    }

    std::ifstream in(path);
    if (!in) {
        error = "cannot open input script: " + path.string();
        return false;
    }

    std::string line;
    std::size_t line_no = 0;
    std::size_t order = 0;
    while (std::getline(in, line)) {
        ++line_no;
        const auto hash = line.find('#');
        if (hash != std::string::npos) {
            line.erase(hash);
        }
        std::istringstream iss(line);
        std::string step_str;
        std::string btn_str;
        std::string action_str;
        std::string extra;
        if (!(iss >> step_str)) {
            continue;
        }
        if (!(iss >> btn_str >> action_str) || (iss >> extra)) {
            error = path.string() + ":" + std::to_string(line_no) + ": expected '<step> <button> press|release'";
            return false;
        }

        char* end = nullptr;
        const long long raw_step = std::strtoll(step_str.c_str(), &end, 10);
        if (*end != '\0' || raw_step < 0) {
            error = path.string() + ":" + std::to_string(line_no) + ": invalid step index '" + step_str + "'";
            return false;
        }

        Button button = Button::Coin1;
        if (!parse_button(btn_str, button)) {
            error = path.string() + ":" + std::to_string(line_no) + ": unknown button '" + btn_str + "'";
            return false;
        }

        bool pressed = false;
        if (action_str == "press") {
            pressed = true;
        } else if (action_str == "release") {
            pressed = false;
        } else {
            error = path.string() + ":" + std::to_string(line_no) + ": expected press or release";
            return false;
        }

        events_.push_back(Event{static_cast<uint64_t>(raw_step), order++, button, pressed});
    }

    std::stable_sort(events_.begin(), events_.end(), [](const Event& a, const Event& b) {
        if (a.step_index != b.step_index) {
            return a.step_index < b.step_index;
        }
        return a.order < b.order;
    });
    return true;
}

void InputScript::reset() {
    cursor_ = 0;
    held_ = ControlState{};
}

ControlStepEvents InputScript::step_events(uint64_t step_index) {
    ControlStepEvents acc;
    while (cursor_ < events_.size() && events_[cursor_].step_index <= step_index) {
        const Event& ev = events_[cursor_++];
        const ControlState prev = held_;
        switch (ev.button) {
            case Button::Coin1:
                held_.coin1 = ev.pressed;
                break;
            case Button::Coin2:
                held_.coin2 = ev.pressed;
                break;
            case Button::Service1:
                held_.service1 = ev.pressed;
                break;
            case Button::Start1:
                held_.start1 = ev.pressed;
                break;
            case Button::Start2:
                held_.start2 = ev.pressed;
                break;
            case Button::P1Left:
                held_.p1_left = ev.pressed;
                break;
            case Button::P1Right:
                held_.p1_right = ev.pressed;
                break;
            case Button::P1Button:
                held_.p1_button = ev.pressed;
                break;
            case Button::P2Left:
            case Button::P2Right:
            case Button::P2Button:
                break;
        }
        const ControlStepEvents delta = compute_step_events(prev, held_);
        acc.coins_inserted += delta.coins_inserted;
        acc.start1_pressed = acc.start1_pressed || delta.start1_pressed;
        acc.start2_pressed = acc.start2_pressed || delta.start2_pressed;
        acc.p1_door_pressed = acc.p1_door_pressed || delta.p1_door_pressed;
        acc.p1_input.action_door = acc.p1_input.action_door || delta.p1_input.action_door;
    }
    // Left takes priority when both directions are held simultaneously.
    if (held_.p1_left) {
        acc.p1_input.move_x = -1;
    } else if (held_.p1_right) {
        acc.p1_input.move_x = 1;
    }
    return acc;
}

}  // namespace mappy
