#ifndef MAPPY_REIMPL_WORLD_DEMO_CAT_SCRIPT_HPP
#define MAPPY_REIMPL_WORLD_DEMO_CAT_SCRIPT_HPP

#include <cstddef>
#include <deque>
#include <filesystem>
#include <map>
#include <string>
#include <tuple>

namespace mappy {

enum class DemoCatDecision { Floor, Rise, Resume };

class DemoCatScript {
public:
    bool load(const std::filesystem::path& path, std::string& error);
    void reset();
    bool meowky_next_side(int slot, DemoCatDecision decision, int& side);
    bool goro_next_side(DemoCatDecision decision, int& side);
    std::size_t unused_decision_count() const { return decision_count_ - used_count_; }

private:
    using Key = std::tuple<int, int, DemoCatDecision>;
    std::map<Key, std::deque<int>> sides_;
    std::map<Key, std::deque<int>> recorded_sides_;
    std::size_t decision_count_ = 0;
    std::size_t used_count_ = 0;
};

}  // namespace mappy

#endif  // MAPPY_REIMPL_WORLD_DEMO_CAT_SCRIPT_HPP
