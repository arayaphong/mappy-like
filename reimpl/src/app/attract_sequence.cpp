#include "app/attract_sequence.hpp"

#include "scenes/boot_self_test_scene.hpp"
#include "scenes/demo_script.hpp"
#include "scenes/howto_scene.hpp"
#include "scenes/play_scene.hpp"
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

    // The demo is a game on round 1 played by recorded actor decisions.
    DemoScript script;
    if (!script.load(assets_dir / "data" / "demo_play_inputs.tsv", error)) {
        error += " (run `python3 tools/asset-rip.py` first)";
        return false;
    }
    DemoCatScript cat_script;
    if (!cat_script.load(assets_dir / "data" / "demo_cat_decisions.tsv", error)) {
        error += " (record it with `tools/cat-choices.py --demo-trace`)";
        return false;
    }
    auto demo_play = std::make_unique<PlayScene>();
    demo_play->start_demo(script, cat_script);
    sequence.add_scene(std::move(demo_play));
    auto top5 = std::make_unique<Top5Scene>();
    top5->set_after_demo(true);
    sequence.add_scene(std::move(top5));
    return true;
}

}  // namespace mappy
