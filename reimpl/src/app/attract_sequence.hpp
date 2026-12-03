#ifndef MAPPY_REIMPL_APP_ATTRACT_SEQUENCE_HPP
#define MAPPY_REIMPL_APP_ATTRACT_SEQUENCE_HPP

#include "core/scene.hpp"

#include <filesystem>
#include <string>

namespace mappy {

// Build the full attract-mode scene sequence.
bool build_attract_sequence(const std::filesystem::path& assets_dir,
                            SceneSequence& sequence,
                            std::string& error);

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_ATTRACT_SEQUENCE_HPP
