#include "world/demo_cat_script.hpp"

#include <fstream>
#include <sstream>

namespace mappy {

bool DemoCatScript::load(const std::filesystem::path& path, std::string& error) {
    sides_.clear();
    decision_count_ = 0;
    used_count_ = 0;
    std::ifstream in(path);
    if (!in) {
        error = "Failed to open demo cat script: " + path.string();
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
        std::istringstream ss(line);
        std::string actor;
        if (!(ss >> actor)) {
            continue;
        }
        int slot = -1;
        std::string decision_name;
        std::string side_name;
        std::string at;
        if (!(ss >> slot >> decision_name >> side_name >> at)) {
            error = "Malformed demo cat script line " + std::to_string(line_no);
            return false;
        }
        const bool meowky = actor == "M";
        const bool goro = actor == "G";
        const bool valid_slot = (meowky && slot >= 0 && slot < 3) || (goro && slot == 0);
        const bool valid_side = side_name == "L" || side_name == "R";
        if ((!meowky && !goro) || !valid_slot || !valid_side || at.size() < 2 || at[0] != '@') {
            error = "Malformed demo cat script line " + std::to_string(line_no);
            return false;
        }
        DemoCatDecision decision;
        if (decision_name == "FLOOR" && meowky) {
            decision = DemoCatDecision::Floor;
        } else if (decision_name == "RISE") {
            decision = DemoCatDecision::Rise;
        } else if (decision_name == "RESUME" && goro) {
            decision = DemoCatDecision::Resume;
        } else {
            error = "Malformed demo cat decision on line " + std::to_string(line_no);
            return false;
        }
        try {
            if (std::stoll(at.substr(1)) < 0) {
                error = "Malformed demo cat step on line " + std::to_string(line_no);
                return false;
            }
        } catch (...) {
            error = "Malformed demo cat step on line " + std::to_string(line_no);
            return false;
        }
        sides_[{goro ? 1 : 0, slot, decision}].push_back((side_name == "L") ? -1 : 1);
        ++decision_count_;
    }
    if (sides_.empty()) {
        error = "No decisions loaded from " + path.string();
        return false;
    }
    recorded_sides_ = sides_;
    return true;
}

void DemoCatScript::reset() {
    sides_ = recorded_sides_;
    used_count_ = 0;
}

bool DemoCatScript::meowky_next_side(int slot, DemoCatDecision decision, int& side) {
    auto it = sides_.find({0, slot, decision});
    if (it == sides_.end() || it->second.empty()) {
        return false;
    }
    side = it->second.front();
    it->second.pop_front();
    ++used_count_;
    return true;
}

bool DemoCatScript::goro_next_side(DemoCatDecision decision, int& side) {
    auto it = sides_.find({1, 0, decision});
    if (it == sides_.end() || it->second.empty()) {
        return false;
    }
    side = it->second.front();
    it->second.pop_front();
    ++used_count_;
    return true;
}

}  // namespace mappy
