#ifndef NOTCH_INPUT_ENGINE_H_
#define NOTCH_INPUT_ENGINE_H_

#include <windows.h>

#include <atomic>
#include <set>
#include <string>
#include <thread>
#include <unordered_map>

#include "actions.h"
#include "gesture_core.h"

namespace notch {

struct EngineConfig {
  Tuning tuning;
  std::unordered_map<std::string, std::string> bindings;
  // Other actions while a program is in front; empty turns one off there.
  std::unordered_map<std::string,
                     std::unordered_map<std::string, std::string>>
      profiles;
  std::set<std::string> excluded;
};

struct HookStats {
  uint64_t count = 0;
  double p99_us = 0, max_us = 0;
};

// Owns the low-level hooks on a dedicated thread.
class InputEngine {
 public:
  explicit InputEngine(Actions* actions) : actions_(actions) {}

  // lparam: 1 inside, 0 left. wparam: left button held.
  static constexpr UINT kMsgHover = WM_APP + 10;
  // wparam: toggle state.
  static constexpr UINT kMsgCaps = WM_APP + 11;
  // Another window came to the front.
  static constexpr UINT kMsgForeground = WM_APP + 12;
  // lparam: std::string*, what was done while recording.
  static constexpr UINT kMsgTrigger = WM_APP + 13;

  void Start(HWND notify);
  void Stop();
  void Configure(const EngineConfig& c);
  void SetPill(const RECT& screen, bool solid);
  void RefreshMonitors();
  void ResetState();
  // The next gesture, chord, key or corner is reported instead of run.
  void Listen(bool on);
  HookStats Stats() const;

 private:
  static LRESULT CALLBACK MouseProc(int code, WPARAM w, LPARAM l);
  static LRESULT CALLBACK KeyProc(int code, WPARAM w, LPARAM l);
  static void CALLBACK WinEvent(HWINEVENTHOOK, DWORD event, HWND hwnd, LONG,
                                LONG, DWORD, DWORD);
  void Loop();
  bool OnMouse(WPARAM msg, const MSLLHOOKSTRUCT& m);
  bool OnKey(WPARAM msg, const KBDLLHOOKSTRUCT& k);
  bool OnWheel(int delta, POINT pt, Ms now);
  bool Handle(const Result& r, Ms now);
  void Fire(const std::string& trigger);
  void Tick();
  void UpdateTimer();
  bool Bypass(POINT pt) const;
  std::string SurfaceAt(POINT pt);
  void LoadMonitors();
  void Record(LARGE_INTEGER start);
  bool Bound(const std::string& t) const;
  const std::string* ActionFor(const std::string& t) const;

  Actions* actions_;
  HWND notify_ = nullptr;
  std::thread thread_;
  std::atomic<DWORD> tid_{0};
  UINT_PTR timer_ = 0;

  EngineConfig cfg_;
  MouseEngine mouse_;
  CapsEngine caps_;
  ScrollGate gate_;
  WheelNotch edge_wheel_;
  EdgeMap edges_;
  CornerDwell corner_;
  HoverGate hover_;
  RECT pill_{};
  bool pill_solid_ = false;
  bool moving_window_ = false;
  bool listening_ = false;
  std::string front_exe_;
  bool left_held_ = false;
  POINT last_pt_{};
  HWND surface_root_ = nullptr;

  static constexpr int kBuckets = 64;  // 50 us wide
  std::atomic<uint64_t> hist_[kBuckets]{};
  std::atomic<uint64_t> max_ns_{0};
};

}  // namespace notch

#endif  // NOTCH_INPUT_ENGINE_H_
