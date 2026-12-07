#ifndef MAPPY_REIMPL_CORE_INPUT_HPP
#define MAPPY_REIMPL_CORE_INPUT_HPP

namespace mappy {

// Unified player/controller input passed into MansionWorld::step().
// Shared by scripted scenes (HowtoScene) and PlayScene, whose lever comes from the
// keyboard in a game and from the demo script in the attract demo.
struct PlayerInput {
    int move_x = 0;           // -1 = left, 0 = idle, +1 = right
    bool action_door = false; // edge/press to open/toggle nearby closed door
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_INPUT_HPP
