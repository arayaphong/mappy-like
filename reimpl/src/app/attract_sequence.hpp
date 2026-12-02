#ifndef MAPPY_REIMPL_APP_ATTRACT_SEQUENCE_HPP
#define MAPPY_REIMPL_APP_ATTRACT_SEQUENCE_HPP

#include "core/scene.hpp"

#include <filesystem>
#include <string>

namespace mappy {

// Build the full arcade attract-mode scene sequence (starting at master `idle` frame 410).
bool build_attract_sequence(const std::filesystem::path& assets_dir,
                            SceneSequence& sequence,
                            std::string& error);

// Reset `sequence` and advance silently to `start_frame` (in master `idle` frames >= 410).
void seek_attract_frame(SceneSequence& sequence, int start_frame);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_ATTRACT_SEQUENCE_HPP
