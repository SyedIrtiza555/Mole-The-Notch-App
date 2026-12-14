#ifndef NOTCH_DOCK_H_
#define NOTCH_DOCK_H_

#include <windows.h>

#include <algorithm>
#include <cmath>

namespace notch {

enum class Dock { kTop, kBottom, kLeft, kRight, kFloat };

// Where the island sits. Corners are never used: they belong to hot corners.
struct DockIn {
  RECT monitor{}, work{};
  double scale = 1;
  Dock dock = Dock::kTop;
  double along = .5;        // along the edge, 0 to 1
  double fx = .5, fy = .3;  // a floating island's centre in the work area
  double canvas_w = 720, canvas_h = 560;  // logical
  double pill_w = 132, pill_h = 28;       // resting, as lying on a flat edge
};

struct DockOut {
  int x = 0, y = 0, w = 0, h = 0;  // the window, in pixels
  double pivot = 0;                // the pill's centre along the edge, logical
  double cross = 0;                // how far a floating pill is from its side
  bool up = false;                 // a floating island opens upward
};

// Kept free at both ends of an edge, in logical pixels.
constexpr double kCornerGap = 40;

inline DockOut PlaceDock(const DockIn& d) {
  const double s = d.scale;
  DockOut o;
  o.w = (int)std::lround(d.canvas_w * s);
  o.h = (int)std::lround(d.canvas_h * s);
  const auto clampd = [](double v, double lo, double hi) {
    return hi < lo ? (lo + hi) / 2 : std::clamp(v, lo, hi);
  };
  // Centres the canvas on a point of the edge, but keeps it on the screen.
  const auto slide = [&](double lo, double hi, double along, double canvas,
                         double pill, double* pivot) {
    const double gap = (kCornerGap + pill / 2) * s;
    const double c = clampd(lo + gap + (hi - lo - 2 * gap) * along, lo, hi);
    const double at = clampd(c - canvas * s / 2, lo, hi - canvas * s);
    *pivot = (c - at) / s;
    return (int)std::lround(at);
  };
  switch (d.dock) {
    case Dock::kTop:
      o.x = slide(d.monitor.left, d.monitor.right, d.along, d.canvas_w,
                  d.pill_w, &o.pivot);
      o.y = d.monitor.top;
      break;
    case Dock::kBottom:
      o.x = slide(d.work.left, d.work.right, d.along, d.canvas_w, d.pill_w,
                  &o.pivot);
      o.y = d.work.bottom - o.h;
      break;
    case Dock::kLeft:
      o.y = slide(d.work.top, d.work.bottom, d.along, d.canvas_h, d.pill_w,
                  &o.pivot);
      o.x = d.work.left;
      break;
    case Dock::kRight:
      o.y = slide(d.work.top, d.work.bottom, d.along, d.canvas_h, d.pill_w,
                  &o.pivot);
      o.x = d.work.right - o.w;
      break;
    case Dock::kFloat: {
      const double ww = d.work.right - d.work.left;
      const double wh = d.work.bottom - d.work.top;
      const double cx = clampd(d.work.left + ww * d.fx,
                               d.work.left + d.pill_w * s / 2,
                               d.work.right - d.pill_w * s / 2);
      const double cy = clampd(d.work.top + wh * d.fy,
                               d.work.top + d.pill_h * s / 2,
                               d.work.bottom - d.pill_h * s / 2);
      const double x = clampd(cx - o.w / 2.0, d.work.left, d.work.right - o.w);
      o.x = (int)std::lround(x);
      o.pivot = (cx - x) / s;
      o.up = cy - d.work.top > wh * .55;
      if (o.up) {
        const double bottom = cy + d.pill_h * s / 2;
        const double y = std::max(bottom - o.h, (double)d.work.top);
        o.y = (int)std::lround(y);
        o.cross = (y + o.h - bottom) / s;
      } else {
        const double top = cy - d.pill_h * s / 2;
        const double y = std::min(top, (double)d.work.bottom - o.h);
        o.y = (int)std::lround(std::max(y, (double)d.work.top));
        o.cross = std::max(0.0, (top - o.y) / s);
      }
      break;
    }
  }
  return o;
}

struct DropSpot {
  Dock dock = Dock::kFloat;
  double along = .5, fx = .5, fy = .5;
};

// What letting go at a point means: close to an edge docks there, anywhere
// else floats.
inline DropSpot SpotFor(const RECT& work, POINT p, double scale, double pill) {
  DropSpot s;
  const double ww = std::max(1L, work.right - work.left);
  const double wh = std::max(1L, work.bottom - work.top);
  s.fx = std::clamp((p.x - work.left) / ww, 0.0, 1.0);
  s.fy = std::clamp((p.y - work.top) / wh, 0.0, 1.0);
  const double near_px = 56 * scale;
  const double gap = (kCornerGap + pill / 2) * scale;
  const double left = p.x - work.left, right = work.right - p.x;
  const double top = p.y - work.top, bottom = work.bottom - p.y;
  const double best = std::min({left, right, top, bottom});
  if (best > near_px) return s;
  const auto along = [gap](double v, double len) {
    return len <= 2 * gap ? .5 : std::clamp((v - gap) / (len - 2 * gap), 0., 1.);
  };
  if (best == top) {
    s.dock = Dock::kTop;
    s.along = along(left, ww);
  } else if (best == bottom) {
    s.dock = Dock::kBottom;
    s.along = along(left, ww);
  } else if (best == left) {
    s.dock = Dock::kLeft;
    s.along = along(top, wh);
  } else {
    s.dock = Dock::kRight;
    s.along = along(top, wh);
  }
  // The middle is easy to hit.
  if (s.along > .46 && s.along < .54) s.along = .5;
  return s;
}

}  // namespace notch

#endif  // NOTCH_DOCK_H_
