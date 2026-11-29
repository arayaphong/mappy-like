#include "board.hpp"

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

Board::Board(const Assets& assets)
    : video_(assets.characters, assets.sprites, assets.palette, assets.tile_lookup,
             assets.sprite_lookup), sound_(assets.waveforms) {}

void Board::clear_ram() {
    vram_.fill(0);
    work_ram_.fill(0);
}

void Board::reset_devices() {
    latch_ = 0;
    scroll_ = 0;
    watchdog_ = 0;
    io_.set_reset(true);
    sound_.set_enabled(false);
}

std::uint8_t Board::read(Bus bus, std::uint16_t address) const {
    if (bus == Bus::sound) return address < 0x400 ? sound_.read(address) : 0;
    if (address < 0x1000) return vram_[address];
    if (address < 0x2800) return work_ram_[address - 0x1000];
    if (address >= 0x4000 && address < 0x4400) return sound_.read(address - 0x4000);
    if (address >= 0x4800 && address < 0x4820) return io_.read(address - 0x4800);
    return 0;
}

std::optional<Board::LatchChange> Board::write(Bus bus, std::uint16_t address, std::uint8_t value) {
    if (bus == Bus::sound) {
        if (address < 0x400) sound_.write(address, value);
        else if (address >= 0x2000 && address < 0x2010) return set_latch(address);
        return std::nullopt;
    }

    if (address < 0x1000) {
        vram_[address] = value;
    } else if (address < 0x2800) {
        work_ram_[address - 0x1000] = value;
    } else if (address >= 0x3800 && address < 0x4000) {
        scroll_ = static_cast<std::uint8_t>((address - 0x3800) >> 3);
    } else if (address >= 0x4000 && address < 0x4400) {
        sound_.write(address - 0x4000, value);
    } else if (address >= 0x4800 && address < 0x4820) {
        io_.write(address - 0x4800, value);
    } else if (address >= 0x5000 && address < 0x5010) {
        return set_latch(address);
    } else if (address == 0x8000) {
        watchdog_ = 0;
    }
    return std::nullopt;
}

std::optional<Board::LatchChange> Board::set_latch(std::uint16_t address) {
    const unsigned index = (address & 0x0e) >> 1;
    const bool on = address & 1;
    if (latch(index) == on) return std::nullopt;
    const auto mask = 1u << index;
    latch_ = static_cast<std::uint8_t>(on ? latch_ | mask : latch_ & ~mask);
    if (index == 3) sound_.set_enabled(on);
    if (index == 4) io_.set_reset(!on);
    return LatchChange{index, on};
}

const Video::Frame& Board::render() {
    return video_.render(vram_, work_ram_, scroll_, latch(2));
}

} // namespace mappy
