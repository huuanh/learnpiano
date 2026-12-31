#include "MayCore.h"
#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <map>
#include <set>
#include <vector>

bool mpDecode(int status, int a, int v, MPEvent *out) {
    if (!out || unsigned(a) > 127 || unsigned(v) > 127)
        return false;
    switch (status & 240) {
    case 128:
    case 144:
        *out = {0, a, (status & 240) == 128 ? 0 : v, status & 15};
        return true;
    case 176:
        if (a == 64) {
            *out = {0, -1, v, 0};
            return true;
        }
        if (a == 120 || a == 123) {
            *out = {0, -2, a, 0};
            return true;
        }
    }
    return false;
}
int mpPair(const MPEvent *events, int count, bool printed, MPNote *notes) {
    if (count > 0 && (!events || !notes))
        return -1;
    std::array<MPEvent, 128> down{};
    int size = 0;
    auto close = [&](int k, double t) {
        auto &e = down[k];
        if (!e.value)
            return;
        MPNote n{};
        n.start = e.time;
        n.end = std::max(e.time + .015, t);
        n.key = k;
        n.velocity = e.value;
        n.lane = e.lane;
        n.printed = printed ? (e.lane == 2 ? 1 : 2) : 0;
        n.preset = -1;
        notes[size++] = n;
        e = {};
    };
    for (int i = 0; i < count; i++) {
        auto e = events[i];
        if (!std::isfinite(e.time) || e.time < 0)
            return -1;
        if (e.key == -1)
            continue;
        if (e.key < 21 || e.key > 108 || unsigned(e.value) > 127)
            return -1;
        close(e.key, e.time);
        if (e.value)
            down[e.key] = e;
    }
    if (count <= 0)
        return 0;
    for (int k = 21; k <= 108; k++)
        close(k, events[count - 1].time + .3);
    std::stable_sort(notes, notes + size, [](auto a, auto b) {
        return a.start == b.start ? a.key < b.key : a.start < b.start;
    });
    return size;
}

namespace {
using Row = std::vector<int>;
using Rows = std::vector<Row>;
constexpr double inf = std::numeric_limits<double>::infinity();
bool joins(const MPNote *notes, int count, int i, int first) {
    auto &hit = notes[i], &prev = notes[i - 1];
    double width = hit.start - notes[first].start;
    if (width > .105)
        return false;
    for (int j = first; j < i; j++)
        if (notes[j].key == hit.key)
            return false;
    double gap = hit.start - prev.start, overlap = prev.end - hit.start;
    if (gap >= .022) {
        if (overlap <= .008 || overlap < gap * .65)
            return false;
        for (int j = first; j < i; j++)
            if (notes[j].end - hit.start < gap * .4)
                return false;
        // A regular succession of connected attacks is a run even with overlap.
        for (int j : {i - 2, i + 1})
            if (j >= 0 && j < count) {
                auto &other = notes[j], &near = j < i ? prev : hit;
                double interval = std::abs(other.start - near.start);
                if (interval >= gap * .65 && interval <= gap * 1.5 &&
                    std::abs(other.key - near.key) <= 5 && std::abs(prev.key - hit.key) <= 5 &&
                    std::min(hit.end - hit.start, prev.end - prev.start) < gap * 2.6)
                    return false;
            }
    }
    if (width <= .065)
        return true;
    if (i - first < 2 && std::abs(hit.key - prev.key) < 7)
        return false;
    for (int j = first; j <= i; j++)
        if (notes[j].end - hit.start < .10)
            return false;
    return true;
}
Row lanes(const MPNote *notes, int count) {
    std::set<int> tracks;
    for (int i = 0; i < count; i++)
        tracks.insert(notes[i].lane / 16);
    std::map<int, Row> pools;
    auto lane = [&](int i) { return notes[i].lane / (tracks.size() == 2 ? 16 : 1); };
    for (int i = 0; i < count; i++)
        pools[lane(i)].push_back(notes[i].key);
    Row side(count);
    if (pools.size() != 2)
        return side;
    auto median = [](Row &values) {
        std::sort(values.begin(), values.end());
        return values[values.size() / 2];
    };
    auto a = pools.begin(), b = std::next(a);
    int x = median(a->second), y = median(b->second);
    if (std::abs(x - y) < 5)
        return side;
    for (int i = 0; i < count; i++)
        side[i] = (lane(i) == a->first) == (x < y) ? 1 : 2;
    return side;
}
struct Slice {
    int size = 0, lo = 128, hi = -1;
    double time = inf, end = 0;
    void add(const MPNote &n) {
        size++;
        lo = std::min(lo, n.key);
        hi = std::max(hi, n.key);
        time = std::min(time, n.start);
        end = std::max(end, n.end);
    }
    double center() const { return (lo + hi) * .5; }
    double position(bool left) const {
        if (!size)
            return 0;
        auto bias = left ? center() - 54 : 66 - center();
        return std::max(0., bias) * .105 + std::max(0, hi - lo - 9) * .45 +
               std::max(0, hi - lo - 12) * 6 + std::max(0, size - 5) * 30;
    }
    double move(const Slice &last) const {
        if (!size || !last.size)
            return 0;
        double d = std::abs(center() - last.center()), gap = std::max(0., time - last.time);
        int stretch = std::max(0, std::max(hi, last.hi) - std::min(lo, last.lo) - 12);
        return (d * .14 + std::max(0., d - 5) * .48) / (1 + gap * .75) +
               (time + .065 < last.end ? stretch * 2.5 + std::max(0, size + last.size - 5) * 4 : 0);
    }
};
struct Path {
    double cost = 0;
    Slice left, right;
    int parent = 0, split = 0;
};
template <class T> void rank(std::vector<T> &v) {
    std::stable_sort(v.begin(), v.end(), [](const T &a, const T &b) { return a.cost < b.cost; });
}
// Dynamic programming over hand splits. Keep one predecessor per candidate,
// including a non-contiguous split when tracks or manual overrides cross.
void assignHands(MPNote *notes, int count, const Rows &rows) {
    auto channels = lanes(notes, count);
    std::vector<std::vector<Path>> paths;
    Rows alternatives;
    const std::vector<Path> initial(1);
    for (auto &row : rows) {
        int n = int(row.size());
        Row preferred, explicitSides;
        for (int k : row) {
            auto &hit = notes[k];
            int hint = hit.printed ? hit.printed : channels[k];
            preferred.push_back(hint);
            explicitSides.push_back(hit.forced ? hit.forced : hint ? hint : (hit.key < 60 ? 1 : 2));
        }
        std::vector<Path> next;
        auto choice = [&](int split) {
            Slice l, r;
            int penalty = 0;
            for (int i = 0; i < n; i++) {
                int side = split < 0 ? explicitSides[i] : (i < split ? 1 : 2);
                auto &hit = notes[row[i]];
                if (hit.forced && hit.forced != side)
                    return;
                (side == 1 ? l : r).add(hit);
                if (preferred[i] && preferred[i] != side)
                    penalty += hit.printed ? 14 : 7;
            }
            double base = l.position(true) + r.position(false);
            if (l.size && r.size) {
                int gap = r.lo - l.hi;
                base += 2.7 - std::clamp(gap - 4, 0, 12) * .43;
                if (gap <= 2)
                    base++;
            }
            base += penalty;
            Path best;
            best.cost = inf;
            auto &previous = paths.empty() ? initial : paths.back();
            for (int j = 0; j < int(previous.size()); j++) {
                auto &old = previous[j];
                double cost = old.cost + base;
                cost += l.move(old.left);
                cost += r.move(old.right);
                if (!paths.empty()) {
                    int a = old.split;
                    auto &prior = rows[paths.size() - 1];
                    if (a >= 0 && split >= 0 && a != split && n > 1 && row.size() == prior.size() &&
                        notes[row[0]].start - notes[prior[0]].start < 3 &&
                        std::equal(
                            row.begin(), row.end(), prior.begin(),
                            [&](int x, int y) { return std::abs(notes[x].key - notes[y].key) <= 9; }))
                        cost += 3;
                    if ((a == 0 && split == n) || (a == int(prior.size()) && split == 0)) {
                        auto &last = a == 0 ? old.right : old.left;
                        auto &now = split == 0 ? r : l;
                        double jump = std::abs(last.center() - now.center());
                        cost += std::max(0., 4.6 - jump * .47) / std::max(1., now.time - last.time);
                    }
                }
                if (cost < best.cost)
                    best = {cost, l.size ? l : old.left, r.size ? r : old.right, j, split};
            }
            next.push_back(best);
        };
        for (int split = 0; split <= n; split++)
            choice(split);
        if (next.empty() || (std::find(preferred.begin(), preferred.end(), 0) == preferred.end() &&
                             !std::is_sorted(explicitSides.begin(), explicitSides.end())))
            choice(-1);
        alternatives.push_back(std::move(explicitSides));
        rank(next);
        paths.push_back(std::move(next));
    }
    int j = 0;
    for (int g = int(rows.size()) - 1; g >= 0; g--) {
        auto &row = rows[g];
        auto &state = paths[g][j];
        auto bounds = std::minmax_element(row.begin(), row.end());
        bool staggered = notes[*bounds.second].start - notes[*bounds.first].start > .065;
        bool close = paths[g].size() > 1 && paths[g][1].cost - paths[g][0].cost < .75;
        for (int i = 0; i < int(row.size()); i++) {
            int k = row[i];
            auto &hit = notes[k];
            hit.hand = state.split < 0 ? alternatives[g][i] : (i < state.split ? 1 : 2);
            hit.review = !hit.forced && ((hit.printed && hit.printed != hit.hand) || staggered ||
                                         state.split < 0 || (close && !channels[k]));
        }
        j = state.parent;
    }
}

double center(int key) {
    constexpr double offsets[] = {0, .5, 1, 1.5, 2, 3, 3.5, 4, 4.5, 5, 5.5, 6};
    return key / 12 * 7 + offsets[key % 12];
}
bool black(int key) {
    return std::floor(center(key)) != center(key);
}
double localCost(const Row &row, const Row &fs, const MPNote *notes) {
    double cost = 0;
    for (int i = 0; i < int(row.size()); i++) {
        int f = fs[i], key = notes[row[i]].key;
        if (black(key))
            cost += f == 1 ? 1.45 : f == 5 ? 1.05 : 0;
        if (!i)
            continue;
        double d = std::abs(center(key) - center(notes[row[i - 1]].key));
        int df = std::abs(f - fs[i - 1]);
        double limit = df + ((f == 1 || fs[i - 1] == 1) ? 2.2 : .85);
        cost += std::abs(d - df) * .72 + std::max(0., d - limit) * 5;
    }
    int span = notes[row.back()].key - notes[row.front()].key;
    if (span >= 7) {
        if (std::find(fs.begin(), fs.end(), 1) == fs.end())
            cost += 2.7;
        if (std::find(fs.begin(), fs.end(), 5) == fs.end())
            cost += 2.2;
    }
    if (row.size() == 3 && span == 7 && fs[1] != 3)
        cost++;
    return cost;
}
double transition(const Row &a, const Row &b, const Row &fa, const Row &fb, const MPNote *notes,
                  int side) {
    double dt = notes[b[0]].start - notes[a[0]].start;
    if (dt > 3.2 &&
        std::all_of(a.begin(), a.end(), [&](int k) { return notes[k].end <= notes[b[0]].start; }))
        return 0;
    double total = 0;
    for (int j = 0; j < int(b.size()); j++) {
        auto &hit = notes[b[j]];
        int f = fb[j];
        double cheapest = inf;
        for (int k = 0; k < int(a.size()); k++) {
            auto &prev = notes[a[k]];
            int old = fa[k];
            double distance = (center(hit.key) - center(prev.key)) * (side == 2 ? 1 : -1);
            double delta = f - old, d = std::abs(distance), cost = std::abs(distance - delta) * .68;
            if (hit.key == prev.key)
                cost = f == old ? 0 : .95;
            else if (d > 0) {
                if (d >= 4 && std::abs(delta) < 4 && dt < .8)
                    cost += .32;
                if (old == f)
                    cost += d < 3 ? 4.6 : 1.5;
                if (distance * delta < 0) {
                    bool swap = distance > 0 ? f == 1 : old == 1;
                    int upper = std::max(f, old);
                    cost = swap && d <= 2.5 ? (upper == 3   ? 1.5
                                               : upper == 4 ? 1.95
                                                            : 3.2)
                                            : 4.8 + d * .25;
                }
                if (old == f) {
                    if (prev.end > hit.start + .04)
                        total += 45;
                    else if (a.size() > 1 && b.size() == 1 && d <= 2 && hit.start - prev.end < .10)
                        total += 3;
                }
            }
            cheapest = std::min(cheapest, cost);
        }
        total += cheapest / std::max(1., dt * 1.2);
    }
    return total;
}
struct Position {
    Row fingers;
    double cost;
    int prev = 0;
    std::array<int, 6> held{{-1, -1, -1, -1, -1, -1}};
};
void fingers(MPNote *notes, const Rows &rows, int side) {
    Rows indices;
    std::vector<std::vector<Position>> path;
    auto finish = [&]() {
        int j = 0;
        for (int i = int(path.size()) - 1; i >= 0; i--) {
            auto &state = path[i][j];
            for (int k = 0; k < int(indices[i].size()); k++) {
                auto &hit = notes[indices[i][k]];
                hit.finger = hit.preset == 0 ? 0 : state.fingers[k];
            }
            j = state.prev;
        }
        indices.clear();
        path.clear();
    };
    Row ordered;
    for (auto &group : rows) {
        Row row;
        for (int k : group)
            if (notes[k].hand == side) {
                row.push_back(k);
                ordered.push_back(k);
            }
        if (row.empty())
            continue;
        std::vector<Position> options;
        if (row.size() <= 5 && notes[row.back()].key - notes[row.front()].key <= 12)
            for (int mask = 1; mask < 32; mask++) {
                Row fs;
                for (int bit = 0; bit < 5; bit++)
                    if (mask & (1 << bit))
                        fs.push_back(bit + 1);
                if (fs.size() != row.size())
                    continue;
                if (side == 1)
                    std::reverse(fs.begin(), fs.end());
                if (!std::equal(row.begin(), row.end(), fs.begin(), [&](int i, int f) {
                        return notes[i].preset <= 0 || notes[i].preset == f;
                    }))
                    continue;
                double local = localCost(row, fs, notes);
                if (row.size() == 1) {
                    constexpr double bias[] = {0, .055, .025, 0, .065, .085};
                    local += bias[fs[0]];
                    if (indices.empty() && !black(notes[row[0]].key) && fs[0] != 1 && fs[0] != 5)
                        local += .25;
                }
                Position best{fs, local};
                if (!path.empty()) {
                    auto &previous = indices.back();
                    best.cost = inf;
                    for (int i = 0; i < int(path.back().size()); i++) {
                        auto &p = path.back()[i];
                        double candidate =
                            p.cost + local + transition(previous, row, p.fingers, fs, notes, side);
                        if (row.size() == 1 && previous.size() == 1 && indices.size() >= 2) {
                            auto &prior = indices[indices.size() - 2];
                            if (prior.size() == 1 && notes[prior[0]].key == notes[row[0]].key &&
                                notes[previous[0]].key != notes[row[0]].key &&
                                notes[row[0]].start - notes[prior[0]].start < 1.6 &&
                                path[path.size() - 2][p.prev].fingers[0] != fs[0])
                                candidate += 1.8;
                        }
                        if (candidate >= best.cost)
                            continue;
                        for (int k = 0; k < int(fs.size()); k++) {
                            int held = p.held[fs[k]];
                            auto &hit = notes[row[k]];
                            if (held >= 0 && notes[held].end > hit.start + .04 &&
                                notes[held].key != hit.key)
                                candidate += 55;
                        }
                        if (candidate < best.cost) {
                            best.cost = candidate;
                            best.prev = i;
                        }
                    }
                    best.held = path.back()[best.prev].held;
                }
                for (int i = 0; i < int(fs.size()); i++)
                    best.held[fs[i]] = row[i];
                options.push_back(std::move(best));
            }
        if (options.empty()) {
            finish();
            for (int k : row) {
                notes[k].review = 1;
                notes[k].finger = std::max(0, notes[k].preset);
            }
        } else {
            rank(options);
            path.push_back(std::move(options));
            indices.push_back(std::move(row));
        }
    }
    finish();
    // A finger cannot hold two different pitches at once. Respect manual edits.
    std::sort(ordered.begin(), ordered.end());
    std::array<int, 6> holds{{-1, -1, -1, -1, -1, -1}};
    for (int i : ordered) {
        auto &hit = notes[i];
        int f = hit.finger;
        if (f <= 0 || f > 5)
            continue;
        int old = holds[f];
        if (old >= 0 && notes[old].key != hit.key && notes[old].end > hit.start + .04) {
            hit.review = 1;
            if (hit.preset < 0) {
                hit.finger = 0;
                continue;
            }
            notes[old].review = 1;
            if (notes[old].preset < 0)
                notes[old].finger = 0;
        }
        holds[f] = i;
    }
}
} // namespace
void mpCluster(MPNote *notes, int count) {
    int first = 0, group = 0;
    for (int i = 0; i < count; i++) {
        if (i && !joins(notes, count, i, first)) {
            first = i;
            group++;
        }
        notes[i].group = group;
    }
}
void mpAnalyze(MPNote *notes, int count) {
    if (count <= 0)
        return;
    for (int i = 0; i < count; i++)
        if (unsigned(notes[i].key) > 127)
            return;
    mpCluster(notes, count);
    Rows rows(notes[count - 1].group + 1);
    for (int i = 0; i < count; i++)
        rows[notes[i].group].push_back(i);
    for (auto &row : rows)
        std::sort(row.begin(), row.end(), [&](int a, int b) { return notes[a].key < notes[b].key; });
    assignHands(notes, count, rows);
    fingers(notes, rows, 1);
    fingers(notes, rows, 2);
}
