#include "../runner/native/gesture_core.h"

#include <cstdio>
#include <set>

using namespace notch;

static int g_failed = 0, g_checks = 0;
#define CHECK(expr)                                              \
  do {                                                           \
    ++g_checks;                                                  \
    if (!(expr)) {                                               \
      ++g_failed;                                                \
      std::printf("FAIL %s:%d  %s\n", __func__, __LINE__, #expr); \
    }                                                            \
  } while (0)

struct Rig {
  std::set<std::string> bound;
  std::string surface;
  MouseEngine e;
  Rig(std::set<std::string> b) : bound(std::move(b)) {
    e.is_bound = [this](const std::string& t) { return bound.count(t) > 0; };
    e.surface = [this] { return surface; };
  }
};

static void PlainRightClickIsReplayed() {
  Rig r({});
  CHECK(r.e.Down(Btn::kRight, 100, 100, 0).swallow);
  auto up = r.e.Up(Btn::kRight, 102, 101, 80);
  CHECK(up.swallow);
  CHECK(up.inject == Inject::kRightClick);
  CHECK(up.trigger.empty());
}

static void LeftClickPassesThroughUntouched() {
  Rig r({"rocker:left-right"});
  CHECK(!r.e.Down(Btn::kLeft, 0, 0, 0).swallow);
  CHECK(!r.e.Up(Btn::kLeft, 0, 0, 20).swallow);
}

static void RightLeftRockerFiresAndSuppressesMenu() {
  Rig r({"rocker:right-left"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  auto d = r.e.Down(Btn::kLeft, 0, 0, 50);
  CHECK(d.swallow && d.trigger == "rocker:right-left");
  CHECK(r.e.Up(Btn::kLeft, 0, 0, 70).swallow);
  auto up = r.e.Up(Btn::kRight, 0, 0, 90);
  CHECK(up.swallow && up.inject == Inject::kNone);
}

static void LeftReleaseAfterAnchorReleaseStillSwallowed() {
  Rig r({"rocker:right-left"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  r.e.Down(Btn::kLeft, 0, 0, 50);
  r.e.Up(Btn::kRight, 0, 0, 60);
  CHECK(r.e.Up(Btn::kLeft, 0, 0, 70).swallow);
}

static void LeftRightRockerFiresOnlyWithoutDrag() {
  Rig r({"rocker:left-right"});
  r.e.Down(Btn::kLeft, 0, 0, 0);
  auto d = r.e.Down(Btn::kRight, 1, 0, 30);
  CHECK(d.swallow && d.trigger == "rocker:left-right");
  CHECK(r.e.Up(Btn::kRight, 1, 0, 40).swallow);
  r.e.Up(Btn::kLeft, 1, 0, 50);

  r.e.Down(Btn::kLeft, 0, 0, 100);
  r.e.Move(60, 0, 120);
  CHECK(!r.e.Down(Btn::kRight, 60, 0, 130).swallow);
  CHECK(!r.e.Up(Btn::kRight, 60, 0, 140).swallow);
}

static void ClutchWheelSuppressesAnchorRelease() {
  Rig r({"chord:wheel-up"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  auto w = r.e.Wheel(120, 0, 0, 10);
  CHECK(w.swallow && w.trigger == "chord:wheel-up");
  auto up = r.e.Up(Btn::kRight, 0, 0, 40);
  CHECK(up.swallow && up.inject == Inject::kNone);
}

static void WheelWithoutAnchorPasses() {
  Rig r({"chord:wheel-up"});
  CHECK(!r.e.Wheel(120, 0, 0, 10).swallow);
}

static void HighResolutionWheelAccumulatesToOneNotch() {
  Rig r({"chord:wheel-up"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  for (int i = 0; i < 3; ++i) CHECK(r.e.Wheel(30, 0, 0, i).trigger.empty());
  CHECK(r.e.Wheel(30, 0, 0, 4).trigger == "chord:wheel-up");
  CHECK(r.e.Wheel(30, 0, 0, 5).trigger.empty());
}

static void SurfaceSpecificChordWinsOverGeneric() {
  Rig r({"chord:wheel-up", "chord:wheel-up@caption"});
  r.surface = "caption";
  r.e.Down(Btn::kRight, 0, 0, 0);
  CHECK(r.e.Wheel(120, 0, 0, 1).trigger == "chord:wheel-up@caption");
  r.surface = "taskbar";
  CHECK(r.e.Wheel(120, 0, 0, 2).trigger == "chord:wheel-up");
}

static std::string Gesture(Rig& r, std::vector<std::pair<int, int>> pts) {
  r.e.Down(Btn::kRight, pts[0].first, pts[0].second, 0);
  int t = 0;
  for (auto& p : pts) r.e.Move(p.first, p.second, ++t);
  auto up = r.e.Up(Btn::kRight, pts.back().first, pts.back().second, ++t);
  CHECK(up.swallow && up.inject == Inject::kNone);
  return up.trigger;
}

static void StrokesResolveToCardinals() {
  Rig r({"gesture:L", "gesture:DR", "gesture:U"});
  CHECK(Gesture(r, {{200, 0}, {150, 5}, {100, 10}}) == "gesture:L");
  CHECK(Gesture(r, {{0, 0}, {0, 60}, {60, 60}}) == "gesture:DR");
  // Near-diagonal resolves to the dominant axis only.
  CHECK(Gesture(r, {{0, 100}, {25, 60}}) == "gesture:U");
}

static void JitterBelowThresholdIsAClick() {
  Rig r({"gesture:R"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  r.e.Move(12, 4, 5);
  CHECK(r.e.Up(Btn::kRight, 12, 4, 10).inject == Inject::kRightClick);
}

static void UnboundGestureFiresNothing() {
  Rig r({});
  CHECK(Gesture(r, {{0, 0}, {80, 0}}).empty());
}

static void CirclesMatchByRotationFromAnyStart() {
  Rig r({"gesture:circle-cw", "gesture:circle-ccw"});
  CHECK(Gesture(r, {{0, 0}, {50, 0}, {50, 50}, {0, 50}, {0, 0}}) ==
        "gesture:circle-cw");
  CHECK(Gesture(r, {{0, 0}, {0, 50}, {50, 50}, {50, 0}, {0, 0}}) ==
        "gesture:circle-ccw");
  CHECK(Gesture(r, {{0, 0}, {0, 50}, {-50, 50}, {-50, 0}, {0, 0}}) ==
        "gesture:circle-cw");
}

static void ChordAbortsGesture() {
  Rig r({"gesture:R", "chord:wheel-up"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  r.e.Move(80, 0, 5);
  r.e.Wheel(120, 80, 0, 6);
  auto up = r.e.Up(Btn::kRight, 80, 0, 10);
  CHECK(up.trigger.empty() && up.swallow);
}

static void StillHoldReleasesNativeRightButton() {
  Rig r({"gesture:R"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  CHECK(r.e.Tick(699).inject == Inject::kNone);
  CHECK(r.e.Tick(700).inject == Inject::kRightDown);
  CHECK(!r.e.Up(Btn::kRight, 0, 0, 900).swallow);
}

static void GesturesOffTurnsMovementIntoNativeDrag() {
  Rig r({"gesture:R"});
  r.e.tuning.gestures = false;
  r.e.Down(Btn::kRight, 0, 0, 0);
  CHECK(r.e.Move(40, 0, 5).inject == Inject::kRightDown);
  CHECK(!r.e.Up(Btn::kRight, 40, 0, 10).swallow);
}

static void BypassedAnchorIsFullyNative() {
  Rig r({"chord:wheel-up"});
  CHECK(!r.e.Down(Btn::kRight, 0, 0, 0, /*bypass=*/true).swallow);
  CHECK(!r.e.Wheel(120, 0, 0, 5).swallow);
  CHECK(!r.e.Up(Btn::kRight, 0, 0, 10).swallow);
}

static void ResetClearsHeldState() {
  Rig r({"chord:wheel-up"});
  r.e.Down(Btn::kRight, 0, 0, 0);
  r.e.Reset();
  CHECK(!r.e.Wheel(120, 0, 0, 5).swallow);
  CHECK(!r.e.Up(Btn::kRight, 0, 0, 10).swallow);
}

static void SteppedCooldownVersusContinuous() {
  ScrollGate g;
  CHECK(g.Allow("desktop:next", 1000, 250));
  CHECK(!g.Allow("desktop:next", 1100, 250));
  CHECK(!g.Allow("desktop:prev", 1200, 250));
  CHECK(g.Allow("desktop:next", 1250, 250));
  CHECK(g.Allow("volume:up", 1251, 250));
  CHECK(g.Allow("volume:up", 1252, 250));
}

static void ExposedEdgesOnly() {
  // Secondary monitor sits to the right, shorter than the primary.
  EdgeMap m;
  m.monitors = {{0, 0, 1920, 1080}, {1920, 0, 3200, 720}};
  CHECK(m.At(0, 500, 2).edge == Edge::kLeft);
  CHECK(m.At(1919, 300, 2).edge == Edge::kNone);   // shared border
  CHECK(m.At(1919, 900, 2).edge == Edge::kRight);  // nothing beside it
  CHECK(m.At(3199, 300, 2).edge == Edge::kRight);
  CHECK(m.At(500, 1079, 2).edge == Edge::kBottom);
  CHECK(m.At(500, 500, 2).edge == Edge::kNone);
  CHECK(m.At(0, 0, 2).corner == Corner::kTopLeft);
  CHECK(m.At(1919, 0, 2).corner == Corner::kNone);
  CHECK(m.At(3199, 0, 2).corner == Corner::kTopRight);
  CHECK(m.At(1919, 1079, 2).corner == Corner::kBottomRight);
}

static void OffscreenHookPointsClampToNearestMonitor() {
  EdgeMap m;
  m.monitors = {{0, 0, 1920, 1080}};
  CHECK(m.At(-15, 400, 2).edge == Edge::kLeft);
  CHECK(m.At(-9, -4, 2).corner == Corner::kTopLeft);
}

static void CornerDwellFiresOncePerVisit() {
  CornerDwell d;
  d.Move(Corner::kTopLeft, 0);
  CHECK(d.Tick(349, 350) == Corner::kNone);
  CHECK(d.Tick(350, 350) == Corner::kTopLeft);
  CHECK(d.Tick(900, 350) == Corner::kNone);
  d.Move(Corner::kNone, 950);
  d.Move(Corner::kTopLeft, 1000);
  CHECK(d.Tick(1350, 350) == Corner::kTopLeft);
}

static void FastFlickNeverHovers() {
  HoverGate h;
  // 1.4 px/ms through a 200 px pill, sampled each 8 ms.
  int x = 0;
  bool fired = false;
  for (int t = 0; t <= 400; t += 8, x += 11) {
    h.Move(x >= 100 && x <= 300, x, 5, t);
    fired = fired || h.Tick(t, 120);
  }
  CHECK(!fired);
}

static void RestingHoverFiresOnceThenLeaves() {
  HoverGate h;
  h.Move(true, 10, 5, 0);
  CHECK(!h.Tick(119, 120));
  CHECK(h.Tick(120, 120));
  CHECK(!h.Tick(200, 120));
  CHECK(h.Move(false, 500, 5, 300));  // true: an active hover ended
  CHECK(!h.Move(false, 510, 5, 310));
}

struct CapsRig {
  std::set<std::string> bound{"caps:v", "caps:hold"};
  CapsEngine e;
  CapsRig() {
    e.is_bound = [this](const std::string& t) { return bound.count(t) > 0; };
  }
};

static void CapsTapToggles() {
  CapsRig r;
  CHECK(r.e.Caps(true, 0).swallow);
  auto up = r.e.Caps(false, 90);
  CHECK(up.swallow && up.toggle_caps);
}

static void CapsChordFiresAndNeverToggles() {
  CapsRig r;
  r.e.Caps(true, 0);
  auto k = r.e.Key("v", 0x56, true, 50);
  CHECK(k.swallow && k.trigger == "caps:v");
  CHECK(r.e.Key("v", 0x56, true, 80).swallow);          // auto-repeat
  CHECK(r.e.Key("v", 0x56, true, 80).trigger.empty());  // fires once
  auto up = r.e.Caps(false, 120);
  CHECK(!up.toggle_caps);
  CHECK(r.e.Key("v", 0x56, false, 150).swallow);  // released after Caps
  CHECK(!r.e.Key("v", 0x56, true, 200).swallow);
}

static void UnboundCapsKeyPassesThroughWithoutToggle() {
  CapsRig r;
  r.e.Caps(true, 0);
  CHECK(!r.e.Key("q", 0x51, true, 50).swallow);
  CHECK(!r.e.Caps(false, 90).toggle_caps);
}

static void LongSoloHoldFiresOnceAndDoesNotToggle() {
  CapsRig r;
  r.e.Caps(true, 0);
  r.e.Caps(true, 500);  // auto-repeat must not restart the clock
  CHECK(r.e.Tick(1199).trigger.empty());
  CHECK(r.e.Tick(1200).trigger == "caps:hold");
  CHECK(r.e.Tick(1300).trigger.empty());
  CHECK(!r.e.Caps(false, 1400).toggle_caps);
}

static void CapsResetReleasesLayer() {
  CapsRig r;
  r.e.Caps(true, 0);
  r.e.Reset();
  CHECK(!r.e.Key("v", 0x56, true, 50).swallow);
}

static void TuningIsClamped() {
  Tuning t;
  t.gesture_px = 1;
  t.anchor_release_ms = 99999;
  t.stepped_cooldown_ms = 0;
  t.corner_dwell_ms = -5;
  t.hover_dwell_ms = 1;
  t.caps_long_ms = 50;
  t.edge_px = 40;
  t.Clamp();
  CHECK(t.gesture_px == 10 && t.anchor_release_ms == 2000);
  CHECK(t.stepped_cooldown_ms == 100 && t.corner_dwell_ms == 150);
  CHECK(t.hover_dwell_ms == 40 && t.caps_long_ms == 600 && t.edge_px == 2);
}

int main() {
  PlainRightClickIsReplayed();
  LeftClickPassesThroughUntouched();
  RightLeftRockerFiresAndSuppressesMenu();
  LeftReleaseAfterAnchorReleaseStillSwallowed();
  LeftRightRockerFiresOnlyWithoutDrag();
  ClutchWheelSuppressesAnchorRelease();
  WheelWithoutAnchorPasses();
  HighResolutionWheelAccumulatesToOneNotch();
  SurfaceSpecificChordWinsOverGeneric();
  StrokesResolveToCardinals();
  JitterBelowThresholdIsAClick();
  UnboundGestureFiresNothing();
  CirclesMatchByRotationFromAnyStart();
  ChordAbortsGesture();
  StillHoldReleasesNativeRightButton();
  GesturesOffTurnsMovementIntoNativeDrag();
  BypassedAnchorIsFullyNative();
  ResetClearsHeldState();
  SteppedCooldownVersusContinuous();
  ExposedEdgesOnly();
  OffscreenHookPointsClampToNearestMonitor();
  CornerDwellFiresOncePerVisit();
  FastFlickNeverHovers();
  RestingHoverFiresOnceThenLeaves();
  CapsTapToggles();
  CapsChordFiresAndNeverToggles();
  UnboundCapsKeyPassesThroughWithoutToggle();
  LongSoloHoldFiresOnceAndDoesNotToggle();
  CapsResetReleasesLayer();
  TuningIsClamped();
  std::printf("%d checks, %d failed\n", g_checks, g_failed);
  return g_failed ? 1 : 0;
}
