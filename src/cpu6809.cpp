#include "cpu6809.hpp"

#include "mc6809.hpp"

namespace mappy {

class Cpu6809::BusCpu final : public mc6809 {
public:
    BusCpu(void* context, Read read, Write write)
        : context_(context), read_(read), write_(write) {
        assign_irq_line(&irq_line_high_);
    }

    void set_irq(bool asserted) { irq_line_high_ = !asserted; }

private:
    std::uint8_t read8(std::uint16_t address) const override {
        return read_(context_, address);
    }

    void write8(std::uint16_t address, std::uint8_t value) const override {
        write_(context_, address, value);
    }

    void* context_;
    Read read_;
    Write write_;
    bool irq_line_high_ = true;
};

Cpu6809::Cpu6809(void* context, Read read, Write write)
    : cpu_(std::make_unique<BusCpu>(context, read, write)) {}

Cpu6809::~Cpu6809() = default;

void Cpu6809::reset() { cpu_->reset(); }

void Cpu6809::set_irq(bool asserted) { cpu_->set_irq(asserted); }

unsigned Cpu6809::step() {
    const auto cycles = cpu_->execute();
    // Keep the board scheduler moving even on reserved opcodes, which the
    // upstream core reports as zero cycles.
    return cycles == 0 ? 1 : cycles;
}

std::uint16_t Cpu6809::pc() const { return cpu_->get_pc(); }

}  // namespace mappy
