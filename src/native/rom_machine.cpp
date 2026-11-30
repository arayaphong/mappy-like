#include "machine.hpp"

#include "cpu6809.hpp"
#include "rom_program.hpp"

#include <utility>

namespace mappy {
namespace {

std::unique_ptr<Processor> make_cpu(Processor::Bus bus) {
    return std::make_unique<Cpu6809>(bus.context, bus.read, bus.write);
}

} // namespace

Machine::Machine(const Assets& assets, VBlankObserver observe_vblank, IoObserver observe_io)
    : Machine(assets, {program::main, program::sound}, make_cpu, make_cpu,
              std::move(observe_vblank), std::move(observe_io)) {}

} // namespace mappy
