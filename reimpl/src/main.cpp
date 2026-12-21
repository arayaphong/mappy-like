#include "app/cli_options.hpp"
#include "app/game_session.hpp"
#include "app/headless_runner.hpp"
#include "app/input_recorder.hpp"
#include "app/pause_menu.hpp"
#include "core/constants.hpp"
#include "core/control_events.hpp"
#include "core/rumble_events.hpp"
#include "platform/joystick_config.hpp"
#include "platform/joystick_input.hpp"
#include "platform/keyboard_input.hpp"
#include "platform/sdl_audio.hpp"
#include "platform/sdl_renderer.hpp"
#include "world/cat_side_script.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <string>
#include <vector>

namespace {

SDL_Rect letterbox_viewport(int win_w, int win_h) {
    const double scale = std::min(static_cast<double>(win_w) / mappy::kRefW,
                                  static_cast<double>(win_h) / mappy::kRefH);
    const int vw = std::max(1, static_cast<int>(std::lround(mappy::kRefW * scale)));
    const int vh = std::max(1, static_cast<int>(std::lround(mappy::kRefH * scale)));
    return SDL_Rect{(win_w - vw) / 2, (win_h - vh) / 2, vw, vh};
}

void update_window_title(SDL_Window* window,
                         const std::string& start_scene,
                         bool auto_loop,
                         int fps) {
    std::string title = "Mappy (reimpl)";
    if (!start_scene.empty()) {
        title += " @" + start_scene;
    }
    if (auto_loop) {
        title += " [LOOP]";
    }
    if (fps > 0) {
        title += " - " + std::to_string(fps) + " FPS";
    }
    SDL_SetWindowTitle(window, title.c_str());
}

void dispatch_audio_event(mappy::SdlAudio& audio, const std::string& cmd) {
    if (cmd == "stop_all") {
        audio.stop_all();
    } else if (cmd.rfind("loop:", 0) == 0) {
        audio.play_loop(cmd.substr(5));
    } else if (cmd.rfind("stop:", 0) == 0) {
        audio.stop(cmd.substr(5));
    } else if (!cmd.empty()) {
        audio.play(cmd);
    }
}

int run_windowed(const mappy::CliOptions& opt, mappy::GameSession& session) {
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO) != 0) {
        std::cerr << "SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO) failed: " << SDL_GetError() << "\n";
        return 2;
    }

    SDL_Window* window = SDL_CreateWindow(
        "Mappy (reimpl)",
        SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
        mappy::kRefPortraitW * opt.window_scale, mappy::kRefPortraitH * opt.window_scale,
        SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE);
    if (!window) {
        std::cerr << "SDL_CreateWindow failed: " << SDL_GetError() << "\n";
        SDL_Quit();
        return 2;
    }

    Uint32 render_flags = SDL_RENDERER_ACCELERATED;
    if (opt.fps_cap == 0 && !opt.no_vsync) {
        render_flags |= SDL_RENDERER_PRESENTVSYNC;
    }
    SDL_Renderer* renderer = SDL_CreateRenderer(window, -1, render_flags);
    if (!renderer) {
        renderer = SDL_CreateRenderer(window, -1, 0);
    }
    if (!renderer) {
        std::cerr << "SDL_CreateRenderer failed: " << SDL_GetError() << "\n";
        SDL_DestroyWindow(window);
        SDL_Quit();
        return 2;
    }

    int exit_code = 0;
    {
        mappy::SdlRenderer sdl_renderer;
        mappy::SdlAudio sdl_audio;
        mappy::JoystickManager joy_mgr;
        mappy::JoystickConfig control_cfg;
        mappy::KeyboardInput keyboard_input;
        bool joystick_enabled = false;
        std::string error;
        if (!sdl_renderer.init(renderer, opt.assets_dir, error)) {
            std::cerr << error << "\n";
            exit_code = 2;
        } else {
            const std::filesystem::path cfg_path =
                mappy::resolve_joystick_config_path(opt.joystick_config_path);
            bool cfg_existed = false;
            std::string cfg_err;
            const bool explicit_cfg = !opt.joystick_config_path.empty();
            if (!mappy::load_joystick_config_file(cfg_path, control_cfg, cfg_existed, cfg_err)) {
                if (explicit_cfg) {
                    std::cerr << "mappy-reimpl: " << cfg_err << "\n";
                    exit_code = 2;
                } else {
                    std::cerr << "mappy-reimpl: control config ignored (" << cfg_err << ")\n";
                    control_cfg = mappy::JoystickConfig{};
                }
            } else if (explicit_cfg && !cfg_existed) {
                std::cerr << "mappy-reimpl: control config not found: " << cfg_path.string() << "\n";
                exit_code = 2;
            }
            keyboard_input.set_config(control_cfg.keyboard);
            if (exit_code == 0 && !opt.no_joystick) {
                std::string joy_warn;
                if (joy_mgr.init(control_cfg, joy_warn)) {
                    joystick_enabled = true;
                } else if (!joy_warn.empty()) {
                    std::cerr << "mappy-reimpl: joystick disabled (" << joy_warn << ")\n";
                }
            }
        }
        if (exit_code == 0) {
            std::string audio_err;
            if (!sdl_audio.init(opt.assets_dir, audio_err)) {
                std::cerr << "mappy-reimpl: audio disabled (" << audio_err << ")\n";
            }

            bool auto_loop = true;
            double fps_accum_sec = 0.0;
            int fps_frame_count = 0;
            int displayed_fps = 0;

            auto reset_to_start = [&]() -> bool {
                if (!opt.start_scene.empty()) {
                    return session.seek_scene(opt.start_scene);
                }
                session.reset();
                return true;
            };

            if (!reset_to_start()) {
                std::cerr << "mappy-reimpl: unknown scene: " << opt.start_scene << "\n";
                exit_code = 2;
            } else {
                update_window_title(window, opt.start_scene, auto_loop, displayed_fps);

                mappy::FrameDrawList draw_list;
                mappy::PauseMenu pause_menu;
                std::vector<std::string> sfx_queue;
                std::vector<mappy::RumbleEvent> rumble_queue;
                mappy::ControlState kb_keys;
                mappy::ControlState joy_keys;
                mappy::ControlState prev_keys;
                mappy::WindowShortcutState prev_kb_shortcuts;
                mappy::WindowShortcutState prev_shortcuts;
                bool prev_raw_start1 = false;
                bool prev_pause_up = false;
                bool prev_pause_down = false;
                bool prev_pause_confirm = false;
                bool prev_pause_cancel = false;
                bool suppress_start1_until_release = false;
                bool suppress_door_until_release = false;
                mappy::InputRecorder recorder;
                uint64_t step_index = 0;
                bool recorder_ok = true;
                if (!opt.record_input_path.empty()) {
                    std::string rec_err;
                    if (!recorder.open(opt.record_input_path, mappy::InputRecorder::kDefaultFrameOffset, rec_err)) {
                        std::cerr << "mappy-reimpl: " << rec_err << "\n";
                        recorder_ok = false;
                        exit_code = 2;
                    }
                }
                const uint64_t perf_freq = SDL_GetPerformanceFrequency();
                uint64_t last_counter = SDL_GetPerformanceCounter();
                double sim_accum_sec = 0.0;
                bool running = recorder_ok;

                auto do_reset = [&]() {
                    if (joystick_enabled) {
                        joy_mgr.stop_rumble();
                    }
                    pause_menu.close();
                    sdl_audio.stop_all();
                    reset_to_start();
                    kb_keys = mappy::ControlState{};
                    joy_keys = mappy::ControlState{};
                    prev_keys = mappy::ControlState{};
                    keyboard_input.clear();
                    prev_kb_shortcuts = mappy::WindowShortcutState{};
                    prev_raw_start1 = false;
                    prev_pause_up = false;
                    prev_pause_down = false;
                    prev_pause_confirm = false;
                    prev_pause_cancel = false;
                    suppress_start1_until_release = false;
                    suppress_door_until_release = false;
                    step_index = 0;
                    recorder.restart();
                    sim_accum_sec = 0.0;
                    last_counter = SDL_GetPerformanceCounter();
                };

                auto do_toggle_loop = [&]() {
                    auto_loop = !auto_loop;
                    update_window_title(window, opt.start_scene, auto_loop, displayed_fps);
                    if (auto_loop && session.is_attract_cycle_finished()) {
                        recorder.stop(step_index, "the attract cycle was restarted from the title");
                        sdl_audio.stop_all();
                        if (!opt.start_scene.empty()) {
                            reset_to_start();
                        } else {
                            session.seek_scene("title");
                        }
                        sim_accum_sec = 0.0;
                        last_counter = SDL_GetPerformanceCounter();
                    }
                };

                auto do_next_scene = [&]() {
                    if (joystick_enabled) {
                        joy_mgr.stop_rumble();
                    }
                    pause_menu.close();
                    prev_pause_up = false;
                    prev_pause_down = false;
                    prev_pause_confirm = false;
                    prev_pause_cancel = false;
                    recorder.stop(step_index, "a scene was skipped (N / Tab)");
                    sdl_audio.stop_all();
                    session.skip_to_next_scene();
                    sim_accum_sec = 0.0;
                    last_counter = SDL_GetPerformanceCounter();
                };

                while (running) {
                    SDL_Event ev;
                    while (SDL_PollEvent(&ev)) {
                        if (joystick_enabled && joy_mgr.handle_sdl_event(ev)) {
                            joy_keys = mappy::ControlState{};
                            prev_shortcuts = mappy::WindowShortcutState{};
                        }
                        if (ev.type == SDL_QUIT) {
                            running = false;
                        } else if (ev.type == SDL_KEYDOWN && ev.key.repeat == 0) {
                            keyboard_input.handle_key(ev.key.keysym.sym, true);
                        } else if (ev.type == SDL_KEYUP) {
                            keyboard_input.handle_key(ev.key.keysym.sym, false);
                        }
                    }

                    const mappy::EvaluatedKeyboardActions kb_eval = keyboard_input.evaluate();
                    kb_keys = kb_eval.controls;
                    const mappy::WindowShortcutState& kb_sc = kb_eval.shortcuts;

                    mappy::EvaluatedJoyActions joy_eval;
                    if (joystick_enabled) {
                        joy_eval = joy_mgr.poll_active();
                        joy_keys = joy_eval.controls;
                    } else {
                        joy_keys = mappy::ControlState{};
                    }
                    const mappy::WindowShortcutState& joy_sc = joy_eval.shortcuts;

                    const bool reset_pressed =
                        (!prev_kb_shortcuts.reset && kb_sc.reset) || (!prev_shortcuts.reset && joy_sc.reset);
                    const bool toggle_loop_pressed =
                        (!prev_kb_shortcuts.toggle_loop && kb_sc.toggle_loop) ||
                        (!prev_shortcuts.toggle_loop && joy_sc.toggle_loop);
                    const bool next_scene_pressed =
                        (!prev_kb_shortcuts.next_scene && kb_sc.next_scene) ||
                        (!prev_shortcuts.next_scene && joy_sc.next_scene);
                    const bool quit_pressed =
                        (!prev_kb_shortcuts.quit && kb_sc.quit) || (!prev_shortcuts.quit && joy_sc.quit);

                    prev_kb_shortcuts = kb_sc;
                    prev_shortcuts = joy_sc;

                    const mappy::ControlState curr_keys = mappy::combine_control_states(kb_keys, joy_keys);
                    if (!curr_keys.start1) {
                        suppress_start1_until_release = false;
                    }
                    if (!curr_keys.p1_button) {
                        suppress_door_until_release = false;
                    }

                    const bool curr_menu_up = curr_keys.p1_left || kb_eval.menu_up || joy_eval.menu_up;
                    const bool curr_menu_down = curr_keys.p1_right || kb_eval.menu_down || joy_eval.menu_down;
                    const bool curr_confirm = curr_keys.p1_button || curr_keys.start1;
                    const bool curr_cancel = kb_sc.quit || joy_sc.quit;

                    if (reset_pressed) {
                        do_reset();
                    } else if (toggle_loop_pressed) {
                        do_toggle_loop();
                    } else if (next_scene_pressed) {
                        do_next_scene();
                        suppress_start1_until_release = curr_keys.start1;
                        suppress_door_until_release = curr_keys.p1_button;
                    } else if (pause_menu.is_open()) {
                        mappy::PauseMenuInput p_in;
                        p_in.up_pressed = !prev_pause_up && curr_menu_up;
                        p_in.down_pressed = !prev_pause_down && curr_menu_down;
                        p_in.confirm_pressed = !prev_pause_confirm && curr_confirm;
                        p_in.cancel_pressed = !prev_pause_cancel && curr_cancel;
                        prev_pause_up = curr_menu_up;
                        prev_pause_down = curr_menu_down;
                        prev_pause_confirm = curr_confirm;
                        prev_pause_cancel = curr_cancel;

                        switch (pause_menu.handle_input(p_in)) {
                            case mappy::PauseAction::None:
                                break;
                            case mappy::PauseAction::Resume:
                                sdl_audio.set_paused(false);
                                suppress_start1_until_release = curr_keys.start1;
                                suppress_door_until_release = curr_keys.p1_button;
                                break;
                            case mappy::PauseAction::EndGame:
                                if (joystick_enabled) {
                                    joy_mgr.stop_rumble();
                                }
                                recorder.stop(step_index, "the game was ended from the pause menu");
                                sdl_audio.stop_all();
                                session.end_current_game();
                                suppress_start1_until_release = curr_keys.start1;
                                suppress_door_until_release = curr_keys.p1_button;
                                sim_accum_sec = 0.0;
                                break;
                            case mappy::PauseAction::Quit:
                                sdl_audio.set_paused(false);
                                running = false;
                                break;
                        }
                    } else {
                        const bool start_open = !prev_raw_start1 && curr_keys.start1 &&
                                                !suppress_start1_until_release &&
                                                session.should_start_open_pause();
                        const bool esc_open = quit_pressed && session.can_pause();
                        if (quit_pressed && !session.can_pause()) {
                            running = false;
                        } else if (start_open || esc_open) {
                            pause_menu.open();
                            if (joystick_enabled) {
                                joy_mgr.stop_rumble();
                            }
                            sdl_audio.set_paused(true);
                            prev_pause_up = curr_menu_up;
                            prev_pause_down = curr_menu_down;
                            prev_pause_confirm = curr_confirm;
                            prev_pause_cancel = curr_cancel;
                            suppress_start1_until_release = curr_keys.start1;
                            suppress_door_until_release = curr_keys.p1_button;
                        }
                    }
                    prev_raw_start1 = curr_keys.start1;

                    const uint64_t now = SDL_GetPerformanceCounter();
                    double dt_sec = static_cast<double>(now - last_counter) / static_cast<double>(perf_freq);
                    last_counter = now;
                    dt_sec = std::clamp(dt_sec, 0.0, 0.25);

                    fps_accum_sec += dt_sec;
                    ++fps_frame_count;
                    if (fps_accum_sec >= 0.25) {
                        displayed_fps = static_cast<int>(std::lround(
                            static_cast<double>(fps_frame_count) / fps_accum_sec));
                        fps_accum_sec = 0.0;
                        fps_frame_count = 0;
                        update_window_title(window, opt.start_scene, auto_loop, displayed_fps);
                    }

                    // Step simulation in fixed time increments so physics & Cat AI stay deterministic across any display FPS.
                    if (!pause_menu.is_open()) {
                        mappy::ControlState sim_keys = curr_keys;
                        if (suppress_start1_until_release) {
                            sim_keys.start1 = false;
                        }
                        if (suppress_door_until_release) {
                            sim_keys.p1_button = false;
                        }
                        sim_accum_sec += dt_sec;
                        while (sim_accum_sec >= mappy::kSimStepSec) {
                            sim_accum_sec -= mappy::kSimStepSec;
                            const bool prev_attract = session.in_attract_mode();
                            const mappy::ControlStepEvents step_ev = mappy::compute_step_events(prev_keys, sim_keys);
                            recorder.record_step(step_index, prev_keys, sim_keys);
                            prev_keys = sim_keys;
                            session.step(mappy::kSimStepSec, step_ev);
                            ++step_index;
                            if (prev_attract && !session.in_attract_mode()) {
                                sdl_audio.stop_all();
                            }
                            sfx_queue.clear();
                            session.drain_sfx(sfx_queue);
                            for (const std::string& sfx : sfx_queue) {
                                dispatch_audio_event(sdl_audio, sfx);
                            }
                            rumble_queue.clear();
                            session.drain_rumble(rumble_queue);
                            if (joystick_enabled && !rumble_queue.empty()) {
                                mappy::RumbleEvent best = rumble_queue.front();
                                for (mappy::RumbleEvent rev : rumble_queue) {
                                    if (mappy::rumble_event_priority(rev) > mappy::rumble_event_priority(best)) {
                                        best = rev;
                                    }
                                }
                                (void)joy_mgr.trigger_rumble(best, true);
                            }
                            if (session.is_attract_cycle_finished()) {
                                if (auto_loop) {
                                    recorder.stop(step_index, "the attract cycle was restarted from the title");
                                    sdl_audio.stop_all();
                                    if (!opt.start_scene.empty()) {
                                        reset_to_start();
                                    } else {
                                        session.seek_scene("title");
                                    }
                                }
                                sim_accum_sec = 0.0;
                                break;
                            }
                        }
                    }

                    int win_w = 0;
                    int win_h = 0;
                    SDL_GetRendererOutputSize(renderer, &win_w, &win_h);
                    const SDL_Rect viewport = letterbox_viewport(win_w, win_h);

                    draw_list.clear();
                    session.collect_draw_commands(draw_list);
                    pause_menu.append_draw_commands(draw_list);
                    sdl_renderer.render_frame(viewport, draw_list);

                    if (opt.fps_cap > 0) {
                        const double target_sec = 1.0 / static_cast<double>(opt.fps_cap);
                        const double spent = static_cast<double>(SDL_GetPerformanceCounter() - now)
                                             / static_cast<double>(perf_freq);
                        if (spent < target_sec) {
                            SDL_Delay(static_cast<Uint32>((target_sec - spent) * 1000.0));
                        }
                    }
                }
                if (joystick_enabled) {
                    joy_mgr.stop_rumble();
                }
            }
        }
    }

    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    if (TTF_WasInit()) {
        TTF_Quit();
    }
    SDL_Quit();
    return exit_code;
}

}  // namespace

int main(int argc, char** argv) {
    mappy::CliOptions opt;
    std::string error;
    if (!mappy::parse_cli_options(argc, argv, opt, error)) {
        std::cerr << "mappy-reimpl: " << error << "\n"
                  << "Try '" << argv[0] << " --help' for usage.\n";
        return 2;
    }
    if (opt.show_help) {
        mappy::print_cli_usage(std::cout, argv[0]);
        return 0;
    }

    if (!mappy::cat_side_script::load(opt.cat_choices_path, error)) {
        std::cerr << "mappy-reimpl: " << error << "\n";
        return 2;
    }

    mappy::GameSession session;
    if (!session.init(opt.assets_dir, error)) {
        std::cerr << "mappy-reimpl: " << error << "\n";
        return 2;
    }
    session.set_start_round(opt.start_round);

    if (opt.headless) {
        return mappy::run_headless(opt, session);
    }
    return run_windowed(opt, session);
}
