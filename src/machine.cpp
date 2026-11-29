#include "machine.hpp"
#include "rom_program.hpp"

#include <algorithm>
#include <fstream>
#include <limits>
#include <stdexcept>

namespace mappy {
namespace {

constexpr std::array<char, 9> asset_header{'M', 'P', 'Y', 'A', 'S', 'S', 'E', 'T', '\x01'};
constexpr auto never = std::numeric_limits<std::uint64_t>::max();
constexpr auto clocks_per_sample = Machine::clock / Machine::sample_rate;
constexpr unsigned io_delay = 77; // 50 microseconds after the start of vblank.
constexpr unsigned vblank_start = 224 * Machine::clocks_per_line;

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

Machine::Machine(const Assets& assets)
    : video_(assets.characters, assets.sprites, assets.palette, assets.tile_lookup,
             assets.sprite_lookup),
      sound_(assets.waveforms), main_cpu_(this, read_main, write_main),
      sound_cpu_(this, read_sound, write_sound) {
    reset();
}

void Machine::reset() {
    vram_.fill(0);
    work_ram_.fill(0);
    time_ = 0;
    vblank_time_ = vblank_start;
    sample_time_ = 0;
    reset_board();
    frame_ = &video_.render(vram_, work_ram_, scroll_, false);
}

void Machine::reset_board() {
    latch_ = 0;
    scroll_ = 0;
    watchdog_ = 0;
    io_time_ = never;
    io_.set_reset(true);
    sound_.set_enabled(false);
    main_cpu_.reset();
    sound_cpu_.reset();
    main_cpu_.set_irq(false);
    sound_cpu_.set_irq(false);
    main_time_ = time_;
    sound_time_ = never;
}

std::uint8_t Machine::read_main(void* instance, std::uint16_t address) {
    auto& machine = *static_cast<Machine*>(instance);
    if (address < 0x1000) return machine.vram_[address];
    if (address < 0x2800) return machine.work_ram_[address - 0x1000];
    if (address >= 0xa000) return program::main[address - 0xa000];
    if (address >= 0x4000 && address < 0x4400) return machine.sound_.read(address - 0x4000);
    if (address >= 0x4800 && address < 0x4820) return machine.io_.read(address - 0x4800);
    return 0;
}

std::uint8_t Machine::read_sound(void* instance, std::uint16_t address) {
    auto& machine = *static_cast<Machine*>(instance);
    if (address < 0x400) return machine.sound_.read(address);
    if (address >= 0xe000) return program::sound[address - 0xe000];
    return 0;
}

void Machine::write_main(void* instance, std::uint16_t address, std::uint8_t data) {
    auto& machine = *static_cast<Machine*>(instance);
    if (address < 0x1000) {
        machine.vram_[address] = data;
    } else if (address < 0x2800) {
        machine.work_ram_[address - 0x1000] = data;
    } else if (address >= 0x3800 && address < 0x4000) {
        machine.scroll_ = static_cast<std::uint8_t>((address - 0x3800) >> 3);
    } else if (address >= 0x4000 && address < 0x4400) {
        machine.sound_.write(address - 0x4000, data);
    } else if (address >= 0x4800 && address < 0x4820) {
        machine.io_.write(address - 0x4800, data);
    } else if (address >= 0x5000 && address < 0x5010) {
        machine.set_latch(address);
    } else if (address == 0x8000) {
        machine.watchdog_ = 0;
    }
}

void Machine::write_sound(void* instance, std::uint16_t address, std::uint8_t data) {
    auto& machine = *static_cast<Machine*>(instance);
    if (address < 0x400) {
        machine.sound_.write(address, data);
    } else if (address >= 0x2000 && address < 0x2010) {
        machine.set_latch(address);
    }
}

void Machine::set_latch(std::uint16_t address) {
    const auto index = (address & 0x0e) >> 1;
    const auto mask = 1u << index;
    const bool on = address & 1;
    if (static_cast<bool>(latch_ & mask) == on) return;
    latch_ = static_cast<std::uint8_t>(on ? latch_ | mask : latch_ & ~mask);
    switch (index) {
    case 0:
        if (!on) sound_cpu_.set_irq(false);
        break;
    case 1:
        if (!on) main_cpu_.set_irq(false);
        break;
    case 3:
        sound_.set_enabled(on);
        break;
    case 4:
        io_.set_reset(!on);
        break;
    case 5:
        if (on) {
            sound_cpu_.reset();
            sound_time_ = time_;
        } else {
            sound_cpu_.set_irq(false);
            sound_time_ = never;
        }
        break;
    }
}

void Machine::vblank() {
    frame_ = &video_.render(vram_, work_ram_, scroll_, latch_ & 4);
    if (++watchdog_ >= 8) reset_board();
    if (latch_ & 1) sound_cpu_.set_irq(true);
    if (latch_ & 2) main_cpu_.set_irq(true);
    if (latch_ & 16) io_time_ = time_ + io_delay;
    vblank_time_ += clocks_per_frame;
}

void Machine::run_until(std::uint64_t end, const InputState& input) {
    while (true) {
        time_ = std::min({main_time_, sound_time_, sample_time_, vblank_time_, io_time_, end});
        if (time_ == end) return;
        if (time_ == vblank_time_) {
            vblank();
        } else if (time_ == io_time_) {
            io_.tick(input);
            io_time_ = never;
        } else if (time_ == sample_time_) {
            samples_[sample_index_++] = sound_.sample();
            sample_time_ += clocks_per_sample;
        } else if (time_ == main_time_) {
            main_time_ += std::max(1u, main_cpu_.step());
        } else {
            const auto elapsed = std::max(1u, sound_cpu_.step());
            if (sound_time_ != never) sound_time_ += elapsed;
        }
    }
}

void Machine::advance_frame(const InputState& input) {
    sample_index_ = 0;
    run_until(time_ + clocks_per_frame, input);
}

} // namespace mappy
