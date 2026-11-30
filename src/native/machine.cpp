#include "machine.hpp"

#include <algorithm>
#include <limits>
#include <stdexcept>
#include <utility>

namespace mappy {
namespace {

constexpr auto never = std::numeric_limits<std::uint64_t>::max();
constexpr auto clocks_per_sample = Machine::clock / Machine::sample_rate;
constexpr unsigned io_delay = 77; // 50 microseconds after the start of vblank.
constexpr unsigned vblank_start = Machine::vblank_start;

} // namespace

Machine::Machine(const Assets& assets, Programs programs, const Processor::Factory& main,
                 const Processor::Factory& sound, VBlankObserver observe_vblank,
                 IoObserver observe_io)
    : board_(assets), programs_(programs), main_cpu_(main({this, read_main, write_main})),
      sound_cpu_(sound({this, read_sound, write_sound})), observe_vblank_(std::move(observe_vblank)),
      observe_io_(std::move(observe_io)) {
    if ((!programs.main.empty() && programs.main.size() != 0x6000) ||
        (!programs.sound.empty() && programs.sound.size() != 0x2000) ||
        !main_cpu_ || !sound_cpu_) {
        throw std::invalid_argument("Invalid program window or processor");
    }
    reset();
}

void Machine::reset() {
    board_.clear_ram();
    time_ = 0;
    vblank_time_ = vblank_start;
    sample_time_ = 0;
    reset_board();
    frame_ = &board_.render();
}

void Machine::reset_board() {
    board_.reset_devices();
    io_time_ = never;
    main_cpu_->reset(time_);
    sound_cpu_->reset(time_);
    main_cpu_->set_irq(time_, false);
    sound_cpu_->set_irq(time_, false);
    main_time_ = time_;
    sound_time_ = never;
}

std::uint8_t Machine::read_main(void* instance, std::uint16_t address) {
    auto& machine = *static_cast<Machine*>(instance);
    if (address >= 0xa000 && !machine.programs_.main.empty())
        return machine.programs_.main[address - 0xa000];
    return machine.board_.read(Board::Bus::main, address);
}

std::uint8_t Machine::read_sound(void* instance, std::uint16_t address) {
    auto& machine = *static_cast<Machine*>(instance);
    if (address >= 0xe000 && !machine.programs_.sound.empty())
        return machine.programs_.sound[address - 0xe000];
    return machine.board_.read(Board::Bus::sound, address);
}

void Machine::write_main(void* instance, std::uint16_t address, std::uint8_t data) {
    static_cast<Machine*>(instance)->write_board(Board::Bus::main, address, data);
}

void Machine::write_sound(void* instance, std::uint16_t address, std::uint8_t data) {
    static_cast<Machine*>(instance)->write_board(Board::Bus::sound, address, data);
}

void Machine::write_board(Board::Bus bus, std::uint16_t address, std::uint8_t data) {
    const auto change = board_.write(bus, address, data);
    if (!change) return;
    const auto [index, on] = *change;
    switch (index) {
    case 0:
        if (!on) sound_cpu_->set_irq(time_, false);
        break;
    case 1:
        if (!on) main_cpu_->set_irq(time_, false);
        break;
    case 5:
        if (on) {
            sound_cpu_->reset(time_);
            sound_time_ = time_;
        } else {
            sound_cpu_->set_irq(time_, false);
            sound_time_ = never;
        }
        break;
    }
}

void Machine::schedule_writes(std::vector<BusWrite> writes) {
    std::ranges::stable_sort(writes, {}, &BusWrite::tick);
    if (!writes.empty() && writes.front().tick < time_) {
        throw std::invalid_argument("Scheduled writes must not be in the past");
    }
    writes_ = std::move(writes);
    next_write_ = 0;
    write_time_ = writes_.empty() ? never : writes_.front().tick;
}

void Machine::vblank() {
    if (observe_vblank_) observe_vblank_(time_, board_);
    frame_ = &board_.render();
    if (board_.watchdog_expired()) reset_board();
    if (board_.latch(0)) sound_cpu_->set_irq(time_, true);
    if (board_.latch(1)) main_cpu_->set_irq(time_, true);
    if (board_.latch(4)) io_time_ = time_ + io_delay;
    vblank_time_ += clocks_per_frame;
}

void Machine::run_until(std::uint64_t end, const InputState& input) {
    while (true) {
        time_ = std::min({main_time_, sound_time_, sample_time_, vblank_time_, io_time_,
                          write_time_, end});
        if (time_ == end) return;
        if (time_ == write_time_) {
            const auto& write = writes_[next_write_++];
            write_board(write.bus, write.address, write.value);
            write_time_ = next_write_ < writes_.size() ? writes_[next_write_].tick : never;
        } else if (time_ == vblank_time_) {
            vblank();
        } else if (time_ == io_time_) {
            const auto sampled = board_.tick_io(input);
            if (sampled && observe_io_) observe_io_(time_, *sampled);
            io_time_ = never;
        } else if (time_ == sample_time_) {
            samples_[sample_index_] = board_.sample();
            std::ranges::copy(board_.sample_steps(), steps_.begin() + steps_per_sample * sample_index_);
            ++sample_index_;
            sample_time_ += clocks_per_sample;
        } else if (time_ == main_time_) {
            main_time_ += std::max(1u, main_cpu_->step(time_));
        } else {
            const auto elapsed = std::max(1u, sound_cpu_->step(time_));
            if (sound_time_ != never) sound_time_ += elapsed;
        }
    }
}

void Machine::advance_frame(InputState input, std::span<const InputChange> changes) {
    const auto end = time_ + clocks_per_frame;
    if (!changes.empty() &&
        (changes.front().tick < time_ || changes.back().tick >= end ||
         !std::ranges::is_sorted(changes, {}, &InputChange::tick))) {
        throw std::invalid_argument("Input changes must be ordered within the current frame");
    }
    sample_index_ = 0;
    for (const auto& change : changes) {
        // run_until stops before events at its end tick, so the new state wins ties.
        run_until(change.tick, input);
        input = change.state;
    }
    run_until(end, input);
}

} // namespace mappy
