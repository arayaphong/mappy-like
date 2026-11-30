#include "legacy/desktop.hpp"
#include "diagnostic_media.hpp"

#include <filesystem>
#include <iostream>
#include <stdexcept>
#include <string_view>

namespace {

bool same_file(const std::filesystem::path& a, const std::filesystem::path& b) {
    namespace fs = std::filesystem;
    return fs::weakly_canonical(fs::absolute(a)) == fs::weakly_canonical(fs::absolute(b)) ||
           (fs::exists(a) && fs::exists(b) && fs::equivalent(a, b));
}

void usage(std::ostream& out) {
    out << "Usage: native-board-diagnostic ASSETS FRAME.ppm TONE.wav\n"
        << "       native-board-diagnostic --interactive ASSETS [--mute]\n"
        << "Controls: Left/Right selects a pattern, Space plays the tone, Esc exits.\n";
}

} // namespace

int main(int argc, char** argv) {
    try {
        if (argc == 2 && std::string_view(argv[1]) == "--help") {
            usage(std::cout);
            return 0;
        }
        if (argc >= 2 && std::string_view(argv[1]) == "--interactive") {
            const bool mute = argc == 4 && std::string_view(argv[3]) == "--mute";
            if (argc != 3 && !mute) {
                usage(std::cerr);
                return 2;
            }
            const auto assets = mappy::Assets::load(argv[2]);
            mappy::Machine machine(assets, {}, mappy::diagnostic::make_interactive_processor,
                                   mappy::diagnostic::make_idle_processor);
            mappy::run_desktop(machine,
                {"Native Board Diagnostic | Left/Right: pattern | Space: tone",
                 "Native Board Diagnostic", "Diagnostic tone", 2, mute});
            return 0;
        }
        if (argc != 4) {
            usage(std::cerr);
            return 2;
        }
        const std::filesystem::path input = argv[1], image = argv[2], audio = argv[3];
        if (same_file(input, image) || same_file(input, audio) || same_file(image, audio)) {
            throw std::invalid_argument("Assets, image and audio must have separate paths");
        }
        const auto assets = mappy::Assets::load(input);
        mappy::Machine machine(assets, {}, mappy::diagnostic::make_media_processor,
                               mappy::diagnostic::make_idle_processor);
        mappy::diagnostic::render_media(machine, image, audio);
        std::cout << "Wrote diagnostic image and PCM tone.\n";
    } catch (const std::exception& error) {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
