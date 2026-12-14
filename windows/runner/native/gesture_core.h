// Pure input state machines. No Win32 dependency; see windows/native_test.
#ifndef NOTCH_GESTURE_CORE_H_
#define NOTCH_GESTURE_CORE_H_

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <functional>
#include <set>
#include <string>
#include <vector>

namespace notch {

using Ms = int64_t;

struct Tuning {
  int gesture_px = 30;
  int anchor_release_ms = 700;
  int stepped_cooldown_ms = 250;
  int corner_dwell_ms = 350;
  int hover_dwell_ms = 120;
  int caps_long_ms = 1200;
  int edge_px = 2;
  bool gestures = true, chords = true, edges = true, corners = true,
       caps_layer = true;

  void Clamp() {
    const auto c = [](int& v, int lo, int hi) {
      v = std::min(std::max(v, lo), hi);
    };
    c(gesture_px, 10, 200);
    c(anchor_release_ms, 300, 2000);
    c(stepped_cooldown_ms, 100, 1000);
    c(corner_dwell_ms, 150, 2000);
    c(hover_dwell_ms, 40, 1000);
    c(caps_long_ms, 600, 3000);
    c(edge_px, 1, 2);
  }
};

enum class Btn { kLeft, kRight, kMiddle };
enum class Inject { kNone, kRightClick, kRightDown };
enum class Edge { kNone, kLeft, kRight, kTop, kBottom };
enum class Corner { kNone, kTopLeft, kTopRight, kBottomLeft, kBottomRight };

struct Result {
  bool swallow = false;
  Inject inject = Inject::kNone;
  std::string trigger;
};

// Accumulates wheel deltas into whole notches.
struct WheelNotch {
  int acc = 0;
  int Add(int delta) {
    if ((delta > 0) != (acc > 0)) acc = 0;
    acc += delta;
    if (std::abs(acc) < 120) return 0;
    const int dir = acc > 0 ? 1 : -1;
    acc -= dir * 120;
    return dir;
  }
};

// The right button is the anchor: its press is held back until it becomes a
// chord, a gesture, a replayed click, or a native press.
class MouseEngine {
 public:
  Tuning tuning;
  std::function<bool(const std::string&)> is_bound;
  std::function<std::string()> surface;

  bool anchor_pending() const { return state_ == State::kPending; }
  bool anchor_held() const { return state_ != State::kIdle; }

  Result Down(Btn b, int x, int y, Ms now, bool bypass = false) {
    Result r;
    if (b == Btn::kLeft) {
      if (Anchored() && tuning.chords && Fire("rocker:right-left", r)) {
        Consume();
        swallow_left_up_ = r.swallow = true;
        return r;
      }
      left_down_ = true;
      left_x_ = x;
      left_y_ = y;
      left_moved_ = false;
      return r;
    }
    if (b == Btn::kMiddle) {
      if (Anchored() && tuning.chords && Fire("chord:middle", r)) {
        Consume();
        swallow_middle_up_ = r.swallow = true;
      }
      return r;
    }
    if (bypass) return r;
    if (left_down_) {
      if (!left_moved_ && tuning.chords && Fire("rocker:left-right", r)) {
        state_ = State::kConsumed;
        r.swallow = true;
      }
      return r;
    }
    if (!tuning.chords && !tuning.gestures) return r;
    state_ = State::kPending;
    start_ = now;
    seg_x_ = x;
    seg_y_ = y;
    strokes_.clear();
    wheel_.acc = 0;
    r.swallow = true;
    return r;
  }

  Result Up(Btn b, int, int, Ms) {
    Result r;
    if (b == Btn::kLeft) {
      left_down_ = false;
      r.swallow = swallow_left_up_;
      swallow_left_up_ = false;
      return r;
    }
    if (b == Btn::kMiddle) {
      r.swallow = swallow_middle_up_;
      swallow_middle_up_ = false;
      return r;
    }
    const State s = state_;
    state_ = State::kIdle;
    if (s == State::kIdle) return r;
    r.swallow = true;
    if (s == State::kConsumed) return r;
    if (strokes_.empty()) {
      r.inject = Inject::kRightClick;
      return r;
    }
    FireGesture(r);
    return r;
  }

  Result Move(int x, int y, Ms) {
    Result r;
    if (left_down_ && !left_moved_ &&
        (std::abs(x - left_x_) > kDragSlop || std::abs(y - left_y_) > kDragSlop))
      left_moved_ = true;
    if (state_ != State::kPending) return r;
    const int dx = x - seg_x_, dy = y - seg_y_;
    if (std::max(std::abs(dx), std::abs(dy)) < tuning.gesture_px) return r;
    if (!tuning.gestures) {
      state_ = State::kIdle;  // native drag from here on
      r.inject = Inject::kRightDown;
      return r;
    }
    const char dir = std::abs(dx) >= std::abs(dy) ? (dx > 0 ? 'R' : 'L')
                                                  : (dy > 0 ? 'D' : 'U');
    seg_x_ = x;
    seg_y_ = y;
    if ((strokes_.empty() || strokes_.back() != dir) &&
        strokes_.size() < kMaxStrokes)
      strokes_.push_back(dir);
    return r;
  }

  Result Wheel(int delta, int, int, Ms) {
    Result r;
    if (!Anchored() || !tuning.chords) return r;
    const std::string base =
        delta > 0 ? "chord:wheel-up" : "chord:wheel-down";
    const std::string t = Resolve(base);
    if (t.empty()) return r;
    r.swallow = true;
    Consume();
    if (wheel_.Add(delta) != 0) r.trigger = t;
    return r;
  }

  // Releases a still-held anchor to the system once the timeout passes.
  Result Tick(Ms now) {
    Result r;
    if (state_ == State::kPending && strokes_.empty() &&
        now - start_ >= tuning.anchor_release_ms) {
      state_ = State::kIdle;
      r.inject = Inject::kRightDown;
    }
    return r;
  }

  void Reset() {
    state_ = State::kIdle;
    left_down_ = left_moved_ = false;
    swallow_left_up_ = swallow_middle_up_ = false;
    strokes_.clear();
    wheel_.acc = 0;
  }

 private:
  enum class State { kIdle, kPending, kConsumed };
  static constexpr int kDragSlop = 6;
  static constexpr size_t kMaxStrokes = 24;

  bool Anchored() const { return state_ != State::kIdle; }
  void Consume() {
    state_ = State::kConsumed;
    strokes_.clear();
  }

  std::string Resolve(const std::string& base) const {
    if (surface) {
      const std::string s = surface();
      if (!s.empty() && is_bound(base + "@" + s)) return base + "@" + s;
    }
    return is_bound(base) ? base : std::string();
  }

  bool Fire(const std::string& base, Result& r) const {
    r.trigger = Resolve(base);
    return !r.trigger.empty();
  }

  void FireGesture(Result& r) const {
    const int turn = Rotation();
    if (turn != 0) {
      const std::string c =
          turn > 0 ? "gesture:circle-cw" : "gesture:circle-ccw";
      if (is_bound(c)) {
        r.trigger = c;
        return;
      }
    }
    const std::string t = "gesture:" + strokes_;
    if (is_bound(t)) r.trigger = t;
  }

  // +1 clockwise, -1 counter-clockwise, 0 not a circle.
  int Rotation() const {
    if (strokes_.size() < 4) return 0;
    static const std::string kCw = "RDLU";
    int turn = 0;
    for (size_t i = 1; i < strokes_.size(); ++i) {
      const int d = (static_cast<int>(kCw.find(strokes_[i])) -
                     static_cast<int>(kCw.find(strokes_[i - 1])) + 4) %
                    4;
      const int step = d == 1 ? 1 : d == 3 ? -1 : 0;
      if (step == 0 || (turn != 0 && step != turn)) return 0;
      turn = step;
    }
    return turn;
  }

  State state_ = State::kIdle;
  Ms start_ = 0;
  int seg_x_ = 0, seg_y_ = 0;
  std::string strokes_;
  WheelNotch wheel_;
  bool left_down_ = false, left_moved_ = false;
  int left_x_ = 0, left_y_ = 0;
  bool swallow_left_up_ = false, swallow_middle_up_ = false;
};

// Continuous actions never debounce; everything else is stepped.
class ScrollGate {
 public:
  static bool Continuous(const std::string& action) {
    return action == "volume:up" || action == "volume:down" ||
           action == "window:ghost-up" || action == "window:ghost-down";
  }
  bool Allow(const std::string& action, Ms now, int cooldown) {
    if (Continuous(action)) return true;
    if (fired_ && now - last_ < cooldown) return false;
    fired_ = true;
    last_ = now;
    return true;
  }

 private:
  bool fired_ = false;
  Ms last_ = 0;
};

struct Rect {
  int l, t, r, b;
  bool Has(int x, int y) const { return x >= l && x < r && y >= t && y < b; }
};

struct Zone {
  Edge edge = Edge::kNone;
  Corner corner = Corner::kNone;
};

// Zones exist only where no other monitor adjoins.
struct EdgeMap {
  std::vector<Rect> monitors;

  bool Covered(int x, int y) const {
    for (const auto& m : monitors)
      if (m.Has(x, y)) return true;
    return false;
  }

  Zone At(int x, int y, int px) const {
    Zone z;
    const Rect* m = Nearest(x, y);
    if (!m) return z;
    x = std::min(std::max(x, m->l), m->r - 1);
    y = std::min(std::max(y, m->t), m->b - 1);
    const bool nl = x < m->l + px, nr = x >= m->r - px;
    const bool nt = y < m->t + px, nb = y >= m->b - px;
    if (!nl && !nr && !nt && !nb) return z;
    const bool l = nl && !Covered(m->l - 1, y);
    const bool r = nr && !Covered(m->r, y);
    const bool t = nt && !Covered(x, m->t - 1);
    const bool b = nb && !Covered(x, m->b);
    if (l && t) z.corner = Corner::kTopLeft;
    else if (r && t) z.corner = Corner::kTopRight;
    else if (l && b) z.corner = Corner::kBottomLeft;
    else if (r && b) z.corner = Corner::kBottomRight;
    z.edge = l   ? Edge::kLeft
             : r ? Edge::kRight
             : t ? Edge::kTop
             : b ? Edge::kBottom
                 : Edge::kNone;
    return z;
  }

 private:
  const Rect* Nearest(int x, int y) const {
    const Rect* best = nullptr;
    int64_t best_d = 0;
    for (const auto& m : monitors) {
      if (m.Has(x, y)) return &m;
      const int64_t dx = x < m.l ? m.l - x : x >= m.r ? x - m.r + 1 : 0;
      const int64_t dy = y < m.t ? m.t - y : y >= m.b ? y - m.b + 1 : 0;
      const int64_t d = dx * dx + dy * dy;
      if (!best || d < best_d) {
        best = &m;
        best_d = d;
      }
    }
    return best;
  }
};

class CornerDwell {
 public:
  bool waiting() const { return at_ != Corner::kNone && !fired_; }
  void Move(Corner c, Ms now) {
    if (c == at_) return;
    at_ = c;
    since_ = now;
    fired_ = false;
  }
  Corner Tick(Ms now, int dwell) {
    if (!waiting() || now - since_ < dwell) return Corner::kNone;
    fired_ = true;
    return at_;
  }

 private:
  Corner at_ = Corner::kNone;
  Ms since_ = 0;
  bool fired_ = false;
};

// Fires once the cursor has rested; movement above 0.4 px/ms restarts it.
class HoverGate {
 public:
  bool waiting() const { return inside_ && !active_; }
  // Returns true when an active hover just ended.
  bool Move(bool inside, int x, int y, Ms now) {
    const Ms dt = std::max<Ms>(1, now - last_);
    const int dist = std::max(std::abs(x - x_), std::abs(y - y_));
    const bool fast = dist * 10 > dt * 4;
    x_ = x;
    y_ = y;
    last_ = now;
    if (inside && (!inside_ || fast)) since_ = now;
    inside_ = inside;
    if (!inside && active_) {
      active_ = false;
      return true;
    }
    return false;
  }
  bool Tick(Ms now, int dwell) {
    if (!waiting() || now - since_ < dwell) return false;
    active_ = true;
    return true;
  }

 private:
  bool inside_ = false, active_ = false;
  int x_ = 0, y_ = 0;
  Ms last_ = 0, since_ = 0;
};

struct KeyResult {
  bool swallow = false, toggle_caps = false;
  std::string trigger;
};

class CapsEngine {
 public:
  int long_ms = 1200;
  std::function<bool(const std::string&)> is_bound;

  bool held() const { return held_; }
  bool waiting() const { return held_ && !used_; }

  KeyResult Caps(bool down, Ms now) {
    KeyResult r;
    r.swallow = true;
    if (down) {
      if (!held_) {
        held_ = true;
        used_ = false;
        since_ = now;
      }
      return r;
    }
    r.toggle_caps = held_ && !used_ && now - since_ < long_ms;
    held_ = false;
    return r;
  }

  KeyResult Key(const std::string& name, int vk, bool down, Ms) {
    KeyResult r;
    if (!down) {
      r.swallow = swallowed_.erase(vk) > 0;
      return r;
    }
    if (swallowed_.count(vk)) {  // auto-repeat of a key we own
      r.swallow = true;
      return r;
    }
    if (!held_) return r;
    used_ = true;
    const std::string t = "caps:" + name;
    if (!is_bound(t)) return r;
    swallowed_.insert(vk);
    r.swallow = true;
    r.trigger = t;
    return r;
  }

  KeyResult Tick(Ms now) {
    KeyResult r;
    if (!waiting() || now - since_ < long_ms) return r;
    used_ = true;
    if (is_bound("caps:hold")) r.trigger = "caps:hold";
    return r;
  }

  void Reset() {
    held_ = used_ = false;
    swallowed_.clear();
  }

 private:
  bool held_ = false, used_ = false;
  Ms since_ = 0;
  std::set<int> swallowed_;
};

}  // namespace notch

#endif  // NOTCH_GESTURE_CORE_H_
