#ifndef MAPPY_REIMPL_APP_INPUT_RECORDER_HPP
#define MAPPY_REIMPL_APP_INPUT_RECORDER_HPP

#include "core/control_events.hpp"

#include <cstdint>
#include <filesystem>
#include <fstream>
#include <string>

namespace mappy {

// Writes the switches pressed while playing (`--record-input <path>`) in the format `--input`
// and tests/masters/*.inputs read: "<frame> <button> press|release" per line, the frame being
// the step plus `frame_offset` (the steps the original spends before step 0 here).
class InputRecorder {
public:
    static constexpr uint64_t kDefaultFrameOffset = 410;

    bool open(const std::filesystem::path& path, uint64_t frame_offset, std::string& error);
    bool is_open() const { return out_.is_open(); }
    bool is_recording() const { return out_.is_open() && !stopped_; }

    // Called before each step with the switches as they were and as they are for that step.
    void record_step(uint64_t step, const ControlState& prev, const ControlState& curr);
    // The game was started over (R): what was written is dropped and the count starts again.
    void restart();
    // Something a replay cannot repeat happened (a skipped scene): nothing more is written.
    void stop(uint64_t step, const std::string& why);

private:
    void write_header();

    std::filesystem::path path_;
    std::ofstream out_;
    uint64_t frame_offset_ = kDefaultFrameOffset;
    bool stopped_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_APP_INPUT_RECORDER_HPP
