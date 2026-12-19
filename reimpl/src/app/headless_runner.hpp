#ifndef MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP
#define MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP

#include "app/cli_options.hpp"
#include "app/game_session.hpp"

namespace mappy {

// Run `opt.headless_frames` simulation steps offscreen and emit JSONL state telemetry.
int run_headless(const CliOptions& opt, GameSession& session);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP
