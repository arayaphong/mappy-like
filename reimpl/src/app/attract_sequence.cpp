#include "app/attract_sequence.hpp"

#include "core/arcade_constants.hpp"
#include "scenes/boot_self_test_scene.hpp"
#include "scenes/demo_play_scene.hpp"
#include "scenes/howto_scene.hpp"
#include "scenes/sprite_test_scene.hpp"
#include "scenes/starring_scene.hpp"
#include "scenes/title_scene.hpp"
#include "scenes/top5_scene.hpp"

#include <algorithm>
#include <memory>
#include <string>
#include <vector>

namespace mappy {

bool build_attract_sequence(const std::filesystem::path& assets_dir,
                            SceneSequence& sequence,
                            std::string& error) {
    auto sprite_test = std::make_unique<SpriteTestScene>();
    if (!sprite_test->load(assets_dir / "data" / "boot_sprite_test.tsv", error)) {
        error += " (run `python3 tools/asset-rip.py` first)";
        return false;
    }

    sequence.add_scene(std::move(sprite_test));
    sequence.add_scene(std::make_unique<BootSelfTestScene>());
    sequence.add_scene(std::make_unique<TitleScene>());
    sequence.add_scene(std::make_unique<StarringScene>());
    sequence.add_scene(std::make_unique<HowtoScene>());

    auto demo_play = std::make_unique<DemoPlayScene>();
    if (!demo_play->load(assets_dir / "data" / "demo_play_inputs.tsv", error)) {
        error += " (run `python3 tools/asset-rip.py` first)";
        return false;
    }
    sequence.add_scene(std::move(demo_play));
    sequence.add_scene(std::make_unique<Top5Scene>());
    return true;
}

void seek_attract_frame(SceneSequence& sequence, int start_frame) {
    sequence.reset();
    const int skip_frames = std::max(0, start_frame - kMasterStartFrame);
    for (int i = 0; i < skip_frames; ++i) {
        sequence.advance(kVBlankSec);
    }
    std::vector<std::string> skipped_sfx;
    sequence.drain_sfx(skipped_sfx);
}

}  // namespace mappy
