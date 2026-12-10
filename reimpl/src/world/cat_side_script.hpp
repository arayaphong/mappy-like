#ifndef MAPPY_REIMPL_WORLD_CAT_SIDE_SCRIPT_HPP
#define MAPPY_REIMPL_WORLD_CAT_SIDE_SCRIPT_HPP

#include <filesystem>
#include <string>

namespace mappy::cat_side_script {

// Side choices for the Meowkies that pick a side at random (every slot but the first, the chaser)
// when they stand with no direction or leave a trampoline: loaded from `--cat-choices <path>` and used in order, one list
// per slot. Each line is "<slot> L" or "<slot> R"; '#' starts a comment. Without a script, or once a
// slot's list is used up, the world's own random generator picks. Tests use it to hold the cats'
// decisions fixed so their movement can be compared frame by frame.
bool load(const std::filesystem::path& path, std::string& error);

// Pops the next scripted side for a slot: -1 left, +1 right. False when none is left.
bool pop(int slot, int& side);

// A line "<slot> L|R @<step>" holds the side a cat takes when it decides on that step, counted
// from power-on (tests copy the chaser's sides from a recording this way: it reads the lever of
// the step it decides on, which here comes a step later). False when the step has none.
bool at_step(int slot, int& side);

// Counts the steps for `at_step`; the game session calls it once per step, before the step.
void advance_step();

}  // namespace mappy::cat_side_script

#endif  // MAPPY_REIMPL_WORLD_CAT_SIDE_SCRIPT_HPP
