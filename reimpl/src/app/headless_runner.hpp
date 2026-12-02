#ifndef MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP
#define MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP

#include "app/cli_options.hpp"
#include "core/scene.hpp"

namespace mappy {

// Render `opt.headless_frames` using SDL software surface and stream MPNF v2 trace to stdout.
int run_headless(const CliOptions& opt, SceneSequence& sequence);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP
