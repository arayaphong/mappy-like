#include "app/headless_runner.hpp"

#include "app/attract_sequence.hpp"
#include "core/arcade_constants.hpp"
#include "platform/sdl_renderer.hpp"

#include <SDL.h>
#include <SDL_ttf.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <vector>

namespace mappy {

namespace {

constexpr uint32_t kTraceVersion = 2;
constexpr uint32_t kTraceSampleRate = 192000;
constexpr uint32_t kTraceSamples = 3168;

void write_u32_le(uint8_t* dst, uint32_t v) {
    dst[0] = static_cast<uint8_t>(v & 0xFF);
    dst[1] = static_cast<uint8_t>((v >> 8) & 0xFF);
    dst[2] = static_cast<uint8_t>((v >> 16) & 0xFF);
    dst[3] = static_cast<uint8_t>((v >> 24) & 0xFF);
}

void write_u64_le(uint8_t* dst, uint64_t v) {
    for (int i = 0; i < 8; ++i) {
        dst[i] = static_cast<uint8_t>((v >> (8 * i)) & 0xFF);
    }
}

// Rotate 224x288 upright ARGB8888 surface 90 deg CCW back to raw 288x224 MAME raster.
void portrait_to_raw_raster(const SDL_Surface* portrait, std::vector<uint32_t>& raw_out) {
    const auto* pitch_bytes = static_cast<const uint8_t*>(portrait->pixels);
    for (int ry = 0; ry < kRawRasterH; ++ry) {
        const int ux = (kRefPortraitW - 1) - ry;
        uint32_t* dst_row = raw_out.data() + ry * kRawRasterW;
        for (int rx = 0; rx < kRawRasterW; ++rx) {
            const auto* src_row = reinterpret_cast<const uint32_t*>(pitch_bytes + rx * portrait->pitch);
            dst_row[rx] = (src_row[ux] | 0xFF000000u);
        }
    }
}

}  // namespace

int run_headless(const CliOptions& opt, SceneSequence& sequence) {
    setenv("SDL_VIDEODRIVER", "dummy", 0);
    setenv("SDL_AUDIODRIVER", "dummy", 0);
    if (SDL_Init(0) != 0) {
        std::cerr << "SDL_Init failed: " << SDL_GetError() << "\n";
        return 2;
    }

    SDL_Surface* target = SDL_CreateRGBSurfaceWithFormat(
        0, kRefPortraitW, kRefPortraitH, 32, SDL_PIXELFORMAT_ARGB8888);
    if (!target) {
        std::cerr << "SDL_CreateRGBSurfaceWithFormat failed: " << SDL_GetError() << "\n";
        SDL_Quit();
        return 2;
    }

    SDL_Renderer* renderer = SDL_CreateSoftwareRenderer(target);
    if (!renderer) {
        std::cerr << "SDL_CreateSoftwareRenderer failed: " << SDL_GetError() << "\n";
        SDL_FreeSurface(target);
        SDL_Quit();
        return 2;
    }

    int exit_code = 0;
    {
        SdlRenderer sdl_renderer;
        std::string error;
        if (!sdl_renderer.init(renderer, opt.assets_dir, error)) {
            std::cerr << error << "\n";
            exit_code = 2;
        } else {
            if (!opt.start_scene.empty()) {
                if (!sequence.seek_scene(opt.start_scene)) {
                    std::cerr << "mappy-reimpl: unknown scene: " << opt.start_scene << "\n";
                    exit_code = 2;
                }
            } else if (opt.start_frame > kMasterStartFrame) {
                seek_attract_frame(sequence, opt.start_frame);
            } else {
                sequence.reset();
            }

            if (exit_code == 0) {
                const bool substep_test = (std::getenv("MAPPY_TEST_SUBSTEPS") != nullptr);
                const SDL_Rect viewport{0, 0, kRefPortraitW, kRefPortraitH};
                FrameDrawList draw_list;
                std::vector<uint32_t> raw_raster(kRawRasterW * kRawRasterH, 0xFF000000u);
                const std::vector<int16_t> silence_pcm(kTraceSamples, 0);
                uint8_t header[40];

                for (uint64_t frame = 0; frame < opt.headless_frames; ++frame) {
                    sequence.collect_draw_commands(draw_list);
                    sdl_renderer.render_frame(viewport, draw_list);

                    if (SDL_MUSTLOCK(target)) {
                        SDL_LockSurface(target);
                    }
                    portrait_to_raw_raster(target, raw_raster);
                    if (SDL_MUSTLOCK(target)) {
                        SDL_UnlockSurface(target);
                    }

                    std::memcpy(header, "MPNF", 4);
                    write_u32_le(header + 4, kTraceVersion);
                    write_u64_le(header + 8, frame);
                    write_u64_le(header + 16, kClocksPerFrame * (frame + 1));
                    write_u64_le(header + 24, kClocksPerFrame * frame);
                    write_u32_le(header + 32, kTraceSampleRate);
                    write_u32_le(header + 36, kTraceSamples);

                    if (std::fwrite(header, 1, sizeof(header), stdout) != sizeof(header)
                        || std::fwrite(raw_raster.data(), sizeof(uint32_t), raw_raster.size(), stdout) != raw_raster.size()
                        || std::fwrite(silence_pcm.data(), sizeof(int16_t), silence_pcm.size(), stdout) != silence_pcm.size()) {
                        exit_code = 2;
                        break;
                    }

                    if (substep_test) {
                        sequence.advance(0.37 * kVBlankSec);
                        sequence.advance(0.41 * kVBlankSec);
                        sequence.advance(0.22 * kVBlankSec);
                    } else {
                        sequence.advance(kVBlankSec);
                    }
                }
                std::fflush(stdout);
            }
        }
    }

    SDL_DestroyRenderer(renderer);
    SDL_FreeSurface(target);
    if (TTF_WasInit()) {
        TTF_Quit();
    }
    SDL_Quit();
    return exit_code;
}

}  // namespace mappy
