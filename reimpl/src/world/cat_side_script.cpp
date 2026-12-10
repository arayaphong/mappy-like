#include "world/cat_side_script.hpp"

#include <array>
#include <cstdint>
#include <deque>
#include <map>
#include <utility>
#include <fstream>
#include <sstream>

namespace mappy::cat_side_script {
namespace {

constexpr int kMaxSlots = 16;
std::array<std::deque<int>, kMaxSlots> g_sides;
std::map<std::pair<int, int64_t>, int> g_step_sides;
int64_t g_step = -1;

}  // namespace

bool load(const std::filesystem::path& path, std::string& error) {
    for (auto& q : g_sides) {
        q.clear();
    }
    g_step_sides.clear();
    g_step = -1;
    if (path.empty()) {
        return true;
    }
    std::ifstream in(path);
    if (!in) {
        error = "cannot open cat choices file: " + path.string();
        return false;
    }
    std::string line;
    int line_no = 0;
    while (std::getline(in, line)) {
        ++line_no;
        const std::size_t hash = line.find('#');
        if (hash != std::string::npos) {
            line.resize(hash);
        }
        std::istringstream ls(line);
        int slot = -1;
        std::string side;
        if (!(ls >> slot)) {
            continue;  // blank or comment line
        }
        std::string at;
        const bool has_side = static_cast<bool>(ls >> side);
        const bool has_at = static_cast<bool>(ls >> at);
        int64_t step = -1;
        if (has_at) {
            try {
                step = (at.size() > 1 && at[0] == '@') ? std::stoll(at.substr(1)) : -1;
            } catch (...) {
                step = -1;
            }
        }
        if (!has_side || slot < 0 || slot >= kMaxSlots || (side != "L" && side != "R") || (has_at && step < 0)) {
            error = "bad cat choice at " + path.string() + ":" + std::to_string(line_no) +
                    " (expected \"<slot, 0 to 15> L|R [@step]\")";
            return false;
        }
        const int dir = (side == "L") ? -1 : 1;
        if (has_at) {
            g_step_sides[{slot, step}] = dir;
        } else {
            g_sides[static_cast<std::size_t>(slot)].push_back(dir);
        }
    }
    return true;
}

bool pop(int slot, int& side) {
    if (slot < 0 || slot >= kMaxSlots) {
        return false;
    }
    auto& q = g_sides[static_cast<std::size_t>(slot)];
    if (q.empty()) {
        return false;
    }
    side = q.front();
    q.pop_front();
    return true;
}

bool at_step(int slot, int& side) {
    const auto it = g_step_sides.find({slot, g_step});
    if (it == g_step_sides.end()) {
        return false;
    }
    side = it->second;
    return true;
}

void advance_step() {
    ++g_step;
}

}  // namespace mappy::cat_side_script
