#ifndef MAPPY_REIMPL_CORE_CONSTANTS_HPP
#define MAPPY_REIMPL_CORE_CONSTANTS_HPP

#include "core/draw_commands.hpp"

namespace mappy {

// Upright portrait reference dimensions and logical character grid.
constexpr int kRefPortraitW = 224;
constexpr int kRefPortraitH = 288;
constexpr double kRefW = 224.0;
constexpr double kRefH = 288.0;
constexpr double kGridCols = 28.0;
constexpr double kGridRows = 36.0;

// Fixed simulation step duration (~60.606 Hz) and comparison epsilon.
constexpr double kSimStepSec = 0.0165;
constexpr double kTimeEpsilon = 1e-9;

// Horizontal alignment offset (-1 px = -1/8 cell) for stage text relative to the grid.
constexpr double kStageTextOffsetCells = -0.125;

namespace colors {

constexpr RgbColor kGreen{0x00, 0xFF, 0x00};
constexpr RgbColor kBlue{0x21, 0x68, 0xFF};
constexpr RgbColor kYellow{0xDE, 0xDE, 0x00};
constexpr RgbColor kRed{0xDE, 0x00, 0x00};
constexpr RgbColor kIceWhite{0xDE, 0xDE, 0xFF};
constexpr RgbColor kCream{0xFF, 0xDE, 0xAE};
constexpr RgbColor kOrange{0xDE, 0x97, 0x00};
constexpr RgbColor kPink{0xFF, 0x97, 0xFF};
constexpr RgbColor kCyan{0x00, 0xDE, 0xFF};

}  // namespace colors

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_CONSTANTS_HPP
