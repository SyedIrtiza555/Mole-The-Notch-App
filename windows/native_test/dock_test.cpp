// Where the island sits on each edge. Pure arithmetic.
#include "../runner/native/dock.h"

#include <cstdio>

using namespace notch;

static int fails = 0;
#define CHECK(c)                                \
  if (!(c)) {                                   \
    ++fails;                                    \
    printf("FAIL line %d: %s\n", __LINE__, #c); \
  }
static bool Near(double a, double b) { return std::abs(a - b) < 1.5; }

int main() {
  DockIn d;
  d.monitor = {0, 0, 1920, 1080};
  d.work = {0, 0, 1920, 1032};
  DockOut o = PlaceDock(d);
  CHECK(o.x == 600 && o.y == 0 && Near(o.pivot, 360));

  // Near an end the canvas stays on the screen and the pill moves inside it.
  d.along = 0;
  o = PlaceDock(d);
  CHECK(o.x == 0 && Near(o.pivot, kCornerGap + 66));
  d.along = 1;
  o = PlaceDock(d);
  CHECK(o.x + o.w == 1920 && Near(o.pivot, 720 - kCornerGap - 66));

  // The corner itself is always free.
  for (double a : {0.0, 1.0})
    for (Dock k : {Dock::kTop, Dock::kBottom, Dock::kLeft, Dock::kRight}) {
      d.dock = k;
      d.along = a;
      o = PlaceDock(d);
      const bool side = k == Dock::kLeft || k == Dock::kRight;
      const double c = (side ? o.y : o.x) + o.pivot;
      const double end = side ? 1032 : 1920;
      CHECK(std::min(c, end - c) - 66 >= kCornerGap - 1.5);
    }

  // The bottom sits on the taskbar, not behind it.
  d.dock = Dock::kBottom;
  d.along = .5;
  o = PlaceDock(d);
  CHECK(o.y + o.h == 1032);
  d.dock = Dock::kRight;
  o = PlaceDock(d);
  CHECK(o.x + o.w == 1920 && Near(o.y + o.pivot, 516));

  // Larger text and a second screen to the left.
  d.monitor = {-2560, 0, 0, 1440};
  d.work = {-2560, 0, 0, 1392};
  d.scale = 1.5;
  d.dock = Dock::kTop;
  o = PlaceDock(d);
  CHECK(o.w == 1080 && Near(o.x + o.pivot * 1.5, -1280));

  // Floating: opens down near the top, up near the bottom, always on screen.
  d = DockIn{};
  d.monitor = {0, 0, 1366, 768};
  d.work = {0, 0, 1366, 720};
  d.dock = Dock::kFloat;
  for (double fx : {0.0, .5, 1.0})
    for (double fy : {0.0, .3, .5, .56, .8, 1.0}) {
      d.fx = fx;
      d.fy = fy;
      o = PlaceDock(d);
      CHECK(o.x >= 0 && o.x + o.w <= 1366);
      CHECK(o.y >= 0 && o.y + o.h <= 720);
      CHECK(o.up == (std::clamp(720 * fy, 14., 706.) > 720 * .55));
      const double cy =
          o.up ? o.y + o.h - o.cross - 14 : o.y + o.cross + 14;
      CHECK(Near(cy, std::clamp(720 * fy, 14., 706.)));
      CHECK(Near(o.x + o.pivot, std::clamp(1366 * fx, 66., 1300.)));
    }

  // Letting go.
  const RECT w{0, 0, 1920, 1032};
  CHECK(SpotFor(w, {960, 4}, 1, 132).dock == Dock::kTop);
  CHECK(SpotFor(w, {960, 4}, 1, 132).along == .5);
  CHECK(SpotFor(w, {960, 1030}, 1, 132).dock == Dock::kBottom);
  CHECK(SpotFor(w, {3, 500}, 1, 132).dock == Dock::kLeft);
  CHECK(SpotFor(w, {1918, 300}, 1, 132).dock == Dock::kRight);
  CHECK(SpotFor(w, {900, 400}, 1, 132).dock == Dock::kFloat);
  // A corner is never a place of its own.
  const DropSpot c = SpotFor(w, {1, 2}, 1, 132);
  CHECK(c.dock != Dock::kFloat && c.along == 0);

  printf(fails ? "%d failed\n" : "dock: all passed\n", fails);
  return fails ? 1 : 0;
}
