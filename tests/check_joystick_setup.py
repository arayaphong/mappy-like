#!/usr/bin/env python3
"""Automated checks for joystick INI config, input evaluation, baseline capture, TUI, and CLI."""

import os
import shlex
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OBJ_DIR = ROOT / "build" / "reimpl"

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
#include "platform/joystick_config.hpp"
#include "platform/joystick_input.hpp"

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
    p1.assign_binding(JoyAction::Coin1, 0, JoyBinding{JoyBindKind::Button, 6, JoyHatDir::Up, 1});
    p1.assign_binding(JoyAction::Start1, 0, JoyBinding{JoyBindKind::Button, 7, JoyHatDir::Up, 1});
    p1.assign_binding(JoyAction::Quit, 0, JoyBinding{JoyBindKind::Button, 8, JoyHatDir::Up, 1});

    expect(p1.bindings[static_cast<std::size_t>(JoyAction::P1Button)][1].is_none(),
           "assign_binding deduplicates identical Secondary binding");

    // Assign same binding to Start2 to verify conflict detection.
    p1.assign_binding(JoyAction::Start2, 0, JoyBinding{JoyBindKind::Button, 7, JoyHatDir::Up, 1});
    const auto start1_conflicts = p1.find_conflicts(JoyAction::Start1);
    expect(start1_conflicts.size() == 1 && start1_conflicts[0] == JoyAction::Start2,
           "find_conflicts detects shared binding across actions");

    // Multi-GUID profile
    JoyProfile& p2 = cfg.upsert_profile("0000111122223333", "Second Stick");
    p2.deadzone = 0.01;  // clamped on serialize/parse
    p2.assign_binding(JoyAction::P1Button, 0, JoyBinding{JoyBindKind::Button, 2, JoyHatDir::Up, 1});

    const std::string text = serialize_joystick_config(cfg);
    JoystickConfig parsed;
    std::string err;
    expect(parse_joystick_config(text, parsed, err), "parse_joystick_config succeeds on serialized INI: " + err);
    expect(parsed.preferred_guid == "0300aaff", "preferred_guid normalized to lowercase");
    expect(parsed.profiles.size() == 2, "round-trip keeps both GUID profiles");

    const JoyProfile* rp1 = parsed.find_profile("0300AAFF");
    expect(rp1 != nullptr && rp1->name == "Pad #1 Pro", "device name containing '#' preserved verbatim");
    expect(rp1 != nullptr && std::abs(rp1->deadzone - 0.35) < 1e-6, "deadzone preserved");
    expect(rp1 != nullptr && format_joy_binding(rp1->bindings[0][0]) == "hat0:left" &&
               format_joy_binding(rp1->bindings[0][1]) == "axis0:-",
           "hat and axis bindings round-trip accurately");
    expect(rp1 != nullptr && format_joy_binding(rp1->bindings[static_cast<std::size_t>(JoyAction::Quit)][0]) == "btn8",
           "window shortcut binding round-trips accurately");

    const JoyProfile* rp2 = parsed.find_profile("0000111122223333");
    expect(rp2 != nullptr && std::abs(rp2->deadzone - kMinDeadzone) < 1e-6, "deadzone clamped to kMinDeadzone");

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

}  // namespace

int main(int argc, char** argv) {
    assert(argc == 2);
    const std::filesystem::path tmp(argv[1]);
    test_config_roundtrip_and_errors(tmp);
    test_evaluator_hysteresis_and_hat();
    test_capturer_resting_baseline_and_wizard_guard();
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


def main():
    required_objs = [
        OBJ_DIR / "platform" / "joystick_config.o",
        OBJ_DIR / "platform" / "joystick_input.o",
    ]
    for obj in required_objs:
        if not obj.exists():
            print(f"[FAIL] missing {obj.relative_to(ROOT)}; run 'make reimpl' first", file=sys.stderr)
            return 1
    run_cpp_harness()
    if failures:
        print(f"\nFAILED ({len(failures)} checks)", file=sys.stderr)
        return 1
    print("\nAll joystick setup checks passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
