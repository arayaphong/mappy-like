#ifndef MAPPY_REIMPL_PNG_LOADER_HPP
#define MAPPY_REIMPL_PNG_LOADER_HPP

#include <SDL.h>
#include <filesystem>
#include <string>

namespace mappy {

// Load an RGBA PNG into a newly allocated ARGB8888 SDL_Surface.
// Uses SDL2_image when compiled with HAVE_SDL2_IMAGE, otherwise libpng.
SDL_Surface* load_png_surface(const std::filesystem::path& path, std::string& error);

}  // namespace mappy

#endif  // MAPPY_REIMPL_PNG_LOADER_HPP
