#pragma once

#include "processor.hpp"

#include <cstdint>
#include <memory>

namespace mappy {

class Cpu6809 final : public Processor {
public:
    using Read = std::uint8_t (*)(void*, std::uint16_t);
    using Write = void (*)(void*, std::uint16_t, std::uint8_t);

    struct Registers {
        std::uint16_t pc, x, y, u, s;
        std::uint8_t a, b, dp, cc;

        bool operator==(const Registers&) const = default;
    };

    Cpu6809(void* context, Read read, Write write);
    ~Cpu6809() override;

    Cpu6809(const Cpu6809&) = delete;
    Cpu6809& operator=(const Cpu6809&) = delete;

    void reset(std::uint64_t tick) override;
    void set_irq(std::uint64_t tick, bool asserted) override;
    unsigned step(std::uint64_t tick) override;
    std::uint16_t pc() const;
    Registers registers() const;
    void set_pc_and_cc(std::uint16_t pc, std::uint8_t cc);

private:
    class BusCpu;
    std::unique_ptr<BusCpu> cpu_;
};

}  // namespace mappy
