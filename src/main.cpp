#include "machine.hpp"

#include <X11/XKBlib.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/keysym.h>
#include <dlfcn.h>

#include <algorithm>
#include <bit>
#include <charconv>
#include <chrono>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <memory>
#include <stdexcept>
#include <string_view>
#include <thread>

namespace {

using mappy::InputState;
using mappy::Machine;
using mappy::Video;
namespace fs = std::filesystem;

constexpr int screen_width = Video::height;
constexpr int screen_height = Video::width;
constexpr auto frame_period = std::chrono::nanoseconds(Machine::frame_nanoseconds);

std::uint32_t screen_pixel(const Video::Frame& frame, int x, int y) {
    return frame[(Video::height - 1 - x) * Video::width + y];
}

struct Options {
    fs::path assets;
    fs::path screenshot;
    unsigned headless_frames = 0;
    unsigned scale = 3;
    bool mute = false;
};

void usage(std::ostream& out) {
    out << "Usage: mappy [--assets FILE] [--scale 1-4] [--mute]\n"
        << "       mappy --headless FRAMES [--snapshot FRAME.ppm] [--assets FILE]\n"
        << "Controls: 5/6 insert coin, 1/2 start, left/right move, Space opens door.\n"
        << "          A/D/W for player two, F1 service credit, F2 service switch, F3 reset, Esc quit.\n";
}

unsigned positive_number(std::string_view text, unsigned limit) {
    unsigned result = 0;
    const auto [end, error] = std::from_chars(text.data(), text.data() + text.size(), result);
    if (error != std::errc{} || end != text.data() + text.size() || result == 0 || result > limit) {
        throw std::runtime_error("Invalid number: " + std::string(text));
    }
    return result;
}

Options parse_options(int argc, char** argv) {
    Options options;
    for (int i = 1; i < argc; ++i) {
        const std::string_view argument(argv[i]);
        const auto value = [&]() -> std::string_view {
            if (++i == argc) throw std::runtime_error("Missing value for " + std::string(argument));
            return argv[i];
        };
        if (argument == "--assets") {
            options.assets = value();
        } else if (argument == "--headless") {
            options.headless_frames = positive_number(value(), 1'000'000);
        } else if (argument == "--snapshot") {
            options.screenshot = value();
        } else if (argument == "--scale") {
            options.scale = positive_number(value(), 4);
        } else if (argument == "--mute") {
            options.mute = true;
        } else if (argument == "--help" || argument == "-h") {
            usage(std::cout);
            std::exit(0);
        } else {
            throw std::runtime_error("Unknown option: " + std::string(argument));
        }
    }
    if (!options.screenshot.empty() && !options.headless_frames) {
        throw std::runtime_error("--snapshot requires --headless FRAMES");
    }
    if (options.assets.empty()) {
        options.assets = fs::read_symlink("/proc/self/exe").parent_path() / "mappy.assets";
    }
    return options;
}

// Small PulseAudio simple client. The stable public ABI lets the player run
// with sound on PulseAudio/PipeWire desktops, or silently without the library.
enum class PulseFormat : int { s16_le = 3, s16_be = 4 };
enum class PulseDirection : int { playback = 1 };
struct PulseStream;
struct PulseChannelMap;
struct PulseSampleSpec {
    PulseFormat format;
    std::uint32_t rate;
    std::uint8_t channels;
};
struct PulseBufferAttr {
    std::uint32_t maxlength, tlength, prebuf, minreq, fragsize;
};

class Audio {
public:
    explicit Audio(bool mute) {
        if (mute) return;
        library_ = dlopen("libpulse-simple.so.0", RTLD_NOW | RTLD_LOCAL);
        if (library_) {
            auto open = symbol<Open>("pa_simple_new");
            write_ = symbol<decltype(write_)>("pa_simple_write");
            close_ = symbol<decltype(close_)>("pa_simple_free");
            constexpr auto format = std::endian::native == std::endian::little
                ? PulseFormat::s16_le : PulseFormat::s16_be;
            const PulseSampleSpec specification{format, Machine::sample_rate, 1};
            constexpr auto automatic = static_cast<std::uint32_t>(-1);
            constexpr std::uint32_t frame_bytes = Machine::samples_per_frame * sizeof(std::int16_t);
            const PulseBufferAttr latency{automatic, 4 * frame_bytes, 2 * frame_bytes,
                                          frame_bytes, automatic};
            if (open && write_ && close_) {
                stream_ = open(nullptr, "Mappy", PulseDirection::playback, nullptr,
                               "Game audio", &specification, nullptr, &latency, nullptr);
            }
        }
        if (!stream_) std::cerr << "Audio server unavailable. Playing muted.\n";
    }

    ~Audio() {
        if (stream_) close_(stream_);
        if (library_) dlclose(library_);
    }

    Audio(const Audio&) = delete;
    Audio& operator=(const Audio&) = delete;

    void play(std::span<const std::int16_t> samples) {
        if (stream_ && write_(stream_, samples.data(), samples.size_bytes(), nullptr) != 0) {
            std::cerr << "Audio connection lost. Playing muted.\n";
            close_(stream_);
            stream_ = nullptr;
        }
    }

private:
    template<typename T> T symbol(const char* name) const {
        return reinterpret_cast<T>(dlsym(library_, name));
    }

    using Open = PulseStream* (*)(const char*, const char*, PulseDirection, const char*,
                                  const char*, const PulseSampleSpec*, const PulseChannelMap*,
                                  const PulseBufferAttr*, int*);
    void* library_ = nullptr;
    PulseStream* stream_ = nullptr;
    int (*write_)(PulseStream*, const void*, std::size_t, int*) = nullptr;
    void (*close_)(PulseStream*) = nullptr;
};

struct CloseDisplay {
    void operator()(Display* display) const { XCloseDisplay(display); }
};
struct DestroyImage {
    void operator()(XImage* image) const { XDestroyImage(image); }
};

class PlayerWindow {
public:
    explicit PlayerWindow(int scale) : display_(XOpenDisplay(nullptr)), scale_(scale) {
        if (!display_) throw std::runtime_error("Could not open an X11 display");
        const int screen = DefaultScreen(display_.get());
        auto* visual = DefaultVisual(display_.get(), screen);
        const int width = screen_width * scale_;
        const int height = screen_height * scale_;
        image_.reset(XCreateImage(display_.get(), visual, DefaultDepth(display_.get(), screen),
                                  ZPixmap, 0, nullptr, width, height, 32, 0));
        if (!image_) throw std::runtime_error("Could not create the display buffer");
        image_->data = static_cast<char*>(std::calloc(height, image_->bytes_per_line));
        if (!image_->data) throw std::bad_alloc();
        native_rgb_ = image_->bits_per_pixel == 32 && image_->red_mask == 0xff0000 &&
            image_->green_mask == 0xff00 && image_->blue_mask == 0xff &&
            (image_->byte_order == LSBFirst) == (std::endian::native == std::endian::little);

        window_ = XCreateSimpleWindow(display_.get(), RootWindow(display_.get(), screen),
                                      0, 0, width, height, 0, 0, BlackPixel(display_.get(), screen));
        gc_ = DefaultGC(display_.get(), screen);
        auto close_atom = XInternAtom(display_.get(), "WM_DELETE_WINDOW", False);
        close_atom_ = close_atom;
        XSetWMProtocols(display_.get(), window_, &close_atom, 1);
        XStoreName(display_.get(), window_, "Mappy");
        XSizeHints size{};
        size.flags = PMinSize | PMaxSize;
        size.min_width = size.max_width = width;
        size.min_height = size.max_height = height;
        XSetWMNormalHints(display_.get(), window_, &size);
        XSelectInput(display_.get(), window_, KeyPressMask | KeyReleaseMask | FocusChangeMask);
        XkbSetDetectableAutoRepeat(display_.get(), True, nullptr);
        XMapRaised(display_.get(), window_);
    }

    bool poll(InputState& input, Machine& machine) {
        while (XPending(display_.get())) {
            XEvent event;
            XNextEvent(display_.get(), &event);
            if (event.type == ClientMessage && static_cast<Atom>(event.xclient.data.l[0]) == close_atom_) {
                return false;
            }
            if (event.type == FocusOut) {
                input = InputState{.service_mode = input.service_mode};
                service_key_ = false;
            }
            if (event.type != KeyPress && event.type != KeyRelease) continue;
            const auto key = XLookupKeysym(&event.xkey, 0);
            const bool down = event.type == KeyPress;
            switch (key) {
            case XK_Escape: if (down) return false; break;
            case XK_Left: input.left = down; break;
            case XK_Right: input.right = down; break;
            case XK_space: input.action = down; break;
            case XK_1: input.start1 = down; break;
            case XK_2: input.start2 = down; break;
            case XK_5: input.coin1 = down; break;
            case XK_6: input.coin2 = down; break;
            case XK_a: input.p2_left = down; break;
            case XK_d: input.p2_right = down; break;
            case XK_w: input.p2_action = down; break;
            case XK_F1: input.service = down; break;
            case XK_F2:
                if (down && !service_key_) input.service_mode = !input.service_mode;
                service_key_ = down;
                break;
            case XK_F3: if (down) machine.reset(); break;
            }
        }
        return true;
    }

    void show(const Video::Frame& frame) {
        if (native_rgb_) {
            for (int y = 0; y < screen_height; ++y) {
                char* target = image_->data + y * scale_ * image_->bytes_per_line;
                auto* row = reinterpret_cast<std::uint32_t*>(target);
                for (int x = 0; x < screen_width; ++x) {
                    std::fill_n(row + x * scale_, scale_, screen_pixel(frame, x, y) & 0xffffff);
                }
                for (int i = 1; i < scale_; ++i) {
                    std::copy_n(target, image_->bytes_per_line, target + i * image_->bytes_per_line);
                }
            }
        } else {
            for (int y = 0; y < screen_height; ++y) {
                for (int x = 0; x < screen_width; ++x) {
                    const auto rgb = screen_pixel(frame, x, y);
                    const auto pixel = channel(rgb >> 16, image_->red_mask) |
                        channel(rgb >> 8, image_->green_mask) | channel(rgb, image_->blue_mask);
                    for (int j = 0; j < scale_; ++j) {
                        for (int i = 0; i < scale_; ++i) XPutPixel(image_.get(), x * scale_ + i, y * scale_ + j, pixel);
                    }
                }
            }
        }
        XPutImage(display_.get(), window_, gc_, image_.get(), 0, 0, 0, 0, image_->width, image_->height);
        XFlush(display_.get());
    }

private:
    static unsigned long channel(unsigned rgb, unsigned long mask) {
        if (!mask) return 0;
        const auto shift = std::countr_zero(mask);
        return (((rgb & 255) * (mask >> shift) + 127) / 255) << shift;
    }

    std::unique_ptr<Display, CloseDisplay> display_;
    std::unique_ptr<XImage, DestroyImage> image_;
    ::Window window_{};
    GC gc_{};
    Atom close_atom_{};
    int scale_;
    bool native_rgb_{};
    bool service_key_{};
};

void snapshot(const fs::path& path, const Video::Frame& frame) {
    std::ofstream output(path, std::ios::binary);
    output << "P6\n" << screen_width << ' ' << screen_height << "\n255\n";
    for (int y = 0; y < screen_height; ++y) {
        for (int x = 0; x < screen_width; ++x) {
            const auto pixel = screen_pixel(frame, x, y);
            const char rgb[]{static_cast<char>(pixel >> 16), static_cast<char>(pixel >> 8), static_cast<char>(pixel)};
            output.write(rgb, sizeof(rgb));
        }
    }
    if (!output) throw std::runtime_error("Could not write snapshot: " + path.string());
}

} // namespace

int main(int argc, char** argv) {
    try {
        const auto options = parse_options(argc, argv);
        const auto assets = mappy::Assets::load(options.assets);
        Machine machine(assets);
        InputState input;
        if (options.headless_frames) {
            for (unsigned i = 0; i < options.headless_frames; ++i) machine.advance_frame(input);
            if (!options.screenshot.empty()) snapshot(options.screenshot, machine.frame());
            std::cout << "Completed " << options.headless_frames << " frames.\n";
            return 0;
        }
        PlayerWindow window(options.scale);
        Audio audio(options.mute);
        auto deadline = std::chrono::steady_clock::now();
        while (window.poll(input, machine)) {
            machine.advance_frame(input);
            window.show(machine.frame());
            audio.play(machine.audio());
            deadline += frame_period;
            const auto now = std::chrono::steady_clock::now();
            if (now > deadline + frame_period) deadline = now;
            std::this_thread::sleep_until(deadline);
        }
    } catch (const std::exception& error) {
        std::cerr << "Mappy: " << error.what() << '\n';
        return 1;
    }
}
