#include "assets.hpp"

#include <fstream>
#include <stdexcept>

namespace mappy {
namespace {

constexpr std::array<char, 9> asset_header{'M', 'P', 'Y', 'A', 'S', 'S', 'E', 'T', '\x01'};

} // namespace

Assets Assets::load(const std::filesystem::path& path) {
    std::ifstream file(path, std::ios::binary);
    if (!file) {
        throw std::runtime_error("Could not open assets: " + path.string());
    }
    auto read = [&file](auto& bytes) {
        file.read(reinterpret_cast<char*>(bytes.data()), bytes.size());
    };
    std::array<char, asset_header.size()> header{};
    read(header);
    Assets assets{};
    read(assets.characters);
    read(assets.sprites);
    read(assets.palette);
    read(assets.tile_lookup);
    read(assets.sprite_lookup);
    read(assets.waveforms);
    if (!file || header != asset_header || file.peek() != std::char_traits<char>::eof()) {
        throw std::runtime_error("Invalid mappy.assets file: " + path.string());
    }
    return assets;
}

} // namespace mappy
