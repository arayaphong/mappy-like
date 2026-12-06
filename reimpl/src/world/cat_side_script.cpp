#include "world/cat_side_script.hpp"

#include <array>
#include <deque>
#include <fstream>
#include <sstream>

namespace mappy::cat_side_script {
namespace {

constexpr int kMaxSlots = 16;
std::array<std::deque<int>, kMaxSlots> g_sides;

}  // namespace

bool load(const std::filesystem::path& path, std::string& error) {
    for (auto& q : g_sides) {
        q.clear();
    }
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
        if (!(ls >> side) || slot < 0 || slot >= kMaxSlots || (side != "L" && side != "R")) {
            error = "bad cat choice at " + path.string() + ":" + std::to_string(line_no) +
                    " (expected \"<slot, 0 to 15> L|R\")";
            return false;
        }
        g_sides[static_cast<std::size_t>(slot)].push_back(side == "L" ? -1 : 1);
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

}  // namespace mappy::cat_side_script
