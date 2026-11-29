#include "diagnostic_media.hpp"

#include <fstream>
#include <stdexcept>

namespace mappy::diagnostic {
namespace {

constexpr unsigned frames = 6;

class MediaProcessor final : public Processor {
public:
    explicit MediaProcessor(Bus bus) : bus_(bus) {}

    void reset(std::uint64_t) override { next_write_ = 0; }
    void set_irq(std::uint64_t, bool) override {}
    unsigned step(std::uint64_t) override {
        // Match the write tick in the reference's two-tick load and five-tick store.
        if (next_write_ == 0) {
            ++next_write_;
            return 2;
        }
        if (next_write_ > media_writes.size()) return Machine::clocks_per_frame;
        const auto [address, value] = media_writes[next_write_ - 1];
        bus_.write(bus_.context, address, value);
        ++next_write_;
        return 7;
    }

private:
    Bus bus_;
    std::size_t next_write_ = 0;
};

class InteractiveProcessor final : public Processor {
public:
    explicit InteractiveProcessor(Bus bus) : bus_(bus) {}

    void reset(std::uint64_t) override { initialized_ = false; }
    void set_irq(std::uint64_t, bool) override {}
    unsigned step(std::uint64_t) override {
        if (!initialized_) {
            write(0x4808, 1);    // 58XX reads the control ports into registers 4–7.
            write(0x5009, 0);    // Release 58XX reset.
            write(0x4005, 0x2c); // Tone frequency.
            write(0x4003, 0);
            write(0x5007, 0);    // Enable 15XX output.
            draw(Pattern::checks);
            initialized_ = true;
        } else {
            const auto directions = bus_.read(bus_.context, 0x4805);
            const bool left = directions & 0x08;
            const bool right = directions & 0x02;
            if (left != right) {
                const auto selected = left ? Pattern::stripes : Pattern::border;
                if (pattern_ != selected) draw(selected);
            }
            const auto buttons = bus_.read(bus_.context, 0x4807);
            write(0x4003, (buttons & 1) ? 12 : 0);
        }
        write(0x8000, 0); // Service the board watchdog every frame.
        return Machine::clocks_per_frame;
    }

private:
    enum class Pattern { checks, stripes, border };

    void write(std::uint16_t address, std::uint8_t value) {
        bus_.write(bus_.context, address, value);
    }

    void draw(Pattern pattern) {
        constexpr int side = 16;
        for (int y = 0; y < side; ++y) {
            for (int x = 0; x < side; ++x) {
                std::uint8_t tile = 0;
                switch (pattern) {
                case Pattern::checks:
                    tile = 1 + ((x / 2 + y / 2) % 2);
                    break;
                case Pattern::stripes:
                    tile = (x / 2) % 2 ? 2 : 0;
                    break;
                case Pattern::border:
                    tile = (x < 2 || y < 2 || x >= side - 2 || y >= side - 2) ? 1 : 0;
                    break;
                }
                write((y + 6) * 32 + (x + 8), tile);
            }
        }
        pattern_ = pattern;
    }

    Bus bus_;
    Pattern pattern_ = Pattern::checks;
    bool initialized_ = false;
};

class IdleProcessor final : public Processor {
public:
    void reset(std::uint64_t) override {}
    void set_irq(std::uint64_t, bool) override {}
    unsigned step(std::uint64_t) override { return Machine::clocks_per_frame; }
};

void write_little_endian(std::ostream& out, std::uint32_t value, unsigned bytes) {
    for (unsigned i = 0; i < bytes; ++i) {
        out.put(static_cast<char>(value & 0xff));
        value >>= 8;
    }
}

void write_wave_header(std::ostream& out) {
    constexpr unsigned data_size = frames * Machine::samples_per_frame * 2;
    out.write("RIFF", 4);
    write_little_endian(out, 36 + data_size, 4);
    out.write("WAVEfmt ", 8);
    write_little_endian(out, 16, 4); // PCM chunk size.
    write_little_endian(out, 1, 2);  // PCM format.
    write_little_endian(out, 1, 2);  // Mono.
    write_little_endian(out, Machine::sample_rate, 4);
    write_little_endian(out, Machine::sample_rate * 2, 4);
    write_little_endian(out, 2, 2);  // Bytes per sample.
    write_little_endian(out, 16, 2); // Bits per sample.
    out.write("data", 4);
    write_little_endian(out, data_size, 4);
}

} // namespace

std::unique_ptr<Processor> make_media_processor(Processor::Bus bus) {
    return std::make_unique<MediaProcessor>(bus);
}

std::unique_ptr<Processor> make_interactive_processor(Processor::Bus bus) {
    return std::make_unique<InteractiveProcessor>(bus);
}

std::unique_ptr<Processor> make_idle_processor(Processor::Bus) {
    return std::make_unique<IdleProcessor>();
}

void render_media(Machine& machine, const std::filesystem::path& image,
                  const std::filesystem::path& audio) {
    std::ofstream wave(audio, std::ios::binary);
    if (!wave) throw std::runtime_error("Could not open audio output: " + audio.string());
    write_wave_header(wave);
    for (unsigned frame = 0; frame < frames; ++frame) {
        machine.advance_frame({});
        for (auto sample : machine.audio()) {
            write_little_endian(wave, static_cast<std::uint16_t>(sample), 2);
        }
    }
    wave.close();
    if (!wave) throw std::runtime_error("Could not write audio: " + audio.string());

    std::ofstream picture(image, std::ios::binary);
    if (!picture) throw std::runtime_error("Could not open image output: " + image.string());
    picture << "P6\n" << Video::width << ' ' << Video::height << "\n255\n";
    for (const auto pixel : machine.frame()) {
        const char rgb[]{static_cast<char>(pixel >> 16), static_cast<char>(pixel >> 8),
                         static_cast<char>(pixel)};
        picture.write(rgb, sizeof(rgb));
    }
    picture.close();
    if (!picture) throw std::runtime_error("Could not write image: " + image.string());
}

} // namespace mappy::diagnostic
