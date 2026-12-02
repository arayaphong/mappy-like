#ifndef MAPPY_REIMPL_CORE_ARCADE_CONSTANTS_HPP
#define MAPPY_REIMPL_CORE_ARCADE_CONSTANTS_HPP

#include "core/draw_commands.hpp"

#include <cstdint>

namespace mappy {

// Upright portrait reference resolution and tile character grid.
constexpr int kRefPortraitW = 224;
constexpr int kRefPortraitH = 288;
constexpr int kRawRasterW = 288;
constexpr int kRawRasterH = 224;
constexpr double kRefW = 224.0;
constexpr double kRefH = 288.0;
constexpr double kGridCols = 28.0;
constexpr double kGridRows = 36.0;

// MAME arcade timing & master `idle` scenario synchronization.
constexpr uint64_t kClocksPerFrame = 25344;
constexpr double kVBlankSec = 0.0165;  // 25,344 / 1,536,000 s
constexpr double kTimeEpsilon = 1e-9;
constexpr int kMasterStartFrame = 410;  // master `idle` frame corresponding to reimpl frame 0

// Neutral arcade scroll register ($1389 = $FF = -1 px = -1/8 cell on center rows 2..33).
constexpr double kNeutralStageScrollCells = -0.125;

namespace colors {

constexpr RgbColor kGreen{0x00, 0xFF, 0x00};     // group 0  (0xFF00FF00)
constexpr RgbColor kBlue{0x21, 0x68, 0xFF};      // group 1  (0xFF2168FF)
constexpr RgbColor kYellow{0xDE, 0xDE, 0x00};    // group 2  (0xFFDEDE00)
constexpr RgbColor kRed{0xDE, 0x00, 0x00};       // group 3  (0xFFDE0000)
constexpr RgbColor kIceWhite{0xDE, 0xDE, 0xFF};  // group 7  (0xFFDEDEFF)
constexpr RgbColor kCream{0xFF, 0xDE, 0xAE};     // group 9  (0xFFFFDEAE)
constexpr RgbColor kOrange{0xDE, 0x97, 0x00};    // group 11 (0xFFDE9700)
constexpr RgbColor kPink{0xFF, 0x97, 0xFF};      // group 12 (0xFFFF97FF)

}  // namespace colors

}  // namespace mappy

#endif  // MAPPY_REIMPL_CORE_ARCADE_CONSTANTS_HPP
