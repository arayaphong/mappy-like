#include "world/trampoline.hpp"

#include "core/constants.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace mappy {

namespace {
constexpr std::array<double, 11> kDipWave = {
    0.0, 1.0 / 3.0, 2.0 / 3.0, 1.0, 2.0 / 3.0, 1.0 / 3.0,
    0.0, -1.0 / 3.0, -2.0 / 3.0, -1.0 / 3.0, 0.0,
};
}  // namespace

Trampoline::Trampoline(double wx, double uy, double width)
    : wx_(wx), uy_(uy), width_(width) {}

void Trampoline::increment_bounce() {
    if (bounce_count_ < 4) {
        ++bounce_count_;
    }
    drawn_count_ = bounce_count_;
}

void Trampoline::reset_round() {
    frame_ = 0;
    bouncer_ = 0;
    shape_frame_ = 0;
    const int drawn = drawn_count_;
    reset_bounce();
    // The count is cleared now; the green picture is drawn with the next step.
    repaint_pending_ = true;
    drawn_count_ = drawn;
}

void Trampoline::reset_bounce() {
    bounce_count_ = 0;
    drawn_count_ = 0;
}

int Trampoline::frame_after_task() const {
    if (bouncer_ == 0) {
        return frame_;
    }
    return frame_ >= 10 ? 0 : frame_ + 1;
}

bool Trampoline::capture_shown() {
    bool claimed = false;
    if (claim_pending_) {
        claim_pending_ = false;
        claimed = bouncer_ == 0;
        claim(false);
    }
    if (repaint_pending_) {
        repaint_pending_ = false;
        drawn_count_ = bounce_count_;
    }
    return claimed;
}

void Trampoline::claim(bool mappy) {
    if (!mappy && bouncer_ != 0) {
        return;
    }
    bouncer_ = mappy ? kBouncerMappy : kBouncerCat;
    frame_ = 1;
}

void Trampoline::break_under_mappy() {
    bouncer_ = kBouncerMappy;
    frame_ = 11;
}

bool Trampoline::task_step() {
    if (bouncer_ == 0) {
        return false;
    }
    const bool sound = frame_ == 3;
    shape_frame_ = frame_;
    if (frame_ >= 10) {
        if (bouncer_ == kBouncerMappy) {
            increment_bounce();
        }
        frame_ = 0;
        bouncer_ = 0;
    } else {
        ++frame_;
    }
    return sound;
}

void TrampolineDipPath::begin(const Trampoline& tr, bool early) {
    const int trampoline_frame = early ? tr.frame_after_task() : tr.frame();
    // The jump table by frame: 0 1 2 3 4 5 6 7 8 9 10 11.
    static constexpr std::array<At, 12> kPath = {
        At::Odd, At::Sink3, At::Sink3, At::Claim, At::Sink2, At::Sink1,
        At::Sink1, At::Rise, At::Late1, At::Late1, At::Odd, At::Odd,
    };
    at_ = kPath[static_cast<std::size_t>(std::clamp(trampoline_frame, 0, 11))];
}

TrampolineDipPath::Step TrampolineDipPath::step(Trampoline& tr, bool mappy, double uy, bool early) {
    const int frame = early ? tr.frame_after_task() : tr.frame();
    Step out;
    double whole = std::floor(uy + 1e-9);
    const double frac = uy - whole;
    for (;;) {
        switch (at_) {
            case At::Odd:  // the dip starts on an odd height
                whole = static_cast<double>(static_cast<int>(whole) | 1);
                at_ = At::OddCheck;
                out.uy = whole + frac;
                return out;
            case At::OddCheck:  // somebody took the trampoline meanwhile: join that bounce
                if (frame != 0) {
                    at_ = At::Sink3;
                    continue;
                }
                whole += 2.0;
                at_ = At::OddClaimCheck;
                out.uy = whole + frac;
                return out;
            case At::OddClaimCheck:
                at_ = (frame != 0) ? At::Sink2 : At::Claim;
                continue;
            case At::Claim:
                if (!mappy && tr.bouncer() == 0 && tr.bounce_count() >= 4) {
                    out.fell_through = true;
                    out.uy = whole + frac;
                    return out;
                }
                if (early) {
                    tr.claim_next_step();
                } else {
                    tr.claim(mappy);
                }
                at_ = At::Sink2;
                continue;
            case At::Sink3:
            case At::Sink2:
            case At::Sink1:
                whole += 2.0;
                if (mappy) {
                    tr.hold_for_mappy();
                }
                at_ = (at_ == At::Sink3) ? At::Sink2 : (at_ == At::Sink2) ? At::Sink1 : At::Rise;
                out.uy = whole + frac;
                return out;
            case At::Rise:
                if (mappy) {
                    tr.hold_for_mappy();
                }
                out.ended = true;
                out.uy = whole + frac;
                return out;
            case At::Late1:
            case At::Late2:
                whole += 2.0;
                at_ = (at_ == At::Late1) ? At::Late2 : At::Claim;
                out.uy = whole + frac;
                return out;
        }
    }
}

RgbColor Trampoline::current_color() const {
    switch (drawn_count_) {
        case 0:  return colors::kGreen;
        case 1:  return colors::kBlue;
        case 2:  return colors::kYellow;
        default: return colors::kRed;
    }
}

void Trampoline::emit_draw(FrameDrawList& out, const Camera& cam) const {
    // Drawn even off screen (clipped there), so the lists before and after a step match up.
    const double sx = cam.world_to_screen_x(wx_);
    TrampolineDrawCmd cmd;
    cmd.rel_x = sx / kRefW;
    cmd.rel_y = Camera::to_rel_y(uy_);
    cmd.rel_w = width_ / kRefW;
    cmd.torn = drawn_count_ >= 4;  // states.yaml draw rule trampoline.dip: torn shape, still red
    // The shape of the frame last drawn (states.yaml trampoline.dip: the shape table).
    cmd.torn = cmd.torn || shape_frame_ == 11;
    cmd.dip = cmd.torn ? 0.0 : kDipWave[static_cast<std::size_t>(std::clamp(shape_frame_, 0, 10))];
    cmd.color = current_color();
    out.bg_trampolines.push_back(cmd);
}

}  // namespace mappy
