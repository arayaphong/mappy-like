// pause-check: reference output of reimpl's pause menu, for the Defold port's checks.
// The pause menu only exists in the windowed game, so neither --headless trace nor --dump-frames
// shows it. This tool links reimpl's own objects (build/reimpl/, from `make reimpl`; reimpl is not
// changed) and gives what the windowed game would:
//
//   pause-check logic < SEQ
//       SEQ: one line per call of PauseMenu::handle_input, "U D C X" as 0/1 (up, down, confirm,
//       cancel pressed); a line "open" calls open(). Prints per line the action, is_open and
//       selected, then the overlay draw commands (append_draw_commands), numbers as %.17g.
//   pause-check frame ASSETS STEPS INPUT ITEM [CAT_CHOICES]
//       Runs STEPS steps from the reset like --headless (input script INPUT), opens the menu,
//       moves down ITEM times and writes the 224x288 picture as raw BGRA to stdout (the same
//       format as --dump-frames).
//
// Built by tests/check_defold_pause.py and tools/defold/still-diff.py into build/defold-tools/.

#include "app/game_session.hpp"
#include "app/input_script.hpp"
#include "app/pause_menu.hpp"
#include "core/constants.hpp"
#include "platform/sdl_renderer.hpp"
#include "world/cat_side_script.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <cstdio>
#include <cstdlib>
#include <iostream>
#include <sstream>
#include <string>
#include <vector>

namespace {

const char* action_name(mappy::PauseAction a) {
    switch (a) {
        case mappy::PauseAction::None: return "none";
        case mappy::PauseAction::Resume: return "resume";
        case mappy::PauseAction::EndGame: return "end_game";
        case mappy::PauseAction::Quit: return "quit";
    }
    return "?";
}

void print_overlay(const mappy::PauseMenu& menu) {
    mappy::FrameDrawList out;
    menu.append_draw_commands(out);
    for (const auto& r : out.overlay_rects) {
        std::printf("rect %.17g %.17g %.17g %.17g %d %d %d %d\n", r.rel_x, r.rel_y, r.rel_w, r.rel_h,
                    r.color.r, r.color.g, r.color.b, r.color.a);
    }
    for (const auto& t : out.overlay_texts) {
        std::printf("text %.17g %.17g %d %d %d %s\n", t.rel_x, t.rel_y, t.color.r, t.color.g, t.color.b,
                    t.text.c_str());
    }
    for (const auto& i : out.overlay_images) {
        std::printf("image %s %d %d %d %d %.17g %.17g %.17g %.17g %d %d\n", i.image.c_str(), i.frame_index,
                    i.frame_w, i.src_y, i.src_h, i.rel_x, i.rel_y, i.rel_w, i.rel_h, i.flip_h ? 1 : 0,
                    i.flip_v ? 1 : 0);
    }
}

int run_logic() {
    mappy::PauseMenu menu;
    std::string line;
    while (std::getline(std::cin, line)) {
        if (line.empty()) {
            continue;
        }
        const char* action = "none";
        if (line == "open") {
            menu.open();
            action = "open";
        } else {
            std::istringstream in(line);
            int u = 0, d = 0, c = 0, x = 0;
            in >> u >> d >> c >> x;
            mappy::PauseMenuInput p;
            p.up_pressed = u != 0;
            p.down_pressed = d != 0;
            p.confirm_pressed = c != 0;
            p.cancel_pressed = x != 0;
            action = action_name(menu.handle_input(p));
        }
        std::printf("step %s %d %d\n", action, menu.is_open() ? 1 : 0, menu.selected_index());
        print_overlay(menu);
    }
    return 0;
}

int run_frame(int argc, char** argv) {
    if (argc < 6) {
        std::cerr << "usage: pause-check frame ASSETS STEPS INPUT ITEM [CAT_CHOICES]\n";
        return 2;
    }
    const std::string assets = argv[2];
    const long steps = std::strtol(argv[3], nullptr, 10);
    const std::string input = argv[4];
    const int item = std::atoi(argv[5]);
    std::string error;
    if (!mappy::cat_side_script::load(argc > 6 ? argv[6] : "", error)) {
        std::cerr << error << "\n";
        return 2;
    }
    mappy::GameSession session;
    if (!session.init(assets, error)) {
        std::cerr << error << "\n";
        return 2;
    }
    mappy::InputScript script;
    if (!script.load(input, error)) {
        std::cerr << error << "\n";
        return 2;
    }
    session.reset();
    script.reset();
    for (long s = 0; s < steps; ++s) {
        session.step(mappy::kSimStepSec, script.step_events(static_cast<uint64_t>(s)));
    }
    mappy::PauseMenu menu;
    menu.open();
    mappy::PauseMenuInput down;
    down.down_pressed = true;
    for (int i = 0; i < item; ++i) {
        menu.handle_input(down);
    }

    setenv("SDL_VIDEODRIVER", "dummy", 0);
    if (SDL_Init(0) != 0) {
        std::cerr << "SDL_Init failed: " << SDL_GetError() << "\n";
        return 2;
    }
    SDL_Surface* target = SDL_CreateRGBSurfaceWithFormat(0, mappy::kRefPortraitW, mappy::kRefPortraitH, 32,
                                                         SDL_PIXELFORMAT_ARGB8888);
    SDL_Renderer* renderer = target ? SDL_CreateSoftwareRenderer(target) : nullptr;
    if (!renderer) {
        std::cerr << "software renderer failed: " << SDL_GetError() << "\n";
        return 2;
    }
    int status = 0;
    {
        mappy::SdlRenderer sdl_renderer;
        if (!sdl_renderer.init(renderer, assets, error)) {
            std::cerr << error << "\n";
            return 2;
        }
        mappy::FrameDrawList draw_list;
        session.collect_draw_commands(draw_list);
        menu.append_draw_commands(draw_list);
        const SDL_Rect viewport{0, 0, mappy::kRefPortraitW, mappy::kRefPortraitH};
        sdl_renderer.render_frame(viewport, draw_list);
        std::vector<uint32_t> pixels(static_cast<std::size_t>(mappy::kRefPortraitW * mappy::kRefPortraitH));
        SDL_LockSurface(target);
        const auto* bytes = static_cast<const uint8_t*>(target->pixels);
        for (int y = 0; y < mappy::kRefPortraitH; ++y) {
            const auto* row = reinterpret_cast<const uint32_t*>(bytes + y * target->pitch);
            for (int x = 0; x < mappy::kRefPortraitW; ++x) {
                pixels[static_cast<std::size_t>(y * mappy::kRefPortraitW + x)] = row[x] | 0xFF000000u;
            }
        }
        SDL_UnlockSurface(target);
        if (std::fwrite(pixels.data(), sizeof(uint32_t), pixels.size(), stdout) != pixels.size()) {
            status = 2;
        }
    }
    SDL_DestroyRenderer(renderer);
    SDL_FreeSurface(target);
    TTF_Quit();
    SDL_Quit();
    return status;
}

}  // namespace

int main(int argc, char** argv) {
    const std::string mode = argc > 1 ? argv[1] : "";
    if (mode == "logic") {
        return run_logic();
    }
    if (mode == "frame") {
        return run_frame(argc, argv);
    }
    std::cerr << "usage: pause-check logic < SEQ | pause-check frame ASSETS STEPS INPUT ITEM [CAT_CHOICES]\n";
    return 2;
}
