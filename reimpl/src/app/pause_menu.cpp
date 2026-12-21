#include "app/pause_menu.hpp"

#include "core/constants.hpp"
#include "core/hud.hpp"

#include <array>

namespace mappy {

namespace {

constexpr int kItemCount = 3;
constexpr double kPlayfieldTopY = 16.0;
constexpr double kPlayfieldHeight = 256.0;

constexpr double kBoxX = 40.0;
constexpr double kBoxY = 84.0;
constexpr double kBoxW = 144.0;
constexpr double kBoxH = 120.0;

constexpr int kHeaderCol = 8;
constexpr int kHeaderRow = 13;
constexpr int kItemCol = 11;
constexpr int kFirstItemRow = 16;
constexpr int kItemRowStride = 3;
constexpr double kCursorX = 68.0;

constexpr RgbaColor kBackdropColor{0, 0, 0, 150};
constexpr RgbaColor kBoxFillColor{0, 0, 0, 232};
constexpr RgbaColor kOuterBorderColor{colors::kBlue.r, colors::kBlue.g, colors::kBlue.b, 255};
constexpr RgbaColor kInnerBorderColor{colors::kCyan.r, colors::kCyan.g, colors::kCyan.b, 255};

constexpr std::array<const char*, kItemCount> kItemLabels = {
    "RESUME",
    "END GAME",
    "QUIT",
};

void push_border_rects(std::vector<RectDrawCmd>& dst,
                       double x,
                       double y,
                       double w,
                       double h,
                       RgbaColor color) {
    dst.push_back(RectDrawCmd{x / kRefW, y / kRefH, w / kRefW, 1.0 / kRefH, color});
    dst.push_back(RectDrawCmd{x / kRefW, (y + h - 1.0) / kRefH, w / kRefW, 1.0 / kRefH, color});
    dst.push_back(RectDrawCmd{x / kRefW, y / kRefH, 1.0 / kRefW, h / kRefH, color});
    dst.push_back(RectDrawCmd{(x + w - 1.0) / kRefW, y / kRefH, 1.0 / kRefW, h / kRefH, color});
}

}  // namespace

void PauseMenu::open() {
    open_ = true;
    selected_ = PauseItem::Resume;
}

void PauseMenu::close() {
    open_ = false;
}

PauseAction PauseMenu::handle_input(const PauseMenuInput& in) {
    if (!open_) {
        return PauseAction::None;
    }
    if (in.cancel_pressed) {
        close();
        return PauseAction::Resume;
    }
    if (in.confirm_pressed) {
        const PauseItem chosen = selected_;
        close();
        switch (chosen) {
            case PauseItem::Resume:
                return PauseAction::Resume;
            case PauseItem::EndGame:
                return PauseAction::EndGame;
            case PauseItem::Quit:
                return PauseAction::Quit;
        }
    }
    if (in.up_pressed && !in.down_pressed) {
        selected_ = static_cast<PauseItem>((selected_index() + kItemCount - 1) % kItemCount);
    } else if (in.down_pressed && !in.up_pressed) {
        selected_ = static_cast<PauseItem>((selected_index() + 1) % kItemCount);
    }
    return PauseAction::None;
}

void PauseMenu::append_draw_commands(FrameDrawList& out) const {
    if (!open_) {
        return;
    }
    out.overlay_rects.push_back(RectDrawCmd{
        0.0,
        kPlayfieldTopY / kRefH,
        1.0,
        kPlayfieldHeight / kRefH,
        kBackdropColor,
    });
    out.overlay_rects.push_back(RectDrawCmd{
        kBoxX / kRefW,
        kBoxY / kRefH,
        kBoxW / kRefW,
        kBoxH / kRefH,
        kBoxFillColor,
    });
    push_border_rects(out.overlay_rects, kBoxX, kBoxY, kBoxW, kBoxH, kOuterBorderColor);
    push_border_rects(out.overlay_rects, kBoxX + 2.0, kBoxY + 2.0, kBoxW - 4.0, kBoxH - 4.0, kInnerBorderColor);

    put_grid_text(out.overlay_texts, kHeaderCol, kHeaderRow, colors::kRed,
                  "\xE2\x94\x80\xE2\x94\x80 PAUSED \xE2\x94\x80\xE2\x94\x80");
    for (int i = 0; i < kItemCount; ++i) {
        const int row = kFirstItemRow + i * kItemRowStride;
        const RgbColor color = (i == selected_index()) ? colors::kYellow : colors::kIceWhite;
        put_grid_text(out.overlay_texts, kItemCol, row, color, kItemLabels[static_cast<std::size_t>(i)]);
    }

    ImageDrawCmd cursor;
    cursor.image = "ui/life_badge";
    cursor.rel_x = kCursorX / kRefW;
    cursor.rel_y = (static_cast<double>(kFirstItemRow + selected_index() * kItemRowStride) * 8.0 - 4.0) / kRefH;
    out.overlay_images.push_back(std::move(cursor));
}

}  // namespace mappy
