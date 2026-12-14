#include "input_engine.h"

#include <future>
#include <memory>

#include "util.h"

namespace notch {
namespace {

InputEngine* g_engine = nullptr;

constexpr UINT kMsgConfig = WM_APP + 1;
constexpr UINT kMsgPill = WM_APP + 2;
constexpr UINT kMsgMonitors = WM_APP + 3;
constexpr UINT kMsgReset = WM_APP + 4;
constexpr UINT kMsgInject = WM_APP + 5;
constexpr UINT kMsgToggleCaps = WM_APP + 6;
constexpr UINT kMsgReportCaps = WM_APP + 7;
constexpr UINT kMsgListen = WM_APP + 8;

struct PillInfo {
  RECT rect;
  bool solid;
};

Ms Now() { return (Ms)GetTickCount64(); }

bool KeyHeld(int vk) { return (GetAsyncKeyState(vk) & 0x8000) != 0; }

bool ModifierHeld() {
  return KeyHeld(VK_CONTROL) || KeyHeld(VK_SHIFT) || KeyHeld(VK_MENU) ||
         KeyHeld(VK_LWIN) || KeyHeld(VK_RWIN);
}

bool ForegroundIsFullscreen() {
  HWND h = GetForegroundWindow();
  if (!h || IsShellWindow(h) || IsZoomed(h) ||
      WindowPid(h) == GetCurrentProcessId())
    return false;
  RECT r;
  if (!GetWindowRect(h, &r)) return false;
  MONITORINFO mi{sizeof(mi)};
  if (!GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi))
    return false;
  return r.left <= mi.rcMonitor.left && r.top <= mi.rcMonitor.top &&
         r.right >= mi.rcMonitor.right && r.bottom >= mi.rcMonitor.bottom;
}

std::string KeyName(DWORD vk) {
  if (vk >= 'A' && vk <= 'Z') return std::string(1, (char)(vk + 32));
  if (vk >= '0' && vk <= '9') return std::string(1, (char)vk);
  if (vk >= VK_F1 && vk <= VK_F24) return "f" + std::to_string(vk - VK_F1 + 1);
  switch (vk) {
    case VK_SPACE:
      return "space";
    case VK_LEFT:
      return "left";
    case VK_RIGHT:
      return "right";
    case VK_UP:
      return "up";
    case VK_DOWN:
      return "down";
    case VK_TAB:
      return "tab";
    case VK_RETURN:
      return "enter";
    case VK_OEM_2:
      return "/";
    case VK_OEM_COMMA:
      return ",";
    case VK_OEM_PERIOD:
      return ".";
  }
  return {};
}

bool IsModifier(DWORD vk) {
  return (vk >= VK_LSHIFT && vk <= VK_RMENU) || vk == VK_LWIN ||
         vk == VK_RWIN || vk == VK_SHIFT || vk == VK_CONTROL || vk == VK_MENU;
}

const char* EdgeName(Edge e) {
  switch (e) {
    case Edge::kLeft:
      return "left";
    case Edge::kRight:
      return "right";
    case Edge::kTop:
      return "top";
    case Edge::kBottom:
      return "bottom";
    default:
      return "";
  }
}

const char* CornerName(Corner c) {
  switch (c) {
    case Corner::kTopLeft:
      return "tl";
    case Corner::kTopRight:
      return "tr";
    case Corner::kBottomLeft:
      return "bl";
    case Corner::kBottomRight:
      return "br";
    default:
      return "";
  }
}

}  // namespace

void InputEngine::Start(HWND notify) {
  notify_ = notify;
  g_engine = this;
  std::promise<void> ready;
  auto f = ready.get_future();
  thread_ = std::thread([this, &ready] {
    MSG msg;
    PeekMessageW(&msg, nullptr, WM_USER, WM_USER, PM_NOREMOVE);  // make queue
    tid_ = GetCurrentThreadId();
    ready.set_value();
    Loop();
  });
  f.wait();
}

void InputEngine::Stop() {
  if (tid_) PostThreadMessageW(tid_, WM_QUIT, 0, 0);
  if (thread_.joinable()) thread_.join();
  tid_ = 0;
  g_engine = nullptr;
}

void InputEngine::Configure(const EngineConfig& c) {
  auto* p = new EngineConfig(c);
  if (!PostThreadMessageW(tid_, kMsgConfig, 0, (LPARAM)p)) delete p;
}

void InputEngine::SetPill(const RECT& r, bool solid) {
  auto* p = new PillInfo{r, solid};
  if (!PostThreadMessageW(tid_, kMsgPill, 0, (LPARAM)p)) delete p;
}

void InputEngine::RefreshMonitors() {
  PostThreadMessageW(tid_, kMsgMonitors, 0, 0);
}

void InputEngine::ResetState() { PostThreadMessageW(tid_, kMsgReset, 0, 0); }

void InputEngine::Listen(bool on) {
  PostThreadMessageW(tid_, kMsgListen, on, 0);
}

void InputEngine::LoadMonitors() {
  edges_.monitors.clear();
  EnumDisplayMonitors(
      nullptr, nullptr,
      [](HMONITOR, HDC, LPRECT r, LPARAM self) -> BOOL {
        reinterpret_cast<InputEngine*>(self)->edges_.monitors.push_back(
            {(int)r->left, (int)r->top, (int)r->right, (int)r->bottom});
        return TRUE;
      },
      (LPARAM)this);
}

void InputEngine::Loop() {
  SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_TIME_CRITICAL);
  SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
  LoadMonitors();
  mouse_.is_bound = [this](const std::string& t) { return Bound(t); };
  mouse_.surface = [this] { return SurfaceAt(last_pt_); };
  caps_.is_bound = [this](const std::string& t) { return Bound(t); };

  HINSTANCE inst = GetModuleHandleW(nullptr);
  HHOOK mh = SetWindowsHookExW(WH_MOUSE_LL, MouseProc, inst, 0);
  HHOOK kh = SetWindowsHookExW(WH_KEYBOARD_LL, KeyProc, inst, 0);
  const DWORD ev = WINEVENT_OUTOFCONTEXT | WINEVENT_SKIPOWNPROCESS;
  HWINEVENTHOOK hooks[] = {
      SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, nullptr,
                      WinEvent, 0, 0, ev),
      SetWinEventHook(EVENT_SYSTEM_MOVESIZESTART, EVENT_SYSTEM_MOVESIZEEND,
                      nullptr, WinEvent, 0, 0, ev),
      SetWinEventHook(EVENT_SYSTEM_DESKTOPSWITCH, EVENT_SYSTEM_DESKTOPSWITCH,
                      nullptr, WinEvent, 0, 0, WINEVENT_OUTOFCONTEXT)};
  HWND fg = GetForegroundWindow();
  if (fg && !IsShellWindow(fg) && WindowPid(fg) != GetCurrentProcessId())
    actions_->SetLastWindow(fg);

  MSG msg;
  while (GetMessageW(&msg, nullptr, 0, 0) > 0) {
    if (msg.hwnd) {
      DispatchMessageW(&msg);
      continue;
    }
    switch (msg.message) {
      case WM_TIMER:
        Tick();
        break;
      case kMsgConfig: {
        std::unique_ptr<EngineConfig> p(
            reinterpret_cast<EngineConfig*>(msg.lParam));
        cfg_ = std::move(*p);
        cfg_.tuning.Clamp();
        mouse_.tuning = cfg_.tuning;
        caps_.long_ms = cfg_.tuning.caps_long_ms;
        break;
      }
      case kMsgPill: {
        std::unique_ptr<PillInfo> p(reinterpret_cast<PillInfo*>(msg.lParam));
        pill_ = p->rect;
        pill_solid_ = p->solid;
        break;
      }
      case kMsgMonitors:
        LoadMonitors();
        break;
      case kMsgListen:
        listening_ = msg.wParam != 0;
        break;
      case kMsgReset:
        mouse_.Reset();
        caps_.Reset();
        corner_.Move(Corner::kNone, Now());
        left_held_ = moving_window_ = false;
        UpdateTimer();
        break;
      case kMsgInject: {
        INPUT in[2]{};
        for (auto& i : in) {
          i.type = INPUT_MOUSE;
          i.mi.dwExtraInfo = kInputTag;
        }
        in[0].mi.dwFlags = MOUSEEVENTF_RIGHTDOWN;
        in[1].mi.dwFlags = MOUSEEVENTF_RIGHTUP;
        SendInput((Inject)msg.wParam == Inject::kRightClick ? 2 : 1, in,
                  sizeof(INPUT));
        break;
      }
      case kMsgToggleCaps: {
        INPUT in[2]{};
        for (auto& i : in) {
          i.type = INPUT_KEYBOARD;
          i.ki.wVk = VK_CAPITAL;
          i.ki.wScan = 0x3A;
          i.ki.dwExtraInfo = kInputTag;
        }
        in[1].ki.dwFlags = KEYEVENTF_KEYUP;
        SendInput(2, in, sizeof(INPUT));
        break;
      }
      case kMsgReportCaps:
        PostMessageW(notify_, kMsgCaps, GetKeyState(VK_CAPITAL) & 1, 0);
        break;
    }
  }

  if (timer_) KillTimer(nullptr, timer_);
  for (HWINEVENTHOOK h : hooks)
    if (h) UnhookWinEvent(h);
  if (kh) UnhookWindowsHookEx(kh);
  if (mh) UnhookWindowsHookEx(mh);
}

void CALLBACK InputEngine::WinEvent(HWINEVENTHOOK, DWORD event, HWND hwnd,
                                    LONG, LONG, DWORD, DWORD) {
  auto* e = g_engine;
  if (!e) return;
  switch (event) {
    case EVENT_SYSTEM_FOREGROUND:
      if (hwnd && !IsShellWindow(hwnd) &&
          WindowPid(hwnd) != GetCurrentProcessId())
        e->actions_->SetLastWindow(hwnd);
      e->front_exe_ = e->cfg_.profiles.empty() || !hwnd
                          ? std::string()
                          : ProcessExe(WindowPid(hwnd));
      PostMessageW(e->notify_, kMsgForeground, 0, 0);
      break;
    case EVENT_SYSTEM_MOVESIZESTART:
      e->moving_window_ = true;
      break;
    case EVENT_SYSTEM_MOVESIZEEND:
      e->moving_window_ = false;
      break;
    case EVENT_SYSTEM_DESKTOPSWITCH:  // lock screen, UAC prompt
      e->ResetState();
      break;
  }
}

void InputEngine::Record(LARGE_INTEGER start) {
  static const LONGLONG freq = [] {
    LARGE_INTEGER f;
    QueryPerformanceFrequency(&f);
    return f.QuadPart;
  }();
  LARGE_INTEGER end;
  QueryPerformanceCounter(&end);
  const uint64_t ns =
      (uint64_t)((end.QuadPart - start.QuadPart) * 1000000000LL / freq);
  const uint64_t b = ns / 50000;
  hist_[b < kBuckets ? b : kBuckets - 1].fetch_add(1,
                                                   std::memory_order_relaxed);
  if (ns > max_ns_.load(std::memory_order_relaxed))
    max_ns_.store(ns, std::memory_order_relaxed);
}

HookStats InputEngine::Stats() const {
  HookStats s;
  for (const auto& h : hist_) s.count += h.load();
  uint64_t seen = 0;
  for (int i = 0; i < kBuckets; ++i) {
    seen += hist_[i].load();
    if (s.count && seen * 100 >= s.count * 99) {
      s.p99_us = (i + 1) * 50.0;
      break;
    }
  }
  s.max_us = (double)max_ns_.load() / 1000.0;
  return s;
}

LRESULT CALLBACK InputEngine::MouseProc(int code, WPARAM w, LPARAM l) {
  if (code == HC_ACTION && g_engine) {
    const auto& m = *reinterpret_cast<MSLLHOOKSTRUCT*>(l);
    if (m.dwExtraInfo != kInputTag) {
      LARGE_INTEGER t;
      QueryPerformanceCounter(&t);
      const bool swallow = g_engine->OnMouse(w, m);
      g_engine->Record(t);
      if (swallow) return 1;
    }
  }
  return CallNextHookEx(nullptr, code, w, l);
}

LRESULT CALLBACK InputEngine::KeyProc(int code, WPARAM w, LPARAM l) {
  if (code == HC_ACTION && g_engine) {
    const auto& k = *reinterpret_cast<KBDLLHOOKSTRUCT*>(l);
    if (k.dwExtraInfo != kInputTag) {
      LARGE_INTEGER t;
      QueryPerformanceCounter(&t);
      const bool swallow = g_engine->OnKey(w, k);
      g_engine->Record(t);
      if (swallow) return 1;
    } else if (k.vkCode == VK_CAPITAL && w == WM_KEYUP) {
      PostThreadMessageW(g_engine->tid_, kMsgReportCaps, 0, 0);
    }
  }
  return CallNextHookEx(nullptr, code, w, l);
}

const std::string* InputEngine::ActionFor(const std::string& t) const {
  const auto p = cfg_.profiles.find(front_exe_);
  if (p != cfg_.profiles.end()) {
    const auto it = p->second.find(t);
    if (it != p->second.end()) return &it->second;
  }
  const auto it = cfg_.bindings.find(t);
  return it == cfg_.bindings.end() ? nullptr : &it->second;
}

bool InputEngine::Bound(const std::string& t) const {
  if (listening_) return true;
  const std::string* a = ActionFor(t);
  return a && !a->empty();
}

void InputEngine::Fire(const std::string& trigger) {
  if (listening_) {
    listening_ = false;
    auto* p = new std::string(trigger);
    if (!PostMessageW(notify_, kMsgTrigger, 0, (LPARAM)p)) delete p;
    return;
  }
  const std::string* a = ActionFor(trigger);
  if (!a || a->empty()) return;
  const bool scoped = trigger.size() > 8 &&
                      trigger.compare(trigger.size() - 8, 8, "@caption") == 0;
  actions_->Post(*a, scoped ? surface_root_ : nullptr);
}

bool InputEngine::Handle(const Result& r, Ms now) {
  if (r.inject != Inject::kNone)
    PostThreadMessageW(tid_, kMsgInject, (WPARAM)r.inject, 0);
  if (!r.trigger.empty()) {
    const bool wheel = r.trigger.find("wheel") != std::string::npos;
    const std::string* a = ActionFor(r.trigger);
    if (!wheel || gate_.Allow(a ? *a : std::string(), now,
                              cfg_.tuning.stepped_cooldown_ms))
      Fire(r.trigger);
  }
  return r.swallow;
}

// The shell of a window is judged by geometry: asking the window itself
// (WM_NCHITTEST) could block on a hung application.
std::string InputEngine::SurfaceAt(POINT pt) {
  surface_root_ = nullptr;
  HWND h = WindowFromPoint(pt);
  if (!h) return {};
  h = GetAncestor(h, GA_ROOT);
  const std::wstring c = ClassOf(h);
  if (c == L"Shell_TrayWnd" || c == L"Shell_SecondaryTrayWnd")
    return "taskbar";
  if ((GetWindowLongPtrW(h, GWL_STYLE) & WS_CAPTION) != WS_CAPTION) return {};
  RECT r;
  if (!GetWindowRect(h, &r)) return {};
  const int cap = MulDiv(40, (int)GetDpiForWindow(h), 96);
  if (pt.y < r.top || pt.y >= r.top + cap) return {};
  surface_root_ = h;
  return "caption";
}

bool InputEngine::Bypass(POINT pt) const {
  if (ModifierHeld()) return true;
  if (pill_solid_ && PtInRect(&pill_, pt)) return true;
  if (ForegroundIsFullscreen()) return true;
  if (!cfg_.excluded.empty()) {
    HWND h = WindowFromPoint(pt);
    if (h && cfg_.excluded.count(ProcessExe(WindowPid(h)))) return true;
  }
  return false;
}

bool InputEngine::OnWheel(int delta, POINT pt, Ms now) {
  if (mouse_.anchor_held())
    return Handle(mouse_.Wheel(delta, pt.x, pt.y, now), now);
  if (!cfg_.tuning.edges) return false;
  if (pill_solid_ && PtInRect(&pill_, pt)) return false;
  const std::string dir = delta > 0 ? "wheel-up" : "wheel-down";
  std::string trigger;
  const Edge e = edges_.At(pt.x, pt.y, cfg_.tuning.edge_px).edge;
  if (e != Edge::kNone)
    trigger = std::string("edge:") + EdgeName(e) + ":" + dir;
  if (trigger.empty() || !Bound(trigger)) {
    trigger = "surface:taskbar:" + dir;
    if (!Bound(trigger) || SurfaceAt(pt) != "taskbar") return false;
  }
  if (ModifierHeld() || ForegroundIsFullscreen()) return false;
  const std::string* a = ActionFor(trigger);
  if (edge_wheel_.Add(delta) != 0 &&
      gate_.Allow(a ? *a : std::string(), now,
                  cfg_.tuning.stepped_cooldown_ms))
    Fire(trigger);
  return true;
}

bool InputEngine::OnMouse(WPARAM msg, const MSLLHOOKSTRUCT& m) {
  const Ms now = Now();
  const int x = m.pt.x, y = m.pt.y;
  last_pt_ = m.pt;
  bool swallow = false;
  switch (msg) {
    case WM_MOUSEMOVE: {
      if (mouse_.anchor_pending() || left_held_)
        Handle(mouse_.Move(x, y, now), now);
      const bool busy = moving_window_ || mouse_.anchor_held();
      if (cfg_.tuning.corners)
        corner_.Move(left_held_ || busy
                         ? Corner::kNone
                         : edges_.At(x, y, cfg_.tuning.edge_px).corner,
                     now);
      if (hover_.Move(!busy && PtInRect(&pill_, m.pt), x, y, now))
        PostMessageW(notify_, kMsgHover, left_held_, 0);
      break;
    }
    case WM_LBUTTONDOWN:
      left_held_ = true;
      corner_.Move(Corner::kNone, now);
      swallow = Handle(mouse_.Down(Btn::kLeft, x, y, now), now);
      if (swallow) left_held_ = false;
      break;
    case WM_LBUTTONUP:
      left_held_ = false;
      swallow = Handle(mouse_.Up(Btn::kLeft, x, y, now), now);
      break;
    case WM_RBUTTONDOWN:
      swallow = Handle(mouse_.Down(Btn::kRight, x, y, now, Bypass(m.pt)), now);
      break;
    case WM_RBUTTONUP:
      swallow = Handle(mouse_.Up(Btn::kRight, x, y, now), now);
      break;
    case WM_MBUTTONDOWN:
      swallow = Handle(mouse_.Down(Btn::kMiddle, x, y, now), now);
      break;
    case WM_MBUTTONUP:
      swallow = Handle(mouse_.Up(Btn::kMiddle, x, y, now), now);
      break;
    case WM_MOUSEWHEEL:
      swallow = OnWheel(GET_WHEEL_DELTA_WPARAM(m.mouseData), m.pt, now);
      break;
  }
  UpdateTimer();
  return swallow;
}

bool InputEngine::OnKey(WPARAM msg, const KBDLLHOOKSTRUCT& k) {
  const bool down = msg == WM_KEYDOWN || msg == WM_SYSKEYDOWN;
  const Ms now = Now();
  KeyResult r;
  if (k.vkCode == VK_CAPITAL) {
    if (!cfg_.tuning.caps_layer || (!caps_.held() && ModifierHeld())) {
      if (!down) PostThreadMessageW(tid_, kMsgReportCaps, 0, 0);
      return false;
    }
    if (!down && !caps_.held()) return false;
    r = caps_.Caps(down, now);
    if (r.toggle_caps) PostThreadMessageW(tid_, kMsgToggleCaps, 0, 0);
  } else if (!IsModifier(k.vkCode)) {
    r = caps_.Key(KeyName(k.vkCode), (int)k.vkCode, down, now);
    if (!r.trigger.empty()) Fire(r.trigger);
  }
  UpdateTimer();
  return r.swallow;
}

void InputEngine::Tick() {
  const Ms now = Now();
  Handle(mouse_.Tick(now), now);
  const KeyResult k = caps_.Tick(now);
  if (!k.trigger.empty()) Fire(k.trigger);
  const Corner c = corner_.Tick(now, cfg_.tuning.corner_dwell_ms);
  if (c != Corner::kNone && !ForegroundIsFullscreen())
    Fire(std::string("corner:") + CornerName(c));
  if (hover_.Tick(now, cfg_.tuning.hover_dwell_ms) && !ForegroundIsFullscreen())
    PostMessageW(notify_, kMsgHover, left_held_, 1);
  UpdateTimer();
}

// The timer exists only while something is waiting on time.
void InputEngine::UpdateTimer() {
  const bool need = mouse_.anchor_pending() || caps_.waiting() ||
                    corner_.waiting() || hover_.waiting();
  if (need && !timer_) {
    timer_ = SetTimer(nullptr, 0, 15, nullptr);
  } else if (!need && timer_) {
    KillTimer(nullptr, timer_);
    timer_ = 0;
  }
}

}  // namespace notch
