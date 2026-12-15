#include "app/input_recorder.hpp"

#include <iostream>

namespace mappy {

bool InputRecorder::open(const std::filesystem::path& path, uint64_t frame_offset, std::string& error) {
    path_ = path;
    frame_offset_ = frame_offset;
    out_.open(path, std::ios::out | std::ios::trunc);
    if (!out_) {
        error = "cannot write input recording: " + path.string();
        return false;
    }
    stopped_ = false;
    write_header();
    return true;
}

void InputRecorder::write_header() {
    out_ << "# recorded by reimpl/mappy --record-input: frame = step + " << frame_offset_ << "\n";
    out_.flush();
}

void InputRecorder::record_step(uint64_t step, const ControlState& prev, const ControlState& curr) {
    if (!is_recording()) {
        return;
    }
    const uint64_t frame = step + frame_offset_;
    bool wrote = false;
    auto one = [&](bool was, bool now, const char* name) {
        if (was != now) {
            out_ << frame << ' ' << name << (now ? " press" : " release") << "\n";
            wrote = true;
        }
    };
    // Releases first, then presses, when both fall on the same step.
    for (int pass = 0; pass < 2; ++pass) {
        const bool presses = (pass == 1);
        auto pick = [&](bool was, bool now, const char* name) {
            if (now == presses) {
                one(was, now, name);
            }
        };
        pick(prev.coin1, curr.coin1, "coin1");
        pick(prev.coin2, curr.coin2, "coin2");
        pick(prev.service1, curr.service1, "service1");
        pick(prev.start1, curr.start1, "start1");
        pick(prev.start2, curr.start2, "start2");
        pick(prev.p1_left, curr.p1_left, "p1_left");
        pick(prev.p1_right, curr.p1_right, "p1_right");
        pick(prev.p1_button, curr.p1_button, "p1_button");
    }
    if (wrote) {
        out_.flush();
    }
}

void InputRecorder::restart() {
    if (!out_.is_open()) {
        return;
    }
    out_.close();
    out_.open(path_, std::ios::out | std::ios::trunc);
    stopped_ = false;
    write_header();
    std::cerr << "mappy-reimpl: input recording started over: " << path_.string() << "\n";
}

void InputRecorder::stop(uint64_t step, const std::string& why) {
    if (!is_recording()) {
        return;
    }
    out_ << "# recording stopped at frame " << (step + frame_offset_) << ": " << why << "\n";
    out_.flush();
    stopped_ = true;
    std::cerr << "mappy-reimpl: input recording stopped (" << why << "); press R to start over\n";
}

}  // namespace mappy
