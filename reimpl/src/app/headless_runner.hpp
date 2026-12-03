#ifndef MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP
#define MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP

#include "app/cli_options.hpp"
#include "app/game_session.hpp"

namespace mappy {

// Render `opt.headless_frames` using SDL software surface and stream MPNF v2 trace to stdout.
int run_headless(const CliOptions& opt, GameSession& session);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_HEADLESS_RUNNER_HPP
