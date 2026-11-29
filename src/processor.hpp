#pragma once

#include <cstdint>
#include <functional>
#include <memory>

namespace mappy {

class Processor {
public:
    struct Bus {
        void* context;
        std::uint8_t (*read)(void*, std::uint16_t);
        void (*write)(void*, std::uint16_t, std::uint8_t);
    };
    using Factory = std::function<std::unique_ptr<Processor>(Bus)>;

    virtual ~Processor() = default;
    virtual void reset(std::uint64_t tick) = 0;
    virtual void set_irq(std::uint64_t tick, bool asserted) = 0;
    virtual unsigned step(std::uint64_t tick) = 0;
};

} // namespace mappy
