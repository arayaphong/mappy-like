#ifndef MAPPY_REIMPL_WORLD_TRAP_FLOOR_HPP
#define MAPPY_REIMPL_WORLD_TRAP_FLOOR_HPP

#include "core/draw_commands.hpp"
#include "world/camera.hpp"
#include "world/mansion_layout.hpp"

namespace mappy {

// A trap floor of rounds 12-14: two floor tiles that blink. Mappy walking over both
// of them and stepping off opens them; the hole stays open 180 steps, then it is
// plain floor for the rest of the round.
class TrapFloor {
public:
    enum class State { Armed, Open, Closed };

    explicit TrapFloor(const TrapFloorDef& def);

    // Mappy's foot column on a floor row: 1 = the right tile, 2 = the left tile, 0 = neither.
    int tile_bit(int foot_col, double floor_uy) const;
    void add_mark(int bit) { marks_ |= bit; }
    int marks() const { return marks_; }
    void clear_marks() { marks_ = 0; }
    void open();
    // The house was drawn again (round start, after a miss): the redraw colour until play steps it.
    void redraw() { blinking_ = false; }
    // One simulation step: the blink count while armed, the hole's count while open.
    void step();
    // An actor walking with its foot in column foot_col on floor_uy is over the open hole.
    bool is_hole_at(int foot_col, double floor_uy) const;

    State state() const { return state_; }
    const char* state_name() const;
    int column() const { return column_; }
    double floor_uy() const { return floor_uy_; }
    int open_steps() const { return open_steps_; }

    void emit_draw(FrameDrawList& out, const Camera& cam) const;

private:
    State state_ = State::Armed;
    int column_ = 0;
    double floor_uy_ = 176.0;
    int marks_ = 0;
    int blink_steps_ = 0;
    int open_steps_ = 0;
    bool fresh_open_ = false;
    bool blinking_ = false;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_TRAP_FLOOR_HPP
