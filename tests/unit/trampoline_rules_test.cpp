// Prototype unit tests for the trampoline rules read from the ROM
// (docs/state-unittest-plan.md, phase 0; knowledge/maps/states.yaml trampoline.*).
// Each test sets up the world layer of reimpl/ directly and checks one transition.
#include "core/constants.hpp"
#include "core/input.hpp"
#include "world/door.hpp"
#include "world/mansion_layout.hpp"
#include "world/mappy_actor.hpp"
#include "world/trampoline.hpp"

#include <cstdio>
#include <functional>
#include <string>
#include <vector>

using namespace mappy;

namespace {

int g_failed = 0;
int g_xpassed = 0;

void expect(bool ok, const std::string& what) {
    std::printf("  [%s] %s\n", ok ? "ok" : "FAIL", what.c_str());
    if (!ok) ++g_failed;
}

// A rule reimpl/ is known to break: reported as XFAIL and does not fail the run.
// When reimpl/ is fixed it reports XPASS and fails the run until the mark is removed.
void expect_known_failure(bool ok, const std::string& what, const std::string& why) {
    std::printf("  [%s] %s (%s)\n", ok ? "XPASS" : "XFAIL", what.c_str(), why.c_str());
    if (ok) ++g_xpassed;
}

struct Rig {
    MansionLayout layout = make_round1_layout();
    std::vector<Door> doors;
    std::vector<Trampoline> trampolines;
    MappyActor mappy;
    std::vector<std::string> sfx;

    Rig() {
        for (const TrampolineShaftDef& sh : layout.shafts) trampolines.emplace_back(sh.tramp_wx, sh.tramp_uy, sh.tramp_w);
        mappy.set_speeds(60.0, 120.0);
    }
    void step(int frames, int move_x = 0) {
        for (int i = 0; i < frames; ++i) {
            mappy.update(kSimStepSec, PlayerInput{move_x, false}, layout, doors, trampolines, sfx);
            for (Trampoline& t : trampolines) t.update(kSimStepSec);
        }
    }
    // Walk right off the floor-2 ledge into shaft 1 and fall onto its trampoline.
    int drop_into_shaft1(int max_frames = 600) {
        mappy.spawn(120.0, 176.0, true, 0);
        for (int f = 0; f < max_frames; ++f) {
            step(1, f < 60 ? 1 : 0);
            if (mappy.state() == MappyActor::State::TrampolineDip) return f;
        }
        return -1;
    }
};

// trampoline.bounces n -> n+1: a bounce by Mappy wears the trampoline by one,
// once the 10-frame bounce animation ends (ROM $C68A-$C696).
void test_mappy_bounce_wears() {
    std::puts("trampoline.bounces n -> n+1 (Mappy bounces)");
    Rig rig;
    int land = rig.drop_into_shaft1();
    expect(land >= 0, "Mappy reaches the trampoline of shaft 1");
    rig.step(12);
    expect(rig.trampolines[1].bounce_count() == 1, "bounces is 1 within 12 frames of landing (got " +
                                                    std::to_string(rig.trampolines[1].bounce_count()) + ")");
}

// trampoline.bounces 3 -> 4: Mappy landing on a red trampoline does not bounce;
// the trampoline breaks and Mappy falls through (ROM $E93D-$E945, $EA05-$EA22).
void test_red_trampoline_breaks() {
    std::puts("trampoline.bounces 3 -> 4 (Mappy lands on red)");
    Rig rig;
    for (int i = 0; i < 3; ++i) rig.trampolines[1].increment_bounce();
    int land = rig.drop_into_shaft1();
    expect(land >= 0, "Mappy reaches the trampoline of shaft 1");
    bool rose = false;
    for (int f = 0; f < 30; ++f) {
        rig.step(1);
        if (rig.mappy.state() == MappyActor::State::TrampolineRise) rose = true;
    }
    expect(rig.trampolines[1].is_broken(), "the trampoline is broken (bounces 4)");
    expect_known_failure(!rose, "Mappy does not bounce up off the breaking trampoline",
                         "reimpl/ lets Mappy bounce on red and breaks the trampoline after the rise");
}

// trampoline.bounces n -> n (cat bounces): a cat bouncing does not wear the
// trampoline (ROM $E9B0-$E9CD writes the cat's id, not 1, into +0; $C690 counts only 1).
// Not written yet: needs a CatActor rig.

}  // namespace

int main() {
    test_mappy_bounce_wears();
    test_red_trampoline_breaks();
    const bool bad = g_failed || g_xpassed;
    std::printf("%s (%d failed, %d unexpectedly passed)\n",
                bad ? "FAILED" : "All trampoline rule tests passed", g_failed, g_xpassed);
    return bad ? 1 : 0;
}
