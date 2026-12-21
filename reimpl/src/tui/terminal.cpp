#include "tui/terminal.hpp"

#include <poll.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <csignal>
#include <cstdint>
#include <cstring>
#include <string>

namespace mappy {

namespace {

volatile sig_atomic_t g_terminate_flag = 0;
volatile sig_atomic_t g_resize_flag = 0;

void handle_terminate_signal(int) {
    g_terminate_flag = 1;
}

void handle_resize_signal(int) {
    g_resize_flag = 1;
}

bool write_all(int fd, const char* data, std::size_t len) {
    std::size_t written = 0;
    while (written < len) {
        const ssize_t n = ::write(fd, data + written, len - written);
        if (n > 0) {
            written += static_cast<std::size_t>(n);
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else {
            return false;
        }
    }
    return true;
}

bool write_all(int fd, std::string_view text) {
    return write_all(fd, text.data(), text.size());
}

bool is_thai_combining_mark(uint32_t cp) {
    return cp == 0x0E31u ||
           (cp >= 0x0E34u && cp <= 0x0E3Au) ||
           (cp >= 0x0E47u && cp <= 0x0E4Eu);
}

bool is_combining_codepoint(uint32_t cp) {
    return is_thai_combining_mark(cp) ||
           (cp >= 0x0300u && cp <= 0x036Fu) ||
           (cp >= 0xFE00u && cp <= 0xFE0Fu);
}

std::size_t decode_utf8_codepoint(std::string_view text, std::size_t pos, uint32_t& cp) {
    const uint8_t b0 = static_cast<uint8_t>(text[pos]);
    if (b0 < 0x80u) {
        cp = b0;
        return 1;
    }
    if ((b0 & 0xE0u) == 0xC0u && pos + 1 < text.size()) {
        const uint8_t b1 = static_cast<uint8_t>(text[pos + 1]);
        if ((b1 & 0xC0u) == 0x80u) {
            cp = (static_cast<uint32_t>(b0 & 0x1Fu) << 6) | static_cast<uint32_t>(b1 & 0x3Fu);
            return 2;
        }
    }
    if ((b0 & 0xF0u) == 0xE0u && pos + 2 < text.size()) {
        const uint8_t b1 = static_cast<uint8_t>(text[pos + 1]);
        const uint8_t b2 = static_cast<uint8_t>(text[pos + 2]);
        if ((b1 & 0xC0u) == 0x80u && (b2 & 0xC0u) == 0x80u) {
            cp = (static_cast<uint32_t>(b0 & 0x0Fu) << 12) |
                 (static_cast<uint32_t>(b1 & 0x3Fu) << 6) |
                 static_cast<uint32_t>(b2 & 0x3Fu);
            return 3;
        }
    }
    if ((b0 & 0xF8u) == 0xF0u && pos + 3 < text.size()) {
        const uint8_t b1 = static_cast<uint8_t>(text[pos + 1]);
        const uint8_t b2 = static_cast<uint8_t>(text[pos + 2]);
        const uint8_t b3 = static_cast<uint8_t>(text[pos + 3]);
        if ((b1 & 0xC0u) == 0x80u && (b2 & 0xC0u) == 0x80u && (b3 & 0xC0u) == 0x80u) {
            cp = (static_cast<uint32_t>(b0 & 0x07u) << 18) |
                 (static_cast<uint32_t>(b1 & 0x3Fu) << 12) |
                 (static_cast<uint32_t>(b2 & 0x3Fu) << 6) |
                 static_cast<uint32_t>(b3 & 0x3Fu);
            return 4;
        }
    }
    cp = 0xFFFDu;
    return 1;
}

std::size_t skip_ansi_csi(std::string_view text, std::size_t pos) {
    if (pos + 1 >= text.size() || text[pos] != '\x1b' || text[pos + 1] != '[') {
        return 0;
    }
    std::size_t i = pos + 2;
    while (i < text.size()) {
        const uint8_t ch = static_cast<uint8_t>(text[i]);
        ++i;
        if (ch >= 0x40u && ch <= 0x7Eu) {
            break;
        }
    }
    return i - pos;
}

}  // namespace

TuiKeyEvent decode_ansi_input_bytes(std::string_view bytes) {
    if (bytes.empty()) {
        return TuiKeyEvent{};
    }
    const char b0 = bytes[0];
    if (b0 == '\r' || b0 == '\n') {
        return TuiKeyEvent{TuiKeyKind::Enter, '\0'};
    }
    if (b0 == '\t') {
        return TuiKeyEvent{TuiKeyKind::Tab, '\0'};
    }
    if (b0 == 0x18) {
        return TuiKeyEvent{TuiKeyKind::Cancel, '\0'};
    }
    if (b0 == 0x7f || b0 == 0x08) {
        return TuiKeyEvent{TuiKeyKind::Backspace, '\0'};
    }
    if (b0 == '\x1b') {
        if (bytes.size() == 1) {
            return TuiKeyEvent{TuiKeyKind::Escape, '\0'};
        }
        if (bytes.size() >= 3 && (bytes[1] == '[' || bytes[1] == 'O')) {
            const char code = bytes[2];
            if (code == 'A') return TuiKeyEvent{TuiKeyKind::Up, '\0'};
            if (code == 'B') return TuiKeyEvent{TuiKeyKind::Down, '\0'};
            if (code == 'C') return TuiKeyEvent{TuiKeyKind::Right, '\0'};
            if (code == 'D') return TuiKeyEvent{TuiKeyKind::Left, '\0'};
            if (bytes[1] == '[' && code == '3' && bytes.size() >= 4 && bytes[3] == '~') {
                return TuiKeyEvent{TuiKeyKind::Delete, '\0'};
            }
        }
        return TuiKeyEvent{TuiKeyKind::Escape, '\0'};
    }
    const uint8_t u0 = static_cast<uint8_t>(b0);
    if (u0 >= 0x20u && u0 <= 0x7Eu) {
        return TuiKeyEvent{TuiKeyKind::Char, b0};
    }
    return TuiKeyEvent{};
}

int utf8_display_width(std::string_view text) {
    int width = 0;
    std::size_t i = 0;
    while (i < text.size()) {
        if (text[i] == '\x1b') {
            const std::size_t skip = skip_ansi_csi(text, i);
            if (skip > 0) {
                i += skip;
                continue;
            }
        }
        uint32_t cp = 0;
        const std::size_t step = decode_utf8_codepoint(text, i, cp);
        i += step;
        if (cp < 0x20u || cp == 0x7Fu) {
            continue;
        }
        if (is_combining_codepoint(cp)) {
            continue;
        }
        width += 1;
    }
    return width;
}

std::string truncate_utf8_cols(std::string_view text, int max_cols) {
    if (max_cols <= 0) {
        return "";
    }
    std::string out;
    out.reserve(text.size());
    int width = 0;
    std::size_t i = 0;
    while (i < text.size()) {
        if (text[i] == '\x1b') {
            const std::size_t skip = skip_ansi_csi(text, i);
            if (skip > 0) {
                out.append(text.data() + i, skip);
                i += skip;
                continue;
            }
        }
        uint32_t cp = 0;
        const std::size_t step = decode_utf8_codepoint(text, i, cp);
        const bool zero_w = (cp < 0x20u || cp == 0x7Fu || is_combining_codepoint(cp));
        if (!zero_w && width + 1 > max_cols) {
            break;
        }
        out.append(text.data() + i, step);
        if (!zero_w) {
            width += 1;
        }
        i += step;
    }
    return out;
}

std::string pad_utf8_right(std::string_view text, int target_cols) {
    std::string out = truncate_utf8_cols(text, target_cols);
    const int width = utf8_display_width(out);
    if (width < target_cols) {
        out.append(static_cast<std::size_t>(target_cols - width), ' ');
    }
    return out;
}

TerminalSession::TerminalSession() {
    static_assert(sizeof(termios) <= sizeof(saved_termios_blob_), "termios blob buffer too small");
}

TerminalSession::~TerminalSession() {
    leave();
}

bool TerminalSession::is_interactive_tty() {
    return ::isatty(STDIN_FILENO) != 0 && ::isatty(STDOUT_FILENO) != 0;
}

bool TerminalSession::enter(std::string& error) {
    if (active_) {
        return true;
    }
    if (!is_interactive_tty()) {
        error = "stdin/stdout is not an interactive terminal";
        return false;
    }

    termios orig{};
    if (::tcgetattr(STDIN_FILENO, &orig) != 0) {
        error = std::string("tcgetattr failed: ") + std::strerror(errno);
        return false;
    }
    std::memcpy(saved_termios_blob_, &orig, sizeof(orig));
    saved_termios_valid_ = true;

    termios raw = orig;
    raw.c_lflag &= ~static_cast<tcflag_t>(ICANON | ECHO);
    raw.c_iflag &= ~static_cast<tcflag_t>(IXON | ICRNL);
    raw.c_cc[VMIN] = 0;
    raw.c_cc[VTIME] = 0;
    if (::tcsetattr(STDIN_FILENO, TCSANOW, &raw) != 0) {
        error = std::string("tcsetattr failed: ") + std::strerror(errno);
        saved_termios_valid_ = false;
        return false;
    }

    g_terminate_flag = 0;
    g_resize_flag = 0;

    struct sigaction sa_term{};
    sa_term.sa_handler = handle_terminate_signal;
    sigemptyset(&sa_term.sa_mask);
    sa_term.sa_flags = 0;
    ::sigaction(SIGINT, &sa_term, nullptr);
    ::sigaction(SIGTERM, &sa_term, nullptr);

    struct sigaction sa_winch{};
    sa_winch.sa_handler = handle_resize_signal;
    sigemptyset(&sa_winch.sa_mask);
    sa_winch.sa_flags = 0;
    ::sigaction(SIGWINCH, &sa_winch, nullptr);

    active_ = true;
    (void)write_all(STDOUT_FILENO, "\x1b[?1049h\x1b[?25l\x1b[2J\x1b[H");
    return true;
}

void TerminalSession::leave() {
    if (active_) {
        (void)write_all(STDOUT_FILENO, "\x1b[0m\x1b[?25h\x1b[?1049l");
        active_ = false;
    }
    if (saved_termios_valid_) {
        termios orig{};
        std::memcpy(&orig, saved_termios_blob_, sizeof(orig));
        ::tcsetattr(STDIN_FILENO, TCSANOW, &orig);
        saved_termios_valid_ = false;
    }
}

TerminalSize TerminalSession::size() const {
    TerminalSize sz;
    winsize ws{};
    if (::ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0) {
        if (ws.ws_col > 0) sz.cols = ws.ws_col;
        if (ws.ws_row > 0) sz.rows = ws.ws_row;
    }
    return sz;
}

bool TerminalSession::consume_resize_flag() {
    if (g_resize_flag != 0) {
        g_resize_flag = 0;
        return true;
    }
    return false;
}

bool TerminalSession::terminate_requested() const {
    return g_terminate_flag != 0;
}

TuiKeyEvent TerminalSession::poll_key(int timeout_ms) {
    pollfd pfd{};
    pfd.fd = STDIN_FILENO;
    pfd.events = POLLIN;
    const int rc = ::poll(&pfd, 1, timeout_ms);
    if (rc <= 0 || (pfd.revents & POLLIN) == 0) {
        return TuiKeyEvent{};
    }

    char buf[16]{};
    const ssize_t n = ::read(STDIN_FILENO, buf, sizeof(buf));
    if (n <= 0) {
        return TuiKeyEvent{};
    }

    std::size_t total = static_cast<std::size_t>(n);
    if (total == 1 && buf[0] == '\x1b') {
        // Brief follow-up wait to distinguish standalone Escape from CSI/SS3 sequences.
        pollfd esc_pfd{};
        esc_pfd.fd = STDIN_FILENO;
        esc_pfd.events = POLLIN;
        if (::poll(&esc_pfd, 1, 15) > 0 && (esc_pfd.revents & POLLIN) != 0) {
            const ssize_t more = ::read(STDIN_FILENO, buf + total, sizeof(buf) - total);
            if (more > 0) {
                total += static_cast<std::size_t>(more);
            }
        }
    }
    return decode_ansi_input_bytes(std::string_view(buf, total));
}

void TerminalSession::present(const std::string& screen_text) {
    if (!active_) {
        return;
    }
    std::string out;
    out.reserve(screen_text.size() + 256);
    out.append("\x1b[H");

    std::size_t start = 0;
    while (start <= screen_text.size()) {
        const std::size_t nl = screen_text.find('\n', start);
        if (nl == std::string::npos) {
            out.append(screen_text.data() + start, screen_text.size() - start);
            out.append("\x1b[K");
            break;
        }
        out.append(screen_text.data() + start, nl - start);
        out.append("\x1b[K\r\n");
        start = nl + 1;
    }
    out.append("\x1b[J");
    (void)write_all(STDOUT_FILENO, out);
}

}  // namespace mappy
