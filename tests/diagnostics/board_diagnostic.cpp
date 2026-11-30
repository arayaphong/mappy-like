#include "native/cpu6809.hpp"
#include "diagnostic_media.hpp"
#include "native/machine.hpp"

#include <algorithm>
#include <array>
#include <functional>
#include <iostream>
#include <optional>
#include <stdexcept>
#include <string_view>
#include <utility>
#include <vector>

namespace {

using mappy::Assets;
using mappy::Board;
using mappy::Cpu6809;
using mappy::Machine;
using mappy::Processor;
using Tick = std::uint64_t;

constexpr unsigned vblank = 21'504;
constexpr unsigned io_read = vblank + 77;
constexpr unsigned frame_ticks = Machine::clocks_per_frame;

void require(bool condition, const char* message) {
    if (!condition) throw std::runtime_error(message);
}

auto make_store_program(std::span<const std::pair<std::uint16_t, std::uint8_t>> writes) {
    // Hand-authored test program at $A000, with a reset vector and a final self-loop.
    std::array<std::uint8_t, 0x6000> program{};
    auto out = program.begin();
    for (const auto& [address, value] : writes) {
        *out++ = 0x86; // LDA #value
        *out++ = value;
        *out++ = 0xb7; // STA address
        *out++ = static_cast<std::uint8_t>(address >> 8);
        *out++ = static_cast<std::uint8_t>(address);
    }
    *out++ = 0x20; // BRA *
    *out = 0xfe;
    program[0x5ffe] = 0xa0;
    return program;
}

class Probe final : public Processor {
public:
    using Step = std::function<unsigned(Tick)>;
    using Reset = std::function<void(Tick)>;
    using Irq = std::function<void(Tick, bool)>;

    explicit Probe(Step step, Reset reset = {}, Irq irq = {})
        : step_(std::move(step)), reset_(std::move(reset)), irq_(std::move(irq)) {}
    void reset(Tick tick) override { if (reset_) reset_(tick); }
    void set_irq(Tick tick, bool on) override { if (irq_) irq_(tick, on); }
    unsigned step(Tick tick) override { return step_(tick); }

private:
    Step step_;
    Reset reset_;
    Irq irq_;
};

void check_scheduler() {
    constexpr unsigned expiry = vblank + 9 * frame_ticks;
    Assets assets{};
    assets.waveforms.fill(15);
    std::vector<std::pair<Tick, std::string_view>> events;
    const auto log = [&](Tick tick, std::string_view event) {
        if (tick == 0 || tick == vblank || tick == io_read || tick == expiry)
            events.emplace_back(tick, event);
    };
    const auto main = [&](Processor::Bus bus) {
        return std::make_unique<Probe>([&, bus](Tick tick) -> unsigned {
            log(tick, "main step");
            const auto write = [bus](std::uint16_t addr, std::uint8_t value = 0) {
                bus.write(bus.context, addr, value);
            };
            if (tick == 0) {
                write(0x4808, 3);    // Read player controls.
                write(0x5009);       // Enable 58XX.
                write(0x5001);       // Enable sound IRQ.
                write(0x5003);       // Enable main IRQ.
                write(0x5007);       // Enable 15XX output.
                write(0x500b);       // Release the sound CPU.
                write(0x4004, 1);    // Set voice frequency while volume is zero.
                write(0x4100, 0x43); // Main-to-sound shared RAM.
                return vblank;
            }
            if (tick == vblank) {
                require(bus.read(bus.context, 0x4101) == 0x95, "Sound-to-main shared RAM");
                write(0x4003, 15);
                return 77;
            }
            if (tick == io_read) return frame_ticks - 77;
            if (tick == vblank + frame_ticks) write(0x8000); // Kick the watchdog.
            return 10 * frame_ticks;
        }, [&](Tick tick) { log(tick, "main reset"); },
           [&](Tick tick, bool on) { log(tick, on ? "main IRQ on" : "main IRQ off"); });
    };
    const auto sound = [&](Processor::Bus bus) {
        return std::make_unique<Probe>([&, bus](Tick tick) -> unsigned {
            log(tick, "sound step");
            if (tick == 0) {
                require(bus.read(bus.context, 0x0100) == 0x43, "Main step must precede sound");
                bus.write(bus.context, 0x0101, 0x95);
                return vblank;
            }
            if (tick == vblank) return 77;
            if (tick == io_read) bus.write(bus.context, 0x2000, 0); // Clear sound IRQ.
            return 10 * frame_ticks;
        }, [&](Tick tick) { log(tick, "sound reset"); },
           [&](Tick tick, bool on) { log(tick, on ? "sound IRQ on" : "sound IRQ off"); });
    };

    Machine machine(assets, {}, main, sound,
                    [&](Tick tick, const Board&) { log(tick, "vblank"); },
                    [&](Tick tick, const mappy::NamcoIo::ControlSample&) { log(tick, "58XX read"); });
    machine.advance_frame({});
    require(machine.audio()[vblank / 32] == 0 && machine.audio()[vblank / 32 + 1] != 0,
            "PCM sample must precede the coincident main CPU write");
    for (unsigned frame = 1; frame < 10; ++frame) machine.advance_frame({});
    const decltype(events) expected{
        {0, "main reset"}, {0, "sound reset"}, {0, "main IRQ off"}, {0, "sound IRQ off"},
        {0, "main step"}, {0, "sound reset"}, {0, "sound step"},
        {vblank, "vblank"}, {vblank, "sound IRQ on"}, {vblank, "main IRQ on"},
        {vblank, "main step"}, {vblank, "sound step"},
        {io_read, "58XX read"}, {io_read, "main step"}, {io_read, "sound step"},
        {io_read, "sound IRQ off"},
        {expiry, "vblank"}, {expiry, "main reset"}, {expiry, "sound reset"},
        {expiry, "main IRQ off"}, {expiry, "sound IRQ off"}, {expiry, "main step"},
    };
    require(events == expected, "VBlank, IRQ, 58XX and CPU order or watchdog deadline differs");
    std::cout << "Scheduler order, shared bus, IRQ and watchdog reset at tick " << expiry << " match\n";
}

void check_diagnostic_picture() {
    constexpr std::uint16_t tile = 0x0107;
    constexpr std::uint16_t work = 0x1400;
    constexpr std::uint16_t scroll = 0x3888;
    constexpr std::uint16_t flip = 0x5005;
    constexpr std::array<std::pair<std::uint16_t, std::uint8_t>, 4> writes{{
        {tile, 1}, {work, 0x5a}, {scroll, 0}, {flip, 0},
    }};
    Assets assets{};
    assets.characters.fill(0xff);
    std::fill_n(assets.characters.begin() + 16, 16, 0);
    assets.palette[31] = 0xff;
    assets.tile_lookup[3] = 15;

    const auto program = make_store_program(writes);

    const auto cpu = [](Processor::Bus bus) {
        return std::make_unique<mappy::Cpu6809>(bus.context, bus.read, bus.write);
    };
    unsigned native_steps = 0;
    const auto native = [&](Processor::Bus bus) {
        return std::make_unique<Probe>([&, bus](Tick tick) {
            require(tick == 0, "Unexpected native diagnostic step");
            for (const auto& [address, value] : writes) bus.write(bus.context, address, value);
            ++native_steps;
            return frame_ticks;
        });
    };
    const auto held_sound = [](Processor::Bus) {
        return std::make_unique<Probe>([](Tick) -> unsigned {
            throw std::runtime_error("Sound CPU should remain in reset");
        });
    };
    unsigned captures = 0;
    const auto validate = [&](Tick tick, const Board& board) {
        require(tick == vblank && board.scroll() == 17 && board.latch(2),
                "Diagnostic timing, scroll or flip differs");
        std::array<std::uint8_t, 0x1000> video{};
        std::array<std::uint8_t, 0x1800> work_ram{};
        video[tile] = 1;
        work_ram[work - 0x1000] = 0x5a;
        require(std::ranges::equal(board.video_ram(), video), "Diagnostic Video RAM differs");
        require(std::ranges::equal(board.work_ram(), work_ram), "Diagnostic Work RAM differs");
        ++captures;
    };

    Machine emulated(assets, {program, {}}, cpu, held_sound, validate);
    Machine diagnostic(assets, {}, native, held_sound, validate);
    const auto blank = diagnostic.frame();
    emulated.advance_frame({});
    diagnostic.advance_frame({});
    require(captures == 2 && native_steps == 1, "Missing VBlank capture or native step");
    require(emulated.frame() == diagnostic.frame(), "Diagnostic framebuffers differ");
    require(diagnostic.frame() != blank, "Diagnostic should produce a visible change");
    std::cout << "MC6809 and C++ diagnostic match 10240 RAM bytes, scroll, flip and "
              << diagnostic.frame().size() << " pixels at tick " << vblank << '\n';
}

struct WatchdogBus {
    static constexpr std::uint16_t rom_start = 0xa100;
    static constexpr std::uint16_t watchdog = 0x8000;
    using Program = std::array<std::uint8_t, 9>;

    struct Write {
        Tick tick;
        std::uint16_t address;
        std::uint8_t value;

        bool operator==(const Write&) const = default;
    };

    Board board;
    Program program;
    Tick now = 0;
    std::vector<Write> writes;

    static std::uint8_t read(void* context, std::uint16_t address) {
        const auto& bus = *static_cast<WatchdogBus*>(context);
        if (address == 0xfffe) return rom_start >> 8;
        if (address == 0xffff) return rom_start & 0xff;
        if (address >= rom_start && address < rom_start + bus.program.size()) {
            return bus.program[address - rom_start];
        }
        return bus.board.read(Board::Bus::main, address);
    }

    static void write(void* context, std::uint16_t address, std::uint8_t value) {
        auto& bus = *static_cast<WatchdogBus*>(context);
        bus.writes.push_back({bus.now, address, value});
        bus.board.write(Board::Bus::main, address, value);
    }
};

unsigned run_native_watchdog(Processor::Bus bus, Cpu6809::Registers& registers) {
    bus.write(bus.context, WatchdogBus::watchdog, registers.b);

    // The extended byte store advances over three instruction bytes and sets N/Z,
    // clears V, and preserves the remaining condition-code bits.
    constexpr std::uint8_t negative = 0x08;
    constexpr std::uint8_t zero = 0x04;
    constexpr std::uint8_t overflow = 0x02;
    registers.pc = static_cast<std::uint16_t>(registers.pc + 3);
    registers.cc &= ~(negative | zero | overflow);
    if (registers.b & 0x80) registers.cc |= negative;
    if (registers.b == 0) registers.cc |= zero;
    return 5;
}

void check_watchdog_comparison() {
    struct Case {
        std::uint8_t b, in_cc, out_cc;
    };
    constexpr std::array cases{
        Case{0x20, 0xf0, 0xf0}, Case{0x00, 0xfb, 0xf5}, Case{0x80, 0xf7, 0xf9},
        Case{0xff, 0x03, 0x09}, Case{0x7f, 0x0f, 0x01},
    };
    constexpr Tick start = 64;
    const Assets assets{};
    Board initial(assets);
    initial.write(Board::Bus::main, 0x0100, 0x13);
    initial.write(Board::Bus::main, 0x1400, 0x57);
    initial.write(Board::Bus::main, 0x4100, 0x9b);
    for (unsigned blank = 0; blank < 7; ++blank) {
        require(!initial.watchdog_expired(), "Watchdog expired before its eighth VBlank");
    }
    auto untreated = initial;
    require(untreated.watchdog_expired(), "Positive control did not expire on the next VBlank");

    for (const auto& [value, initial_cc, expected_cc] : cases) {
        // This diagnostic prepares flags independently of B before the extended STB.
        const WatchdogBus::Program program{
            0xc6, value, 0x1c, 0x00, 0x1a, initial_cc, 0xf7, 0x80, 0x00,
        };
        WatchdogBus emulated{initial, program, 0, {}};
        mappy::Cpu6809 cpu(&emulated, WatchdogBus::read, WatchdogBus::write);
        cpu.reset(0);
        for (unsigned instruction = 0; instruction < 3; ++instruction) cpu.step(0);

        const auto before = cpu.registers();
        require(before.pc == WatchdogBus::rom_start + 6 && before.b == value &&
                before.cc == initial_cc && emulated.writes.empty(), "Invalid watchdog diagnostic setup");

        auto native = emulated;
        auto native_output = before;
        emulated.now = native.now = start;
        const auto elapsed = cpu.step(start);
        const auto native_elapsed = run_native_watchdog(
            {&native, WatchdogBus::read, WatchdogBus::write}, native_output);
        const auto after = cpu.registers();

        const std::vector<WatchdogBus::Write> expected_writes{{start, WatchdogBus::watchdog, value}};
        require(emulated.writes == expected_writes && native.writes == emulated.writes,
                "Watchdog bus address, tick or value differs");
        auto expected_state = before;
        expected_state.pc = WatchdogBus::rom_start + program.size();
        expected_state.cc = expected_cc;
        require(after == expected_state && native_output == after, "Watchdog exit registers differ");
        require(elapsed == 5 && native_elapsed == elapsed, "Watchdog step must take five ticks");
        for (auto* bus : {&emulated, &native}) {
            require(std::ranges::equal(bus->board.video_ram(), initial.video_ram()) &&
                    std::ranges::equal(bus->board.work_ram(), initial.work_ram()) &&
                    std::ranges::equal(bus->board.shared_ram(), initial.shared_ram()),
                    "Watchdog write altered RAM");
            for (unsigned blank = 1; blank <= 8; ++blank) {
                require(bus->board.watchdog_expired() == (blank == 8),
                        "Watchdog did not restart its eight-VBlank deadline");
            }
        }
    }
    std::cout << "MC6809 and C++ watchdog match bus write, RAM, exit registers and 5 ticks in "
              << cases.size() << " cases\n";
}

struct WatchdogTransition {
    Tick tick;
    unsigned elapsed;
    Cpu6809::Registers before, after;

    bool operator==(const WatchdogTransition&) const = default;
};

struct ScheduledWatchdogTrace {
    std::vector<Tick> resets;
    std::vector<WatchdogBus::Write> writes;
    std::optional<WatchdogTransition> watchdog;
    std::optional<Tick> next_step;
    unsigned native_steps = 0;
    unsigned opcode_fetches = 0;
};

// This processor is driven by the scheduler with the explicit instruction boundary
// of the diagnostic program below. The other instructions still use the CPU core.
class ScheduledWatchdogProcessor final : public Processor {
public:
    ScheduledWatchdogProcessor(Bus bus, std::uint16_t watchdog_pc, bool hybrid,
                               ScheduledWatchdogTrace& trace)
        : bus_(bus), watchdog_pc_(watchdog_pc), hybrid_(hybrid), trace_(trace),
          core_(this, read, write) {}

    void reset(Tick tick) override {
        trace_.resets.push_back(tick);
        core_.reset(tick);
    }

    void set_irq(Tick tick, bool asserted) override {
        require(!asserted, "Unexpected IRQ in watchdog diagnostic");
        core_.set_irq(tick, asserted);
    }

    unsigned step(Tick tick) override {
        tick_ = tick;
        if (trace_.watchdog && !trace_.next_step) trace_.next_step = tick;
        if (core_.pc() != watchdog_pc_) return core_.step(tick);

        const auto before = core_.registers();
        unsigned elapsed;
        if (hybrid_) {
            auto after = before;
            elapsed = run_native_watchdog({this, read, write}, after);
            core_.set_pc_and_cc(after.pc, after.cc);
            ++trace_.native_steps;
        } else {
            elapsed = core_.step(tick);
        }
        require(!trace_.watchdog, "Unexpected repeated watchdog instruction");
        trace_.watchdog = WatchdogTransition{tick, elapsed, before, core_.registers()};
        return elapsed;
    }

private:
    static std::uint8_t read(void* context, std::uint16_t address) {
        auto& self = *static_cast<ScheduledWatchdogProcessor*>(context);
        if (address == self.watchdog_pc_) ++self.trace_.opcode_fetches;
        return self.bus_.read(self.bus_.context, address);
    }

    static void write(void* context, std::uint16_t address, std::uint8_t value) {
        auto& self = *static_cast<ScheduledWatchdogProcessor*>(context);
        self.trace_.writes.push_back({self.tick_, address, value});
        self.bus_.write(self.bus_.context, address, value);
    }

    Bus bus_;
    const std::uint16_t watchdog_pc_;
    const bool hybrid_;
    ScheduledWatchdogTrace& trace_;
    Cpu6809 core_;
    Tick tick_ = 0;
};

void check_scheduled_watchdog() {
    // Wait through one VBlank, then seed distinct register and flag values.
    constexpr auto startup = std::to_array<std::uint8_t>({
        0x8e, 0x10, 0x00, // LDX #$1000
        0x30, 0x1f,       // LEAX -1,X
        0x26, 0xfc,       // BNE back to LEAX
        0x8e, 0x12, 0x34, // LDX #$1234
        0x10, 0x8e, 0x34, 0x56, // LDY #$3456
        0xce, 0x56, 0x78,       // LDU #$5678
        0x10, 0xce, 0x23, 0x00, // LDS #$2300
        0x86, 0x44, 0x1f, 0x8b, // LDA #$44 / TFR A,DP
        0x86, 0x23,             // LDA #$23
        0xc6, 0x80,             // LDB #$80
        0x1c, 0x00, 0x1a, 0x37, // ANDCC #0 / ORCC #$37
    });
    constexpr auto body = std::to_array<std::uint8_t>({
        0xf7, 0x80, 0x00, // STB $8000
        0x2b, 0x02,       // BMI skips the failure value if N was restored
        0xc6, 0x00,       // LDB #0
        0xf7, 0x14, 0x00, // STB $1400
        0x20, 0xfe,       // BRA *
    });
    constexpr std::uint16_t entry = 0xa000 + startup.size();
    std::array<std::uint8_t, 0x6000> program{};
    auto next = std::ranges::copy(startup, program.begin()).out;
    std::ranges::copy(body, next);
    program[0x5ffe] = 0xa0;

    ScheduledWatchdogTrace reference, comparison;
    const auto reference_cpu = [&](Processor::Bus bus) {
        return std::make_unique<ScheduledWatchdogProcessor>(bus, entry, false, reference);
    };
    const auto hybrid_cpu = [&](Processor::Bus bus) {
        return std::make_unique<ScheduledWatchdogProcessor>(bus, entry, true, comparison);
    };
    const auto held_sound = [](Processor::Bus) {
        return std::make_unique<Probe>([](Tick) -> unsigned {
            throw std::runtime_error("Unexpected sound CPU step in watchdog diagnostic");
        });
    };

    const Assets assets{};
    const auto capture_ram = [](const Board& board) {
        std::array<std::uint8_t, 0x2c00> ram;
        auto work = std::ranges::copy(board.video_ram(), ram.begin()).out;
        auto shared = std::ranges::copy(board.work_ram(), work).out;
        std::ranges::copy(board.shared_ram(), shared);
        return ram;
    };
    std::array<std::uint8_t, 0x2c00> reference_ram;
    std::optional<Tick> reference_tick;
    unsigned matching_vblanks = 0;
    const auto reference_vblank = [&](Tick tick, const Board& board) {
        reference_ram = capture_ram(board);
        reference_tick = tick;
    };
    const auto compare_vblank = [&](Tick tick, const Board& board) {
        require(reference_tick == tick && capture_ram(board) == reference_ram,
                "RAM differed at VBlank during the scheduled watchdog diagnostic");
        ++matching_vblanks;
        if (tick == vblank + frame_ticks) {
            require(board.read(Board::Bus::main, 0x1400) == 0x80,
                    "The following MC6809 branch did not see the restored flags and B");
        }
    };
    Machine emulated(assets, {program, {}}, reference_cpu, held_sound, reference_vblank);
    Machine hybrid(assets, {program, {}}, hybrid_cpu, held_sound, compare_vblank);
    for (unsigned frame = 0; frame < 9; ++frame) {
        emulated.advance_frame({});
        hybrid.advance_frame({});
        require(emulated.frame() == hybrid.frame() && std::ranges::equal(emulated.audio(), hybrid.audio()),
                "Framebuffer or PCM differed during the scheduled watchdog diagnostic");
    }
    require(matching_vblanks == 9, "Expected nine VBlank comparisons");
    require(reference.watchdog && reference.watchdog == comparison.watchdog,
            "Watchdog CPU snapshots or timing differed");
    const auto& step = *comparison.watchdog;
    const Cpu6809::Registers expected_entry{entry, 0x1234, 0x3456, 0x5678, 0x2300,
                                            0x23, 0x80, 0x44, 0x37};
    auto expected_exit = expected_entry;
    expected_exit.pc += 3;
    expected_exit.cc = 0x39;
    require(step.before == expected_entry && step.after == expected_exit,
            "Expected distinct register values at the watchdog boundary");
    require(vblank < step.tick && step.tick < vblank + frame_ticks && step.elapsed == 5 &&
            reference.next_step == step.tick + 5 && comparison.next_step == reference.next_step,
            "The scheduler did not charge the same five ticks");
    require(reference.writes == comparison.writes && comparison.writes.size() == 2 &&
            comparison.writes.front() == WatchdogBus::Write{step.tick, 0x8000, 0x80},
            "Scheduled bus writes differed");
    require(reference.opcode_fetches == 1 && comparison.opcode_fetches == 0 &&
            reference.native_steps == 0 && comparison.native_steps == 1,
            "C++ must handle the watchdog exactly once while bypassing its opcode fetch");
    const Tick expiry = vblank + 8 * frame_ticks;
    require(reference.resets == comparison.resets && comparison.resets == std::vector<Tick>{0, expiry},
            "Scheduled watchdog reset deadline differed");
    std::cout << "Hybrid diagnostic: one C++ watchdog write at tick " << step.tick
              << ", resume at " << *comparison.next_step << ", watchdog reset at " << expiry
              << ", RAM, framebuffer and PCM match 9 VBlanks\n";
}

void check_interactive_controls() {
    std::array<std::uint8_t, 0x1000> tiles{};
    Assets test_assets{};
    test_assets.waveforms.fill(15);
    Machine machine(test_assets, {}, mappy::diagnostic::make_interactive_processor,
                    mappy::diagnostic::make_idle_processor, [&](Tick, const Board& board) {
                        std::ranges::copy(board.video_ram(), tiles.begin());
                    });
    const auto silent = [&] {
        return std::ranges::all_of(machine.audio(), [](auto sample) { return sample == 0; });
    };
    machine.advance_frame({});
    const auto checks = tiles;
    require(silent(), "The interactive tone must start muted");
    machine.advance_frame({.left = true});
    machine.advance_frame({.left = true});
    const auto stripes = tiles;
    require(stripes != checks, "Left must change the tile pattern through 58XX");
    machine.advance_frame({.right = true, .action = true});
    machine.advance_frame({.right = true, .action = true});
    const auto border = tiles;
    require(border != stripes && border != checks, "Right must select a distinct tile pattern");
    require(!silent(), "Space must drive the 15XX PCM output");
    for (unsigned frame = 0; frame < 9; ++frame) machine.advance_frame({});
    require(silent() && tiles == border, "Release must stop the tone and preserve the chosen tiles");
    std::cout << "Native board controls: distinct tile patterns and hold-to-play 15XX tone\n";
}

} // namespace

int main(int argc, char** argv) {
    try {
        if (argc == 5 && std::string_view(argv[1]) == "--render-media") {
            const auto assets = Assets::load(argv[2]);
            const auto program = make_store_program(mappy::diagnostic::media_writes);
            const auto cpu = [](Processor::Bus bus) {
                return std::make_unique<Cpu6809>(bus.context, bus.read, bus.write);
            };
            Machine machine(assets, {program, {}}, cpu, mappy::diagnostic::make_idle_processor);
            mappy::diagnostic::render_media(machine, argv[3], argv[4]);
            return 0;
        }
        if (argc != 1) {
            std::cerr << "Usage: board-diagnostic [--render-media ASSETS FRAME.ppm TONE.wav]\n";
            return 2;
        }
        check_scheduler();
        check_diagnostic_picture();
        check_watchdog_comparison();
        check_scheduled_watchdog();
        check_interactive_controls();
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
