#!/usr/bin/env python3
"""Automated checks for shared keyboard/joystick INI config, input evaluation, TUI, and CLI."""

import os
import pty
import select
import shlex
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OBJ_DIR = ROOT / "build" / "reimpl"
JOY_BIN = ROOT / "reimpl" / "control-setup"
MAPPY_BIN = ROOT / "reimpl" / "mappy"

failures = []


def check(ok, message):
    print(f"[{'ok' if ok else 'FAIL'}] {message}")
    if not ok:
        failures.append(message)


def pkg_flags(kind):
    proc = subprocess.run(
        ["pkg-config", kind, "sdl2"],
        capture_output=True, text=True, check=True,
    )
    return shlex.split(proc.stdout)


def run_cpp_harness():
    harness_src = r"""
#include "core/rumble_events.hpp"
#include "platform/joystick_config.hpp"
#include "platform/joystick_input.hpp"
#include "platform/keyboard_input.hpp"
#include "tui/setup_app.hpp"
#include "tui/terminal.hpp"
#include "world/mappy_actor.hpp"

#include <SDL.h>

#include <cassert>
#include <cmath>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

using namespace mappy;

namespace {

int g_failures = 0;

void expect(bool cond, const std::string& msg) {
    std::cout << (cond ? "[ok] " : "[FAIL] ") << msg << "\n";
    if (!cond) {
        ++g_failures;
    }
}

void test_config_roundtrip_and_errors(const std::filesystem::path& tmp) {
    JoystickConfig cfg;
    cfg.version = 1;
    cfg.preferred_guid = "0300AAFF";

    JoyProfile& p1 = cfg.upsert_profile("0300AAFF", "Pad #1 Pro");
    p1.deadzone = 0.35;
    p1.assign_binding(JoyAction::P1Left, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1});
    p1.assign_binding(JoyAction::P1Left, 1, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, -1});
    p1.assign_binding(JoyAction::P1Right, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Right, 1});
    p1.assign_binding(JoyAction::P1Right, 1, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, 1});
    p1.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Button, 0, JoyHatDir::Up, 1});
    p1.assign_binding(JoyAction::P1Button, 1, JoyBinding{JoyBindKind::Button, 0, JoyHatDir::Up, 1});  // dedupe
    p1.assign_binding(JoyAction::Start1, 0, JoyBinding{JoyBindKind::Button, 7, JoyHatDir::Up, 1});
    p1.assign_binding(JoyAction::Quit, 0, JoyBinding{JoyBindKind::Button, 8, JoyHatDir::Up, 1});

    expect(p1.bindings[static_cast<std::size_t>(JoyAction::P1Button)][1].is_none(),
           "assign_binding deduplicates identical Secondary binding");

    // Assign same binding to Reset to verify conflict detection.
    p1.assign_binding(JoyAction::Reset, 0, JoyBinding{JoyBindKind::Button, 7, JoyHatDir::Up, 1});
    const auto start1_conflicts = p1.find_conflicts(JoyAction::Start1);
    expect(start1_conflicts.size() == 1 && start1_conflicts[0] == JoyAction::Reset,
           "find_conflicts detects shared binding across actions");

    // Multi-GUID profile
    JoyProfile& p2 = cfg.upsert_profile("0000111122223333", "Second Stick");
    p2.deadzone = 0.01;  // clamped on serialize/parse
    p2.rumble_enabled = false;
    p2.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Button, 2, JoyHatDir::Up, 1});

    cfg.keyboard.assign_binding(JoyAction::P1Left, 2, KeyBinding{SDLK_x});
    cfg.keyboard.assign_binding(JoyAction::Quit, 0, KeyBinding{SDLK_F10});

    const std::string text = serialize_joystick_config(cfg);
    JoystickConfig parsed;
    std::string err;
    expect(parse_joystick_config(text, parsed, err), "parse_joystick_config succeeds on serialized INI: " + err);
    expect(parsed.preferred_guid == "0300aaff", "preferred_guid normalized to lowercase");
    expect(parsed.profiles.size() == 2, "round-trip keeps both GUID profiles");

    const JoyProfile* rp1 = parsed.find_profile("0300AAFF");
    expect(rp1 != nullptr && rp1->name == "Pad #1 Pro", "device name containing '#' preserved verbatim");
    expect(rp1 != nullptr && std::abs(rp1->deadzone - 0.35) < 1e-6, "deadzone preserved");
    expect(rp1 != nullptr && rp1->rumble_enabled, "rumble = on round-trips accurately");
    expect(rp1 != nullptr && format_joy_binding(rp1->bindings[0][0]) == "hat0:left" &&
               format_joy_binding(rp1->bindings[0][1]) == "axis0:-",
           "hat and axis bindings round-trip accurately");
    expect(rp1 != nullptr && format_joy_binding(rp1->bindings[static_cast<std::size_t>(JoyAction::Quit)][0]) == "btn8",
           "window shortcut binding round-trips accurately");

    const JoyProfile* rp2 = parsed.find_profile("0000111122223333");
    expect(rp2 != nullptr && std::abs(rp2->deadzone - kMinDeadzone) < 1e-6, "deadzone clamped to kMinDeadzone");
    expect(rp2 != nullptr && !rp2->rumble_enabled, "rumble = off round-trips accurately");

    expect(text.find("[keyboard]") != std::string::npos &&
               parsed.keyboard.bindings[static_cast<std::size_t>(JoyAction::P1Left)][2].keycode == SDLK_x &&
               parsed.keyboard.bindings[static_cast<std::size_t>(JoyAction::Quit)][0].keycode == SDLK_F10,
           "keyboard bindings round-trip in the shared INI");
    expect(parsed.keyboard.bindings[static_cast<std::size_t>(JoyAction::P1Button)][2].keycode == SDLK_LCTRL &&
               format_key_binding(parsed.keyboard.bindings[static_cast<std::size_t>(JoyAction::P1Button)][2]) == "LCtrl",
           "default Space/Z/LCtrl door bindings survive legacy config compatibility");

    JoystickConfig bad_keyboard_cfg;
    std::string bad_keyboard_err;
    expect(!parse_joystick_config("version = 1\n[keyboard]\np1_left = NotARealKey\n", bad_keyboard_cfg, bad_keyboard_err) &&
               bad_keyboard_err.find("line 3:") != std::string::npos,
           "unknown keyboard key reports line number: " + bad_keyboard_err);
    expect(!parse_joystick_config("version = 1\n[keyboard]\np1_left = Left, A, X, Q\n", bad_keyboard_cfg, bad_keyboard_err) &&
               bad_keyboard_err.find("at most 3") != std::string::npos,
           "keyboard parser rejects more than three bindings");

    // Legacy INI without rumble key defaults to rumble_enabled = true.
    JoystickConfig legacy_cfg;
    expect(parse_joystick_config("version = 1\n[profile.legacy]\np1_left = hat0:left, none\n", legacy_cfg, err) &&
               legacy_cfg.find_profile("legacy") != nullptr && legacy_cfg.find_profile("legacy")->rumble_enabled,
           "legacy INI omitting rumble defaults to enabled");

    // Legacy INI with coin1 and start2 parses cleanly and omits both on serialize.
    JoystickConfig legacy_coin_cfg;
    const std::string legacy_serialized =
        parse_joystick_config(
            "version = 1\n[profile.legacycoin]\np1_left = hat0:left, none\ncoin1 = btn6, none\nstart1 = btn7, none\nstart2 = btn9, none\n",
            legacy_coin_cfg, err)
            ? serialize_joystick_config(legacy_coin_cfg)
            : "PARSE_ERROR";
    expect(legacy_coin_cfg.find_profile("legacycoin") != nullptr &&
               legacy_serialized != "PARSE_ERROR" &&
               legacy_serialized.find("coin1") == std::string::npos &&
               legacy_serialized.find("start2") == std::string::npos,
           "legacy INI with coin1 and start2 parses cleanly and omits both on serialize");

    // Malformed rumble value returns line-numbered error.
    JoystickConfig bad_rumble_cfg;
    std::string bad_rumble_err;
    expect(!parse_joystick_config("version = 1\n[profile.abcd]\nrumble = maybe\n", bad_rumble_cfg, bad_rumble_err) &&
               bad_rumble_err.find("line 3:") != std::string::npos,
           "malformed rumble value reports line number: " + bad_rumble_err);

    // Dedupe primary overwrite clears matching secondary.
    JoyProfile dedupe = *rp1;
    dedupe.assign_binding(JoyAction::P1Left, 0, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, -1});
    expect(dedupe.bindings[0][1].is_none(), "assign_binding on Primary clears matching Secondary");

    // Malformed INI returns line-numbered error.
    std::string bad_err;
    JoystickConfig bad_cfg;
    const bool bad_ok = parse_joystick_config(
        "version = 1\n[profile.abcd]\np1_left = hat0:diagonal\n", bad_cfg, bad_err);
    expect(!bad_ok && bad_err.find("line 3:") != std::string::npos,
           "malformed binding reports line number: " + bad_err);

    // Atomic save creates parent directories and leaves no .tmp file behind.
    const std::filesystem::path save_path = tmp / "nested" / "mappy" / "joystick.ini";
    expect(save_joystick_config_atomic(save_path, cfg, err), "save_joystick_config_atomic creates parent dirs: " + err);
    expect(std::filesystem::exists(save_path), "saved joystick.ini exists");
    expect(!std::filesystem::exists(std::filesystem::path(save_path.string() + ".tmp")),
           "atomic save leaves no .tmp file");

    bool existed = false;
    JoystickConfig loaded;
    expect(load_joystick_config_file(save_path, loaded, existed, err) && existed && loaded.profiles.size() == 2,
           "load_joystick_config_file reloads saved INI");

    JoystickConfig missing;
    expect(load_joystick_config_file(tmp / "does-not-exist.ini", missing, existed, err) && !existed,
           "load_joystick_config_file succeeds with existed=false when file missing");

    // Path resolution: CLI override, XDG_CONFIG_HOME, HOME.
    expect(resolve_joystick_config_path("/custom/joy.ini") == std::filesystem::path("/custom/joy.ini"),
           "resolve_joystick_config_path prefers CLI override");
    setenv("XDG_CONFIG_HOME", "/tmp/xdg_test", 1);
    setenv("HOME", "/tmp/home_test", 1);
    expect(default_joystick_config_path() == std::filesystem::path("/tmp/xdg_test/mappy/joystick.ini"),
           "default_joystick_config_path prefers XDG_CONFIG_HOME");
    unsetenv("XDG_CONFIG_HOME");
    expect(default_joystick_config_path() == std::filesystem::path("/tmp/home_test/.config/mappy/joystick.ini"),
           "default_joystick_config_path falls back to HOME/.config");
}

void test_evaluator_hysteresis_and_hat() {
    JoyProfile profile;
    profile.guid = "test";
    profile.deadzone = 0.40;  // act ~= 13107, rel ~= 10485
    profile.assign_binding(JoyAction::P1Left, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1});
    profile.assign_binding(JoyAction::P1Left, 1, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, -1});
    profile.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Button, 2, JoyHatDir::Up, 1});
    profile.assign_binding(JoyAction::Reset, 0, JoyBinding{JoyBindKind::Button, 9, JoyHatDir::Up, 1});

    JoyProfileEvaluator eval;
    RawJoystickSnapshot snap;
    snap.connected = true;
    snap.buttons.assign(12, false);
    snap.hats.assign(1, SDL_HAT_CENTERED);
    snap.axes.assign(6, 0);

    // Diagonal hat LEFTUP still activates p1_left.
    snap.hats[0] = SDL_HAT_LEFTUP;
    auto r1 = eval.evaluate(profile, snap);
    expect(r1.controls.p1_left && !r1.controls.p1_right, "diagonal hat SDL_HAT_LEFTUP keeps p1_left active");

    // Reset hat, test axis hysteresis.
    snap.hats[0] = SDL_HAT_CENTERED;
    snap.axes[0] = -12000;  // below act_thresh (~13107)
    expect(!eval.evaluate(profile, snap).controls.p1_left, "axis below deadzone does not activate");

    snap.axes[0] = -15000;  // above act_thresh
    expect(eval.evaluate(profile, snap).controls.p1_left, "axis past deadzone activates");

    snap.axes[0] = -11500;  // inside hysteresis band (between 10485 and 13107)
    expect(eval.evaluate(profile, snap).controls.p1_left, "axis stays latched inside release hysteresis band");

    snap.axes[0] = -9000;   // below rel_thresh
    expect(!eval.evaluate(profile, snap).controls.p1_left, "axis releases below hysteresis threshold");

    // Buttons & shortcuts.
    snap.buttons[2] = true;
    snap.buttons[9] = true;
    auto r2 = eval.evaluate(profile, snap);
    expect(r2.controls.p1_button && r2.shortcuts.reset, "button and window shortcut activate correctly");

    // Disconnect clears everything and resets hysteresis latch.
    snap.axes[0] = -25000;
    expect(eval.evaluate(profile, snap).controls.p1_left, "axis latched before disconnect");
    snap.connected = false;
    auto r3 = eval.evaluate(profile, snap);
    expect(!r3.controls.p1_left && !r3.controls.p1_button && !r3.shortcuts.reset,
           "disconnect immediately zeroes controls and shortcuts");

    snap.connected = true;
    snap.buttons.assign(12, false);
    snap.axes[0] = -11500;  // would stay active only if latch survived disconnect
    expect(!eval.evaluate(profile, snap).controls.p1_left, "disconnect clears hysteresis latch");
}

void test_auto_dpad_without_setup() {
    RawJoystickSnapshot snap;
    snap.connected = true;
    snap.buttons.assign(16, false);
    snap.hats.assign(1, SDL_HAT_CENTERED);
    snap.axes.assign(6, 0);

    JoyProfileEvaluator eval;

    // 1. Empty profile: hat0:left / hat0:leftup / hat0:right work automatically.
    JoyProfile empty_profile;
    snap.hats[0] = SDL_HAT_LEFT;
    expect(eval.evaluate(empty_profile, snap).controls.p1_left,
           "empty profile automatically maps hat0:left to p1_left");
    snap.hats[0] = SDL_HAT_LEFTUP;
    expect(eval.evaluate(empty_profile, snap).controls.p1_left,
           "empty profile automatically maps diagonal hat SDL_HAT_LEFTUP to p1_left");
    snap.hats[0] = SDL_HAT_RIGHT;
    auto er = eval.evaluate(empty_profile, snap);
    expect(er.controls.p1_right && !er.controls.p1_left,
           "empty profile automatically maps hat0:right to p1_right");

    // 2. Profile that binds only analog stick still allows automatic D-pad Left/Right.
    JoyProfile stick_only;
    stick_only.assign_binding(JoyAction::P1Left, 0, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, -1});
    stick_only.assign_binding(JoyAction::P1Right, 0, JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, 1});
    snap.hats[0] = SDL_HAT_LEFT;
    expect(eval.evaluate(stick_only, snap).controls.p1_left,
           "stick-only profile still activates p1_left from D-pad left automatically");
    snap.hats[0] = SDL_HAT_RIGHT;
    expect(eval.evaluate(stick_only, snap).controls.p1_right,
           "stick-only profile still activates p1_right from D-pad right automatically");

    // 3. Button-based D-pad reported by SDL_GameController works automatically.
    snap.hats[0] = SDL_HAT_CENTERED;
    const JoyBinding btn_left{JoyBindKind::Button, 13, JoyHatDir::Up, 1};
    const JoyBinding btn_right{JoyBindKind::Button, 14, JoyHatDir::Up, 1};
    snap.buttons[13] = true;
    expect(eval.evaluate(empty_profile, snap, btn_left, btn_right).controls.p1_left,
           "button-based D-pad left activates p1_left automatically");
    snap.buttons[13] = false;
    snap.buttons[14] = true;
    expect(eval.evaluate(empty_profile, snap, btn_left, btn_right).controls.p1_right,
           "button-based D-pad right activates p1_right automatically");
    snap.buttons[14] = false;

    // 4. If user explicitly binds hat0:left to another action, auto D-pad yields to it.
    JoyProfile rebound;
    rebound.assign_binding(JoyAction::Reset, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1});
    snap.hats[0] = SDL_HAT_LEFT;
    auto rr = eval.evaluate(rebound, snap);
    expect(rr.shortcuts.reset && !rr.controls.p1_left,
           "explicitly remapping hat0:left to Reset suppresses automatic p1_left");
}

void test_capturer_resting_baseline_and_wizard_guard() {
    JoyInputCapturer cap;
    RawJoystickSnapshot snap;
    snap.connected = true;
    snap.buttons.assign(11, false);
    snap.hats.assign(1, SDL_HAT_CENTERED);
    snap.axes.assign(6, 0);
    // Analog triggers resting at -32768 (axes 2 and 5 on Xbox-style pads).
    snap.axes[2] = -32768;
    snap.axes[5] = -32768;

    JoyBinding captured;
    cap.begin();
    expect(!cap.poll(snap, 0.30, captured) && cap.is_armed(),
           "capturer arms cleanly with triggers resting at -32768");
    expect(!cap.poll(snap, 0.30, captured) && cap.is_active(),
           "negative-resting triggers do not auto-fire after arming");

    // Pull right trigger (axis 5) clearly positive.
    snap.axes[5] = 25000;
    expect(cap.poll(snap, 0.30, captured) && format_joy_binding(captured) == "axis5:+",
           "trigger resting at -32768 captures as axis5:+ when pressed positive");

    // Return trigger to rest, test centered stick capture.
    snap.axes[5] = -32768;
    cap.begin();
    expect(!cap.poll(snap, 0.30, captured) && cap.is_armed(), "capturer re-arms at rest");
    snap.axes[0] = -28000;
    expect(cap.poll(snap, 0.30, captured) && format_joy_binding(captured) == "axis0:-",
           "centered stick left captures as axis0:-");

    // Wizard held-stick guard: stick is still held at -28000 right after previous step.
    cap.begin(JoyBinding{JoyBindKind::Axis, 0, JoyHatDir::Up, -1});
    expect(!cap.poll(snap, 0.30, captured) && !cap.is_armed(),
           "wizard guard stays unarmed while previous axis0:- is still held");
    snap.axes[0] = 0;
    expect(!cap.poll(snap, 0.30, captured) && cap.is_armed(),
           "wizard guard arms once previous axis0:- returns to center");
    snap.axes[0] = 26000;
    expect(cap.poll(snap, 0.30, captured) && format_joy_binding(captured) == "axis0:+",
           "wizard captures axis0:+ cleanly after release");
}

void test_terminal_helpers() {
    expect(utf8_display_width("เดินซ้าย") == 6, "utf8_display_width matches Thai combining marks ('เดินซ้าย' == 6)");
    expect(utf8_display_width("เปิด/ปิดประตู") == 10, "utf8_display_width handles Thai + ASCII ('เปิด/ปิดประตู' == 10)");
    expect(utf8_display_width("\x1b[32mช่องหลัก\x1b[0m") == 6, "utf8_display_width ignores ANSI color sequences");
    expect(utf8_display_width(pad_utf8_right("เดินซ้าย", 12)) == 12, "pad_utf8_right pads Thai text to target columns");

    expect(decode_ansi_input_bytes("\x1b[A").kind == TuiKeyKind::Up, "decode_ansi_input_bytes recognizes Up");
    expect(decode_ansi_input_bytes("\x1b[B").kind == TuiKeyKind::Down, "decode_ansi_input_bytes recognizes Down");
    expect(decode_ansi_input_bytes("\x1b[C").kind == TuiKeyKind::Right, "decode_ansi_input_bytes recognizes Right");
    expect(decode_ansi_input_bytes("\x1b[D").kind == TuiKeyKind::Left, "decode_ansi_input_bytes recognizes Left");
    expect(decode_ansi_input_bytes("\x1b[3~").kind == TuiKeyKind::Delete, "decode_ansi_input_bytes recognizes Delete");
    expect(decode_ansi_input_bytes("\x1b").kind == TuiKeyKind::Escape, "decode_ansi_input_bytes recognizes Escape");
    expect(decode_ansi_input_bytes("\r").kind == TuiKeyKind::Enter, "decode_ansi_input_bytes recognizes Enter");
    expect(decode_ansi_input_bytes("\t").kind == TuiKeyKind::Tab, "decode_ansi_input_bytes recognizes Tab");
    expect(decode_ansi_input_bytes("\x7f").kind == TuiKeyKind::Backspace, "decode_ansi_input_bytes recognizes Backspace");
    expect(decode_ansi_input_bytes("\x18").kind == TuiKeyKind::Cancel, "decode_ansi_input_bytes recognizes Ctrl+X cancel");
    auto ch = decode_ansi_input_bytes("W");
    expect(ch.kind == TuiKeyKind::Char && ch.ch == 'W', "decode_ansi_input_bytes recognizes printable char");
}

RawJoystickSnapshot make_rest_snap() {
    RawJoystickSnapshot snap;
    snap.connected = true;
    snap.instance_id = 1;
    snap.guid = "0300aabbccddeeff0011223344556677";
    snap.name = "Mock Pad";
    snap.is_game_controller = true;
    snap.buttons.assign(11, false);
    snap.hats.assign(1, SDL_HAT_CENTERED);
    snap.axes.assign(6, 0);
    snap.axes[2] = -32768;
    snap.axes[5] = -32768;
    return snap;
}

void test_setup_app_workflows() {
    JoystickConfig init_cfg;
    SetupApp app("/tmp/mock/joystick.ini", init_cfg, false);

    JoyProfile preset;
    preset.guid = "0300aabbccddeeff0011223344556677";
    preset.name = "Mock Pad";
    preset.assign_binding(JoyAction::P1Left, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Left, 1});
    preset.assign_binding(JoyAction::P1Right, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Right, 1});
    preset.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Button, 0, JoyHatDir::Up, 1});
    preset.assign_binding(JoyAction::Start1, 0, JoyBinding{JoyBindKind::Button, 7, JoyHatDir::Up, 1});

    ControllerHintMap hints;
    hints["btn0"] = "A";

    RawJoystickSnapshot snap = make_rest_snap();
    app.set_device_state(1, 0, snap, hints, preset);

    // Preset load
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 'p'});
    expect(app.is_dirty() && format_joy_binding(app.active_profile_view().bindings[2][0]) == "btn0",
           "SetupApp 'P' loads preset and marks dirty");

    // Clear binding
    app.handle_key(TuiKeyEvent{TuiKeyKind::Down, '\0'});  // P1Right
    app.handle_key(TuiKeyEvent{TuiKeyKind::Down, '\0'});  // P1Button
    app.handle_key(TuiKeyEvent{TuiKeyKind::Delete, '\0'});
    expect(app.active_profile_view().bindings[2][0].is_none(), "SetupApp Delete clears selected binding");

    // Single capture + conflict warning
    app.handle_key(TuiKeyEvent{TuiKeyKind::Enter, '\0'});
    expect(app.mode() == SetupMode::CaptureSingle, "SetupApp Enter starts CaptureSingle");
    app.update_joystick(snap);  // arm at rest
    snap.buttons[7] = true;     // same as Start1 -> conflict
    app.update_joystick(snap);
    snap.buttons[7] = false;
    expect(app.mode() == SetupMode::Navigate &&
               format_joy_binding(app.active_profile_view().bindings[2][0]) == "btn7",
           "SetupApp CaptureSingle binds btn7 and returns to Navigate");
    const std::string rendered_conflict = app.render(92, 32, false);
    expect(rendered_conflict.find("[!ซ้ำ]") != std::string::npos,
           "SetupApp render displays conflict marker [!ซ้ำ]");
    expect(rendered_conflict.find("หยอดเหรียญ") == std::string::npos &&
               rendered_conflict.find("[เหรียญ") == std::string::npos &&
               rendered_conflict.find("2P") == std::string::npos &&
               rendered_conflict.find("[2P") == std::string::npos,
           "SetupApp render omits legacy coin and 2P rows and preview badges");

    // Quick Setup Wizard: 4 core steps with Tab skip and held-stick release guard
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 'w'});
    expect(app.mode() == SetupMode::CaptureWizard, "SetupApp 'W' starts CaptureWizard");
    app.update_joystick(snap);  // arm step 1 (P1Left)
    snap.axes[0] = -28000;
    app.update_joystick(snap);  // captures axis0:-
    // Still holding stick left: step 2 (P1Right) must NOT capture axis0:- immediately.
    app.update_joystick(snap);
    expect(app.mode() == SetupMode::CaptureWizard && app.cursor_row() == static_cast<int>(JoyAction::P1Right),
           "SetupApp Wizard waits for held axis0:- release before arming step 2");
    snap.axes[0] = 0;
    app.update_joystick(snap);  // arm step 2
    snap.axes[0] = 28000;
    app.update_joystick(snap);  // captures axis0:+ for P1Right
    snap.axes[0] = 0;
    app.update_joystick(snap);  // arm step 3 (P1Button)
    snap.buttons[0] = true;
    app.update_joystick(snap);  // captures btn0
    snap.buttons[0] = false;
    app.handle_key(TuiKeyEvent{TuiKeyKind::Tab, '\0'});  // skip step 4 (Start1)
    expect(app.mode() == SetupMode::Navigate &&
               format_joy_binding(app.active_profile_view().bindings[0][0]) == "axis0:-" &&
               format_joy_binding(app.active_profile_view().bindings[1][0]) == "axis0:+",
           "SetupApp Wizard completes 4 steps with release guard and Tab skip");

    // Deadzone adjustment & clamping
    app.handle_key(TuiKeyEvent{TuiKeyKind::Up, '\0'});  // move explicitly to Deadzone row (row 8)
    while (app.cursor_row() != static_cast<int>(kJoyActionCount)) {
        app.handle_key(TuiKeyEvent{TuiKeyKind::Down, '\0'});
    }
    app.handle_key(TuiKeyEvent{TuiKeyKind::Right, '\0'});
    expect(std::abs(app.active_profile_view().deadzone - 0.35) < 1e-6, "SetupApp Deadzone increments by 0.05");
    for (int i = 0; i < 30; ++i) {
        app.handle_key(TuiKeyEvent{TuiKeyKind::Right, '\0'});
    }
    expect(std::abs(app.active_profile_view().deadzone - kMaxDeadzone) < 1e-6, "SetupApp Deadzone clamps to kMaxDeadzone");

    // ConfirmQuit: Esc cancels, S requests save & quit
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 'q'});
    expect(app.mode() == SetupMode::ConfirmQuit && !app.should_quit(), "SetupApp Q prompts ConfirmQuit when dirty");
    app.handle_key(TuiKeyEvent{TuiKeyKind::Escape, '\0'});
    expect(app.mode() == SetupMode::Navigate && !app.should_quit(), "SetupApp Esc cancels ConfirmQuit");

    // Test Rumble ('T') & Rumble toggle row (row 9)
    RumbleEvent r_ev = RumbleEvent::DoorHitMappy;
    snap.has_rumble = true;
    app.set_device_state(1, 0, snap, hints, preset);
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 't'});
    expect(app.consume_test_rumble_request(r_ev) &&
               app.status_message().find("Low 56% / High 70%, 115 ms") != std::string::npos,
           "SetupApp 'T' triggers uniform rumble test when supported and enabled");

    app.handle_key(TuiKeyEvent{TuiKeyKind::Down, '\0'});  // move to Rumble row (row 9)
    app.handle_key(TuiKeyEvent{TuiKeyKind::Right, '\0'});
    expect(!app.active_profile_view().rumble_enabled, "SetupApp Rumble row Right toggles rumble OFF");
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 't'});
    expect(!app.consume_test_rumble_request(r_ev), "SetupApp 'T' refuses rumble test while rumble is OFF");
    app.handle_key(TuiKeyEvent{TuiKeyKind::Enter, '\0'});
    expect(app.active_profile_view().rumble_enabled, "SetupApp Rumble row Enter toggles rumble ON");

    snap.has_rumble = false;
    app.set_device_state(1, 0, snap, hints, preset);
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 't'});
    expect(!app.consume_test_rumble_request(r_ev), "SetupApp 'T' refuses rumble test when device lacks rumble");

    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 'q'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 's'});
    JoystickConfig saved_cfg;
    expect(app.should_quit() && app.consume_save_request(saved_cfg), "SetupApp ConfirmQuit S saves and quits");
    expect(saved_cfg.profiles.size() == 1 && saved_cfg.preferred_guid == "0300aabbccddeeff0011223344556677",
           "SetupApp saved config holds active profile and preferred_guid");
}

void test_rumble_specs_and_mappy_actor() {
    expect(trampoline_rumble_for_bounce_count(0) == RumbleEvent::TrampolineBounce1, "bounce 0 -> Bounce1");
    expect(trampoline_rumble_for_bounce_count(1) == RumbleEvent::TrampolineBounce2, "bounce 1 -> Bounce2");
    expect(trampoline_rumble_for_bounce_count(2) == RumbleEvent::TrampolineBounce3, "bounce 2 -> Bounce3");
    expect(trampoline_rumble_for_bounce_count(3) == RumbleEvent::TrampolineBreak, "bounce 3 -> Break");
    expect(rumble_event_priority(RumbleEvent::DoorHitMappy) > rumble_event_priority(RumbleEvent::TrampolineBreak) &&
               rumble_event_priority(RumbleEvent::TrampolineBreak) > rumble_event_priority(RumbleEvent::TrampolineBounce3),
           "rumble priorities ordered DoorHit > Break > Bounce3");

    bool uniform_ok = true;
    for (int i = 0; i < kRumbleEventCount; ++i) {
        const RumbleProfileSpec s = rumble_spec_for(static_cast<RumbleEvent>(i));
        if (s.low_freq != 36700u || s.high_freq != 45875u || s.duration_ms != 115u) {
            uniform_ok = false;
        }
    }
    expect(uniform_ok, "all rumble events use uniform Low 56% / High 70% (115 ms) profile");

    MansionLayout layout = make_round_layout(1);
    std::vector<Trampoline> tramps;
    for (const auto& s : layout.shafts) {
        tramps.emplace_back(s.tramp_wx, s.tramp_uy, s.tramp_w);
    }
    std::vector<Door> doors;
    std::vector<std::string> sfx;
    std::vector<RumbleEvent> rumble;
    MappyActor actor;

    // Bounce #1 (green trampoline)
    actor.test_start_shaft_fall(0, layout.shafts[0].actor_center_wx, layout.shafts[0].tramp_uy - 23.0);
    for (int i = 0; i < 6; ++i) {
        actor.update(kSimStepSec, PlayerInput{}, layout, doors, tramps, sfx);
        actor.drain_rumble(rumble);
    }
    expect(rumble.size() == 1 && rumble[0] == RumbleEvent::TrampolineBounce1 && sfx.empty(),
           "MappyActor emits TrampolineBounce1 on green trampoline without touching sfx");

    // Break (red trampoline, bounce_count == 3)
    rumble.clear();
    tramps[0].increment_bounce();
    tramps[0].increment_bounce();
    tramps[0].increment_bounce();
    actor.test_start_shaft_fall(0, layout.shafts[0].actor_center_wx, layout.shafts[0].tramp_uy - 23.0);
    for (int i = 0; i < 6; ++i) {
        actor.update(kSimStepSec, PlayerInput{}, layout, doors, tramps, sfx);
        actor.drain_rumble(rumble);
    }
    expect(rumble.size() == 1 && rumble[0] == RumbleEvent::TrampolineBreak && sfx.empty(),
           "MappyActor emits TrampolineBreak on red trampoline without touching sfx");

    // Door knockback against Mappy (door hinged right, opening toward Mappy standing to its left)
    rumble.clear();
    DoorTimer timer;
    timer.set_running(true);
    Door d(100.0, 232.0, false, false, &timer);
    d.open();
    for (int i = 0; i < 4; ++i) {
        timer.advance(kSimStepSec);
        d.update(kSimStepSec);
    }
    doors.push_back(d);
    actor.test_place_on_floor(96.0, 240.0, true);
    actor.update(kSimStepSec, PlayerInput{}, layout, doors, tramps, sfx);
    actor.drain_rumble(rumble);
    expect(rumble.size() == 1 && rumble[0] == RumbleEvent::DoorHitMappy && sfx.empty(),
           "MappyActor emits DoorHitMappy on door knockback without touching sfx");
}

void test_keyboard_input() {
    KeyboardInput input;
    input.handle_key(SDLK_LEFT, true);
    expect(input.evaluate().controls.p1_left, "default Left key moves left");
    input.handle_key(SDLK_a, true);
    input.handle_key(SDLK_LEFT, false);
    expect(input.evaluate().controls.p1_left, "alternate A keeps left held after Left releases");
    input.handle_key(SDLK_a, false);
    expect(!input.evaluate().controls.p1_left, "releasing every left key clears movement");

    input.handle_key(SDLK_SPACE, true);
    input.handle_key(SDLK_LCTRL, true);
    input.handle_key(SDLK_SPACE, false);
    expect(input.evaluate().controls.p1_button, "LCtrl remains an independent default Door binding");
    input.clear();
    expect(!input.evaluate().controls.p1_button, "KeyboardInput clear releases held controls");

    KeyboardConfig custom;
    custom.assign_binding(JoyAction::P1Button, 0, KeyBinding{SDLK_x});
    custom.assign_binding(JoyAction::Quit, 0, KeyBinding{SDLK_F10});
    input.set_config(custom);
    input.handle_key(SDLK_x, true);
    input.handle_key(SDLK_F10, true);
    const auto evaluated = input.evaluate();
    expect(evaluated.controls.p1_button && evaluated.shortcuts.quit,
           "custom keyboard controls and window shortcuts activate together");
    input.handle_key(SDLK_x, false);
    input.handle_key(SDLK_F10, false);
    expect(!input.evaluate().controls.p1_button && !input.evaluate().shortcuts.quit,
           "custom keyboard shortcuts release cleanly");
}

void test_keyboard_setup_workflows() {
    JoystickConfig cfg;
    SetupApp app("/tmp/mock/joystick.ini", cfg, false);
    app.handle_key(TuiKeyEvent{TuiKeyKind::Tab, '\0'});
    expect(app.page() == SetupPage::Keyboard, "Tab switches SetupApp to Keyboard page");
    const std::string screen = app.render(92, 32, false);
    expect(screen.find("Mappy Control Setup") != std::string::npos &&
               screen.find("คีย์ 3") != std::string::npos && screen.find("LCtrl") != std::string::npos,
           "Keyboard page renders three columns and legacy LCtrl default");

    app.handle_key(TuiKeyEvent{TuiKeyKind::Right, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Right, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Enter, '\0'});
    expect(app.mode() == SetupMode::CaptureKeyboard, "Enter starts keyboard capture");
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 'x'});
    expect(app.mode() == SetupMode::Navigate && app.is_dirty() &&
               app.config().keyboard.bindings[0][2].keycode == SDLK_x,
           "keyboard capture assigns the third binding");

    while (app.cursor_row() != static_cast<int>(JoyAction::Quit)) {
        app.handle_key(TuiKeyEvent{TuiKeyKind::Down, '\0'});
    }
    app.handle_key(TuiKeyEvent{TuiKeyKind::Left, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Left, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Enter, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Escape, '\0'});
    expect(app.mode() == SetupMode::Navigate &&
               app.config().keyboard.bindings[static_cast<std::size_t>(JoyAction::Quit)][0].keycode == SDLK_ESCAPE,
           "Escape is capturable as the Quit binding");

    app.handle_key(TuiKeyEvent{TuiKeyKind::Right, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Enter, '\0'});
    app.handle_key(TuiKeyEvent{TuiKeyKind::Cancel, '\0'});
    expect(app.mode() == SetupMode::Navigate &&
               app.config().keyboard.bindings[static_cast<std::size_t>(JoyAction::Quit)][1].is_none(),
           "Ctrl+X cancels keyboard capture without changing the binding");

    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 'p'});
    expect(app.config().keyboard.bindings[0][2].is_none() &&
               app.config().keyboard.bindings[0][0].keycode == SDLK_LEFT,
           "P restores all default keyboard bindings");
    app.handle_key(TuiKeyEvent{TuiKeyKind::Char, 's'});
    JoystickConfig saved;
    expect(app.consume_save_request(saved) && saved.keyboard.bindings[0][0].keycode == SDLK_LEFT,
           "keyboard-only setup saves without a connected joystick");
}

void test_combine_control_states() {
    ControlState kb;
    kb.p1_left = true;

    ControlState joy;
    joy.p1_right = true;
    joy.p1_button = true;
    joy.start1 = true;

    const ControlState combined = combine_control_states(kb, joy);
    expect(combined.p1_left && combined.p1_right && combined.p1_button &&
               combined.start1,
           "combine_control_states performs field-wise logical OR");

    // Releasing keyboard left must not drop joystick left.
    kb.p1_left = false;
    joy.p1_left = true;
    expect(combine_control_states(kb, joy).p1_left,
           "combine_control_states keeps held joystick direction after keyboard release");
}

}  // namespace

int main(int argc, char** argv) {
    assert(argc == 2);
    const std::filesystem::path tmp(argv[1]);
    test_config_roundtrip_and_errors(tmp);
    test_evaluator_hysteresis_and_hat();
    test_auto_dpad_without_setup();
    test_capturer_resting_baseline_and_wizard_guard();
    test_terminal_helpers();
    test_setup_app_workflows();
    test_rumble_specs_and_mappy_actor();
    test_keyboard_input();
    test_keyboard_setup_workflows();
    test_combine_control_states();
    return g_failures == 0 ? 0 : 1;
}
"""
    with tempfile.TemporaryDirectory(prefix="mappy-joy-test-") as tmp_dir:
        tmp = Path(tmp_dir)
        cpp = tmp / "harness.cpp"
        exe = tmp / "harness"
        cpp.write_text(harness_src)
        cmd = [
            "g++", "-std=c++17", "-O2", "-Wall", "-Wextra", "-Wpedantic",
            "-I", str(ROOT / "reimpl" / "src"),
            *pkg_flags("--cflags"),
            str(cpp),
            str(OBJ_DIR / "platform" / "joystick_config.o"),
            str(OBJ_DIR / "platform" / "joystick_input.o"),
            str(OBJ_DIR / "platform" / "keyboard_input.o"),
            str(OBJ_DIR / "tui" / "terminal.o"),
            str(OBJ_DIR / "tui" / "setup_app.o"),
            str(OBJ_DIR / "world" / "mappy_actor.o"),
            str(OBJ_DIR / "world" / "trampoline.o"),
            str(OBJ_DIR / "world" / "door.o"),
            str(OBJ_DIR / "world" / "mansion_layout.o"),
            *pkg_flags("--libs"),
            "-o", str(exe),
        ]
        build = subprocess.run(cmd, capture_output=True, text=True)
        check(build.returncode == 0, f"compile joystick unit harness cleanly (exit {build.returncode})")
        if build.returncode != 0:
            print(build.stderr, file=sys.stderr)
            return
        run = subprocess.run([str(exe), str(tmp / "fs")], capture_output=True, text=True)
        for line in run.stdout.splitlines():
            print(line)
            if line.startswith("[FAIL]"):
                failures.append(line)
        check(run.returncode == 0, f"joystick unit harness exit code == 0 (got {run.returncode})")


def img_pkg_flags(kind):
    has_sdl_img = subprocess.run(["pkg-config", "--exists", "SDL2_image"]).returncode == 0
    pkgs = ["sdl2", "SDL2_ttf", "SDL2_image" if has_sdl_img else "libpng"]
    proc = subprocess.run(["pkg-config", kind, *pkgs], capture_output=True, text=True, check=True)
    flags = shlex.split(proc.stdout)
    if kind == "--cflags" and has_sdl_img:
        flags.append("-DHAVE_SDL2_IMAGE=1")
    return flags


def run_pause_menu_harness():
    harness_src = r"""
#include "app/game_session.hpp"
#include "app/pause_menu.hpp"
#include "core/constants.hpp"
#include "core/hud.hpp"
#include "platform/joystick_input.hpp"
#include "platform/keyboard_input.hpp"
#include "platform/sdl_renderer.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <cassert>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <string>
#include <vector>

using namespace mappy;

namespace {

int g_failures = 0;

void expect(bool cond, const std::string& msg) {
    std::cout << (cond ? "[ok] " : "[FAIL] ") << msg << "\n";
    if (!cond) {
        ++g_failures;
    }
}

Uint32 read_pixel(SDL_Surface* surf, int x, int y) {
    const auto* row = static_cast<const uint8_t*>(surf->pixels) + y * surf->pitch;
    return reinterpret_cast<const uint32_t*>(row)[x];
}

void test_pause_menu_logic_and_draw_commands() {
    PauseMenu menu;
    FrameDrawList closed_list;
    menu.append_draw_commands(closed_list);
    expect(!menu.is_open() &&
               closed_list.overlay_rects.empty() &&
               closed_list.overlay_images.empty() &&
               closed_list.overlay_texts.empty(),
           "closed PauseMenu emits no overlay draw commands");

    menu.open();
    expect(menu.is_open() && menu.selected() == PauseItem::Resume,
           "PauseMenu::open resets selection to Resume");

    PauseMenuInput both{true, true, false, false};
    expect(menu.handle_input(both) == PauseAction::None && menu.selected() == PauseItem::Resume,
           "simultaneous up and down keeps PauseMenu selection unchanged");

    PauseMenuInput down{false, true, false, false};
    PauseMenuInput up{true, false, false, false};
    PauseMenuInput confirm{false, false, true, false};
    PauseMenuInput cancel{false, false, false, true};

    menu.handle_input(down);
    expect(menu.selected() == PauseItem::EndGame, "down moves Resume -> EndGame");
    menu.handle_input(down);
    expect(menu.selected() == PauseItem::Quit, "down moves EndGame -> Quit");
    menu.handle_input(down);
    expect(menu.selected() == PauseItem::Resume, "down wraps Quit -> Resume");
    menu.handle_input(up);
    expect(menu.selected() == PauseItem::Quit, "up wraps Resume -> Quit");
    menu.handle_input(up);
    expect(menu.selected() == PauseItem::EndGame, "up moves Quit -> EndGame");

    FrameDrawList open_list;
    menu.append_draw_commands(open_list);
    expect(open_list.overlay_rects.size() == 10,
           "PauseMenu emits backdrop, fill, and 8 border rects");
    expect(open_list.overlay_rects.size() >= 2 &&
               open_list.overlay_rects[0].color.a == 150 &&
               std::abs(open_list.overlay_rects[0].rel_y - 16.0 / kRefH) < 1e-6 &&
               open_list.overlay_rects[1].color.a == 232,
           "PauseMenu backdrop dims playfield and dialog fill uses translucent dark box");
    expect(open_list.overlay_images.size() == 1 &&
               open_list.overlay_images[0].image == "ui/life_badge" &&
               std::abs(open_list.overlay_images[0].rel_x - 68.0 / kRefW) < 1e-6 &&
               std::abs(open_list.overlay_images[0].rel_y - (19.0 * 8.0 - 4.0) / kRefH) < 1e-6,
           "PauseMenu draws life_badge cursor at selected row");
    expect(open_list.overlay_texts.size() == 4 &&
               open_list.overlay_texts[0].text == "\xE2\x94\x80\xE2\x94\x80 PAUSED \xE2\x94\x80\xE2\x94\x80" &&
               open_list.overlay_texts[0].color == colors::kRed &&
               open_list.overlay_texts[1].text == "RESUME" &&
               open_list.overlay_texts[1].color == colors::kIceWhite &&
               open_list.overlay_texts[2].text == "END GAME" &&
               open_list.overlay_texts[2].color == colors::kYellow &&
               open_list.overlay_texts[3].text == "QUIT" &&
               open_list.overlay_texts[3].color == colors::kIceWhite,
           "PauseMenu draws red header, yellow selected item, and ice-white unselected items");

    expect(menu.handle_input(cancel) == PauseAction::Resume && !menu.is_open(),
           "cancel (Esc) resumes and closes PauseMenu from EndGame");

    menu.open();
    expect(menu.selected() == PauseItem::Resume, "re-opening PauseMenu resets selection to Resume");
    expect(menu.handle_input(confirm) == PauseAction::Resume && !menu.is_open(),
           "confirm on Resume returns PauseAction::Resume and closes menu");

    menu.open();
    menu.handle_input(down);
    expect(menu.handle_input(confirm) == PauseAction::EndGame && !menu.is_open(),
           "confirm on EndGame returns PauseAction::EndGame and closes menu");

    menu.open();
    menu.handle_input(up);
    expect(menu.handle_input(confirm) == PauseAction::Quit && !menu.is_open(),
           "confirm on Quit returns PauseAction::Quit and closes menu");
}

void test_menu_navigation_signals() {
    KeyboardInput kb;
    kb.handle_key(SDLK_UP, true);
    expect(kb.evaluate().menu_up && !kb.evaluate().menu_down, "SDLK_UP sets keyboard menu_up");
    kb.clear();
    kb.handle_key(SDLK_KP_8, true);
    expect(kb.evaluate().menu_up, "SDLK_KP_8 sets keyboard menu_up");
    kb.clear();
    kb.handle_key(SDLK_w, true);
    expect(kb.evaluate().menu_up, "SDLK_w sets keyboard menu_up when unbound");
    kb.clear();
    kb.handle_key(SDLK_DOWN, true);
    expect(kb.evaluate().menu_down, "SDLK_DOWN sets keyboard menu_down");
    kb.clear();
    kb.handle_key(SDLK_KP_2, true);
    expect(kb.evaluate().menu_down, "SDLK_KP_2 sets keyboard menu_down");
    kb.clear();
    kb.handle_key(SDLK_s, true);
    expect(kb.evaluate().menu_down, "SDLK_s sets keyboard menu_down when unbound");

    KeyboardConfig custom_kb;
    custom_kb.assign_binding(JoyAction::P1Button, 0, KeyBinding{SDLK_w});
    custom_kb.assign_binding(JoyAction::P1Left, 0, KeyBinding{SDLK_UP});
    custom_kb.assign_binding(JoyAction::NextScene, 0, KeyBinding{SDLK_s});
    kb.set_config(custom_kb);
    kb.handle_key(SDLK_w, true);
    expect(!kb.evaluate().menu_up && kb.evaluate().controls.p1_button,
           "bound SDLK_w triggers action and suppresses keyboard menu_up");
    kb.clear();
    kb.handle_key(SDLK_UP, true);
    expect(!kb.evaluate().menu_up && kb.evaluate().controls.p1_left,
           "bound SDLK_UP triggers action and suppresses keyboard menu_up");
    kb.clear();
    kb.handle_key(SDLK_s, true);
    expect(!kb.evaluate().menu_down && kb.evaluate().shortcuts.next_scene,
           "bound SDLK_s triggers action and suppresses keyboard menu_down");

    JoyProfile profile;
    profile.deadzone = 0.30;
    JoyProfileEvaluator eval;
    RawJoystickSnapshot snap;
    snap.connected = true;
    snap.hats = {SDL_HAT_UP};
    snap.axes = {0, 0};
    expect(eval.evaluate(profile, snap).menu_up, "unbound hat0:up sets joystick menu_up");
    snap.hats = {SDL_HAT_DOWN};
    expect(eval.evaluate(profile, snap).menu_down, "unbound hat0:down sets joystick menu_down");

    snap.hats = {SDL_HAT_CENTERED};
    snap.axes = {0, -12000};
    expect(eval.evaluate(profile, snap).menu_up, "axis1 negative past deadzone sets menu_up");
    snap.axes = {0, -8000};
    expect(eval.evaluate(profile, snap).menu_up, "axis1 negative holds menu_up within hysteresis band");
    snap.axes = {0, -5000};
    expect(!eval.evaluate(profile, snap).menu_up, "axis1 negative releases menu_up below hysteresis band");

    snap.axes = {0, 12000};
    expect(eval.evaluate(profile, snap).menu_down, "axis1 positive past deadzone sets menu_down");
    snap.axes = {0, 5000};
    expect(!eval.evaluate(profile, snap).menu_down, "axis1 positive releases menu_down below hysteresis band");

    profile.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Hat, 0, JoyHatDir::Up, 1});
    profile.assign_binding(JoyAction::NextScene, 0, JoyBinding{JoyBindKind::Axis, 1, JoyHatDir::Up, -1});
    snap.hats = {SDL_HAT_UP};
    snap.axes = {0, -15000};
    const EvaluatedJoyActions bound_joy = eval.evaluate(profile, snap);
    expect(!bound_joy.menu_up && bound_joy.controls.p1_button && bound_joy.shortcuts.next_scene,
           "bound hat0:up and axis1:- suppress automatic joystick menu_up");
}

void test_game_session_pause_and_end_game(const std::filesystem::path& assets_dir) {
    GameSession session;
    std::string err;
    expect(session.init(assets_dir, err), "GameSession::init succeeds: " + err);
    expect(!session.can_pause() && !session.should_start_open_pause(),
           "cannot pause during Attract mode");

    expect(session.seek_scene("credit") && !session.can_pause(),
           "cannot pause during Credit mode");
    expect(session.seek_scene("story-intro") && !session.can_pause(),
           "cannot pause during StoryIntro mode");

    expect(session.seek_scene("play") && session.can_pause() && session.should_start_open_pause(),
           "can pause during normal Play mode");

    session.test_play_scene().test_world().hud().score_1up = 25000;
    session.test_play_scene().test_world().hud().high_score = 25000;
    session.end_current_game();
    std::vector<std::string> sfx;
    session.drain_sfx(sfx);
    bool saw_stop_all = false;
    for (const std::string& s : sfx) {
        if (s == "stop_all") {
            saw_stop_all = true;
        }
    }
    expect(std::string(session.mode_name()) == "credit" && session.high_score() == 25000 && saw_stop_all,
           "end_current_game returns to Credit mode, keeps high score, and queues stop_all");

    // Round 11 Bonus Round secret sequence (Door x3 -> Start x3) bypasses Start-to-Pause cleanly.
    session.set_start_round(11);
    expect(session.seek_scene("bonus") && session.can_pause(), "can pause during Bonus Round");
    ControlStepEvents idle;
    int guard = 0;
    while (std::string(session.play_scene().bonus_scene().phase_name()) != "bonus_playing" && guard < 600) {
        session.step(kSimStepSec, idle);
        ++guard;
    }
    expect(std::string(session.play_scene().bonus_scene().phase_name()) == "bonus_playing",
           "Bonus Round 11 reaches bonus_playing phase");

    auto tap_door = [&]() {
        ControlStepEvents press;
        press.p1_door_pressed = true;
        session.step(kSimStepSec, press);
        session.step(kSimStepSec, idle);
    };
    auto tap_start = [&]() {
        ControlStepEvents press;
        press.start1_pressed = true;
        session.step(kSimStepSec, press);
        session.step(kSimStepSec, idle);
    };

    tap_door();
    tap_door();
    expect(session.should_start_open_pause(), "Start still pauses after 2 door presses in Bonus Round");
    tap_door();
    expect(!session.should_start_open_pause() && session.can_pause(),
           "Start bypasses Pause after 3 door presses in Bonus Round while Esc can still pause");
    tap_start();
    expect(!session.should_start_open_pause(), "Start still bypasses Pause after secret Start 1/3");
    tap_start();
    expect(!session.should_start_open_pause(), "Start still bypasses Pause after secret Start 2/3");
    tap_start();
    expect(session.should_start_open_pause(), "Start resumes opening Pause once 6-press secret is complete");

    session.test_play_scene().test_bonus_scene().test_pop_red_balloons(5, false);
    const int bonus_hi = session.play_scene().high_score();
    session.end_current_game();
    expect(std::string(session.mode_name()) == "credit" && session.high_score() == std::max(25000, bonus_hi),
           "end_current_game from Bonus Round transitions to Credit preserving high score");
}

void test_offscreen_pause_render(const std::filesystem::path& assets_dir) {
    GameSession session;
    std::string err;
    if (!session.init(assets_dir, err)) {
        expect(false, "offscreen render GameSession::init failed: " + err);
        return;
    }
    session.seek_scene("play");
    FrameDrawList draw_list;
    session.collect_draw_commands(draw_list);
    PauseMenu menu;
    menu.open();
    menu.append_draw_commands(draw_list);

    SDL_Surface* surface = SDL_CreateRGBSurfaceWithFormat(0, 224, 288, 32, SDL_PIXELFORMAT_ARGB8888);
    expect(surface != nullptr, "create 224x288 offscreen surface");
    if (!surface) {
        return;
    }
    SDL_Renderer* renderer = SDL_CreateSoftwareRenderer(surface);
    expect(renderer != nullptr, "create SDL software renderer");
    if (!renderer) {
        SDL_FreeSurface(surface);
        return;
    }
    {
        SdlRenderer sdl_renderer;
        expect(sdl_renderer.init(renderer, assets_dir, err), "SdlRenderer::init succeeds on software renderer: " + err);
        const SDL_Rect viewport{0, 0, 224, 288};
        sdl_renderer.render_frame(viewport, draw_list);

        SDL_PixelFormat* fmt = surface->format;
        const Uint32 outer_px = read_pixel(surface, 40, 84);
        const Uint32 inner_px = read_pixel(surface, 42, 86);
        uint8_t r = 0, g = 0, b = 0;
        SDL_GetRGB(outer_px, fmt, &r, &g, &b);
        expect(r == colors::kBlue.r && g == colors::kBlue.g && b == colors::kBlue.b,
               "rendered outer border pixel matches kBlue");
        SDL_GetRGB(inner_px, fmt, &r, &g, &b);
        expect(r == colors::kCyan.r && g == colors::kCyan.g && b == colors::kCyan.b,
               "rendered inner border pixel matches kCyan");
    }
    SDL_DestroyRenderer(renderer);
    SDL_FreeSurface(surface);
    if (TTF_WasInit()) {
        TTF_Quit();
    }
}

}  // namespace

int main(int argc, char** argv) {
    assert(argc == 2);
    const std::filesystem::path assets_dir(argv[1]);
    test_pause_menu_logic_and_draw_commands();
    test_menu_navigation_signals();
    test_game_session_pause_and_end_game(assets_dir);
    test_offscreen_pause_render(assets_dir);
    return g_failures == 0 ? 0 : 1;
}
"""
    with tempfile.TemporaryDirectory(prefix="mappy-pause-test-") as tmp_dir:
        tmp = Path(tmp_dir)
        cpp = tmp / "pause_harness.cpp"
        exe = tmp / "pause_harness"
        cpp.write_text(harness_src)
        objs = sorted(
            str(p) for p in OBJ_DIR.rglob("*.o")
            if p.name not in ("main.o", "joy_setup_main.o") and "tui" not in p.parts
        )
        cmd = [
            "g++", "-std=c++17", "-O2", "-Wall", "-Wextra", "-Wpedantic",
            "-I", str(ROOT / "reimpl" / "src"),
            *img_pkg_flags("--cflags"),
            str(cpp),
            *objs,
            *img_pkg_flags("--libs"),
            "-o", str(exe),
        ]
        build = subprocess.run(cmd, capture_output=True, text=True)
        check(build.returncode == 0, f"compile pause menu unit harness cleanly (exit {build.returncode})")
        if build.returncode != 0:
            print(build.stderr, file=sys.stderr)
            return
        run = subprocess.run([str(exe), str(ROOT / "assets")], capture_output=True, text=True)
        for line in run.stdout.splitlines():
            print(line)
            if line.startswith("[FAIL]"):
                failures.append(line)
        check(run.returncode == 0, f"pause menu unit harness exit code == 0 (got {run.returncode})")


def run_cli_and_pty_checks():
    check(JOY_BIN.exists(), f"{JOY_BIN.relative_to(ROOT)} binary exists")
    if not JOY_BIN.exists():
        return

    help_proc = subprocess.run([str(JOY_BIN), "--help"], capture_output=True, text=True)
    check(help_proc.returncode == 0 and "--joystick-config" in help_proc.stdout and "--list-devices" in help_proc.stdout,
          "control-setup --help succeeds and lists options")

    list_proc = subprocess.run([str(JOY_BIN), "--list-devices"], capture_output=True, text=True,
                               env={**os.environ, "SDL_JOYSTICK_DEVICE": "/dev/null"})
    check(list_proc.returncode == 0, f"control-setup --list-devices exits 0 (got {list_proc.returncode})")

    with tempfile.TemporaryDirectory(prefix="mappy-joy-cli-") as tmp_dir:
        tmp = Path(tmp_dir)
        cfg_path = tmp / "joy.ini"

        show_missing = subprocess.run(
            [str(JOY_BIN), "--joystick-config", str(cfg_path), "--show-config"],
            capture_output=True, text=True,
        )
        check(show_missing.returncode == 0 and "exists = no" in show_missing.stdout,
              "control-setup --show-config reports exists = no for missing file")

        bad_path = tmp / "bad.ini"
        bad_path.write_text("version = 1\n[profile.abc]\np1_left = bogus\n")
        show_bad = subprocess.run(
            [str(JOY_BIN), "--joystick-config", str(bad_path), "--show-config"],
            capture_output=True, text=True,
        )
        check(show_bad.returncode == 2 and "line 3:" in show_bad.stderr,
              "control-setup rejects malformed INI with exit 2")

        dump_proc = subprocess.run(
            [str(JOY_BIN), "--joystick-config", str(cfg_path), "--dump-screen"],
            capture_output=True, text=True,
            env={**os.environ, "SDL_JOYSTICK_DEVICE": "/dev/null"},
        )
        check(dump_proc.returncode == 0 and "Mappy Control Setup (TUI)" in dump_proc.stdout and "Deadzone" in dump_proc.stdout,
              "control-setup --dump-screen renders plain-text TUI")

        non_tty = subprocess.run(
            [str(JOY_BIN), "--joystick-config", str(cfg_path)],
            stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
        )
        check(non_tty.returncode == 2 and "TTY" in non_tty.stderr,
              "control-setup interactive mode exits 2 on non-TTY stdin/stdout")

        # Real PTY interactive test: navigate to Deadzone (Up wraps from row 0 -> Rumble row 9 -> Deadzone row 8),
        # increment (+0.05), save (S), quit (Q).
        cfg_path.write_text(
            "version = 1\n"
            "preferred_guid = 0123456789abcdef0123456789abcdef\n\n"
            "[profile.0123456789abcdef0123456789abcdef]\n"
            "name = PTY Test Pad\n"
            "deadzone = 0.30\n"
            "p1_left = hat0:left, none\n"
            "coin1 = btn6, none\n"
            "start2 = btn9, none\n"
        )
        env = {**os.environ, "TERM": "xterm-256color", "SDL_JOYSTICK_DEVICE": "/dev/null"}
        pid_fd, slave_fd = pty.openpty()
        proc = subprocess.Popen(
            [str(JOY_BIN), "--joystick-config", str(cfg_path)],
            stdin=slave_fd, stdout=slave_fd, stderr=slave_fd,
            env=env, close_fds=True,
        )
        os.close(slave_fd)

        def drain(duration_s):
            end = time.monotonic() + duration_s
            chunks = []
            while time.monotonic() < end:
                r, _, _ = select.select([pid_fd], [], [], 0.05)
                if r:
                    try:
                        data = os.read(pid_fd, 4096)
                        if not data:
                            break
                        chunks.append(data)
                    except OSError:
                        break
            return b"".join(chunks)

        try:
            initial_out = drain(0.25)
            # Up twice reaches Deadzone, Right increments it. Tab opens Keyboard,
            # Down wraps to Move Left, Enter + x captures a custom primary key, then save and quit.
            os.write(pid_fd, b"\x1b[A")
            drain(0.08)
            os.write(pid_fd, b"\x1b[A")
            drain(0.08)
            os.write(pid_fd, b"\x1b[C")
            drain(0.10)
            os.write(pid_fd, b"\t")
            drain(0.08)
            os.write(pid_fd, b"\x1b[B")
            drain(0.08)
            os.write(pid_fd, b"\r")
            drain(0.08)
            os.write(pid_fd, b"x")
            drain(0.08)
            os.write(pid_fd, b"s")
            drain(0.15)
            os.write(pid_fd, b"q")
            drain(0.15)
            rc = proc.wait(timeout=3)
        finally:
            os.close(pid_fd)
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=3)

        saved_text = cfg_path.read_text()
        check(rc == 0 and b"Mappy Control Setup" in initial_out,
              f"control-setup PTY interactive session renders and exits 0 (got {rc})")
        check("deadzone = 0.35" in saved_text and "p1_left = X, A, none" in saved_text
              and "coin1" not in saved_text and "start2" not in saved_text
              and not Path(str(cfg_path) + ".tmp").exists(),
              "control-setup PTY saves joystick and keyboard settings and drops legacy coin1/start2")


def run_mappy_integration_checks():
    check(MAPPY_BIN.exists(), f"{MAPPY_BIN.relative_to(ROOT)} binary exists")
    if not MAPPY_BIN.exists():
        return

    help_proc = subprocess.run([str(MAPPY_BIN), "--help"], capture_output=True, text=True)
    check(help_proc.returncode == 0 and "--joystick-config" in help_proc.stdout and "--no-joystick" in help_proc.stdout,
          "reimpl/mappy --help lists --joystick-config and --no-joystick")

    # Headless determinism check: headless mode must ignore joystick.ini completely.
    with tempfile.TemporaryDirectory(prefix="mappy-joy-headless-") as tmp_dir:
        tmp = Path(tmp_dir)
        xdg_dir = tmp / "xdg"
        (xdg_dir / "mappy").mkdir(parents=True)
        # Put deliberately broken INI in default XDG location + valid INI for explicit flag.
        (xdg_dir / "mappy" / "joystick.ini").write_text("INVALID_LINE_WITHOUT_EQUALS\n")
        explicit_cfg = tmp / "custom.ini"
        explicit_cfg.write_text(
            "version = 1\n"
            "preferred_guid = deadbeef\n\n"
            "[profile.deadbeef]\n"
            "name = Headless Ignore Pad\n"
            "deadzone = 0.25\n"
            "p1_left = btn0, none\n"
            "quit = btn1, none\n"
        )
        trace_a = tmp / "a.jsonl"
        trace_b = tmp / "b.jsonl"
        env_clean = {**os.environ, "XDG_CONFIG_HOME": str(tmp / "empty_xdg")}
        env_dirty = {**os.environ, "XDG_CONFIG_HOME": str(xdg_dir)}

        pa = subprocess.run(
            [str(MAPPY_BIN), "--headless", "40", "--trace-intent", str(trace_a)],
            capture_output=True, text=True, env=env_clean,
        )
        pb = subprocess.run(
            [str(MAPPY_BIN), "--headless", "40", "--trace-intent", str(trace_b),
             "--joystick-config", str(explicit_cfg)],
            capture_output=True, text=True, env=env_dirty,
        )
        check(pa.returncode == 0 and pb.returncode == 0,
              f"reimpl/mappy --headless ignores joystick config (rc={pa.returncode},{pb.returncode})")
        check(trace_a.exists() and trace_b.exists() and trace_a.read_bytes() == trace_b.read_bytes(),
              "reimpl/mappy --headless intent trace is byte-for-byte identical with/without joystick config")


def main():
    required_objs = [
        OBJ_DIR / "platform" / "joystick_config.o",
        OBJ_DIR / "platform" / "joystick_input.o",
        OBJ_DIR / "platform" / "keyboard_input.o",
        OBJ_DIR / "tui" / "terminal.o",
        OBJ_DIR / "tui" / "setup_app.o",
    ]
    for obj in required_objs:
        if not obj.exists():
            print(f"[FAIL] missing {obj.relative_to(ROOT)}; run 'make reimpl' first", file=sys.stderr)
            return 1
    run_cpp_harness()
    run_pause_menu_harness()
    run_cli_and_pty_checks()
    run_mappy_integration_checks()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll keyboard and joystick setup checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
