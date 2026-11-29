#pragma once

#include <cstdint>
#include <memory>

namespace mappy {

class Cpu6809 final {
public:
    using Read = std::uint8_t (*)(void*, std::uint16_t);
    using Write = void (*)(void*, std::uint16_t, std::uint8_t);

    Cpu6809(void* context, Read read, Write write);
    ~Cpu6809();

    Cpu6809(const Cpu6809&) = delete;
    Cpu6809& operator=(const Cpu6809&) = delete;

    void reset();
    void set_irq(bool asserted);
    unsigned step();
    std::uint16_t pc() const;

private:
    class BusCpu;
    std::unique_ptr<BusCpu> cpu_;
};

}  // namespace mappy
