#ifndef MAPPY_REIMPL_CORE_INPUT_HPP
#define MAPPY_REIMPL_CORE_INPUT_HPP

namespace mappy {

// Unified player/controller input passed into MansionWorld::step().
// Shared by scripted scenes (HowtoScene), recorded demo playback (DemoPlayScene),
// and live keyboard controls (PlayScene).
struct PlayerInput {
    int move_x = 0;           // -1 = left, 0 = idle, +1 = right
    bool action_door = false; // edge/press to open/toggle nearby closed door
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_INPUT_HPP
