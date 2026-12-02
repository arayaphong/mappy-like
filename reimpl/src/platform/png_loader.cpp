#include "platform/png_loader.hpp"

#ifdef HAVE_SDL2_IMAGE
#include <SDL_image.h>
#else
#include <png.h>
#endif

#include <cstring>
#include <vector>

namespace mappy {

SDL_Surface* load_png_surface(const std::filesystem::path& path, std::string& error) {
#ifdef HAVE_SDL2_IMAGE
    SDL_Surface* raw = IMG_Load(path.c_str());
    if (!raw) {
        error = std::string("IMG_Load failed for ") + path.string() + ": " + IMG_GetError();
        return nullptr;
    }
    SDL_Surface* converted = SDL_ConvertSurfaceFormat(raw, SDL_PIXELFORMAT_ARGB8888, 0);
    SDL_FreeSurface(raw);
    if (!converted) {
        error = std::string("SDL_ConvertSurfaceFormat failed: ") + SDL_GetError();
        return nullptr;
    }
    return converted;
#else
    png_image image;
    std::memset(&image, 0, sizeof(image));
    image.version = PNG_IMAGE_VERSION;

    if (!png_image_begin_read_from_file(&image, path.c_str())) {
        error = "libpng failed to read " + path.string() + ": " + image.message;
        return nullptr;
    }

    image.format = PNG_FORMAT_BGRA;  // B, G, R, A in little-endian memory == ARGB8888 on x86-64
    std::vector<uint8_t> pixels(PNG_IMAGE_SIZE(image));
    if (!png_image_finish_read(&image, nullptr, pixels.data(), 0, nullptr)) {
        error = "libpng failed to decode " + path.string() + ": " + image.message;
        png_image_free(&image);
        return nullptr;
    }

    SDL_Surface* surface = SDL_CreateRGBSurfaceWithFormat(
        0, static_cast<int>(image.width), static_cast<int>(image.height),
        32, SDL_PIXELFORMAT_ARGB8888);
    if (!surface) {
        error = std::string("SDL_CreateRGBSurfaceWithFormat failed: ") + SDL_GetError();
        png_image_free(&image);
        return nullptr;
    }

    const int row_bytes = static_cast<int>(image.width) * 4;
    if (SDL_MUSTLOCK(surface)) {
        SDL_LockSurface(surface);
    }
    for (png_uint_32 y = 0; y < image.height; ++y) {
        std::memcpy(static_cast<uint8_t*>(surface->pixels) + y * surface->pitch,
                    pixels.data() + y * row_bytes,
                    static_cast<std::size_t>(row_bytes));
    }
    if (SDL_MUSTLOCK(surface)) {
        SDL_UnlockSurface(surface);
    }
    png_image_free(&image);
    return surface;
#endif
}

}  // namespace mappy
