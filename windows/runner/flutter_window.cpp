#include "flutter_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <shlobj.h>
#include <windowsx.h>
#include <wtsapi32.h>

#include <thread>
#include <vector>

#include "resource.h"
#include "native/files.h"
#include "native/util.h"

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

constexpr UINT kMsgMainAction = WM_APP + 40;   // lparam: std::string*
constexpr UINT kMsgDragOut = WM_APP + 41;
constexpr UINT kMsgToolClosed = WM_APP + 42;   // lparam: std::string*
constexpr UINT kMsgDone = WM_APP + 43;         // lparam: Done*
constexpr UINT kMsgClipImage = WM_APP + 44;    // lparam: ClipImage*

struct Done {
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
  flutter::EncodableValue value;
};
struct ClipImage {
  std::wstring path;
  std::string exe;
  SIZE size{};
};
constexpr UINT_PTR kTimerRestoreClip = 1;
constexpr UINT_PTR kTimerMove = 2;
constexpr UINT kMsgAppBar = WM_APP + 45;
constexpr UINT kMsgTray = WM_APP + 46;
enum TrayCmd : UINT { kTrayOpen = 1, kTraySettings, kTrayQuit };

// The icon beside the clock: the one way to quit, and it stays until then.
void TrayIcon(HWND hwnd, DWORD op) {
  NOTIFYICONDATAW n{sizeof(n)};
  n.hWnd = hwnd;
  n.uID = 1;
  n.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  n.uCallbackMessage = kMsgTray;
  n.hIcon = LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcscpy_s(n.szTip, L"Notch");
  Shell_NotifyIconW(op, &n);
}

// Explorer sends this after it restarts; the icon has to be added again.
const UINT kTaskbarCreated = RegisterWindowMessageW(L"TaskbarCreated");
constexpr int kHotkeyLauncher = 1;
constexpr size_t kMaxClipBytes = 256 * 1024;

EncodableValue Key(const char* k) { return EncodableValue(std::string(k)); }

const EncodableValue* Find(const EncodableMap& m, const char* k) {
  const auto it = m.find(Key(k));
  return it == m.end() || it->second.IsNull() ? nullptr : &it->second;
}

double Num(const EncodableMap& m, const char* k, double d = 0) {
  const auto* v = Find(m, k);
  if (!v) return d;
  if (auto* x = std::get_if<double>(v)) return *x;
  if (auto* x = std::get_if<int32_t>(v)) return *x;
  if (auto* x = std::get_if<int64_t>(v)) return (double)*x;
  return d;
}

bool Flag(const EncodableMap& m, const char* k, bool d = false) {
  const auto* v = Find(m, k);
  const auto* b = v ? std::get_if<bool>(v) : nullptr;
  return b ? *b : d;
}

std::string Str(const EncodableMap& m, const char* k) {
  const auto* v = Find(m, k);
  const auto* s = v ? std::get_if<std::string>(v) : nullptr;
  return s ? *s : std::string();
}

// Opens the clipboard, tolerating brief contention with other apps.
bool OpenClip(HWND h) {
  for (int i = 0; i < 5; ++i) {
    if (OpenClipboard(h)) return true;
    Sleep(5);
  }
  return false;
}

std::wstring ReadClipText() {
  std::wstring out;
  HANDLE h = GetClipboardData(CF_UNICODETEXT);
  if (!h) return out;
  if (auto* p = static_cast<const wchar_t*>(GlobalLock(h))) {
    out.assign(p, wcsnlen(p, GlobalSize(h) / sizeof(wchar_t)));
    GlobalUnlock(h);
  }
  return out;
}

// Bytes of a clipboard format, or empty.
std::string ReadClipBytes(UINT format) {
  std::string out;
  if (!IsClipboardFormatAvailable(format)) return out;
  HANDLE h = GetClipboardData(format);
  if (!h) return out;
  if (auto* p = static_cast<const char*>(GlobalLock(h))) {
    out.assign(p, strnlen(p, GlobalSize(h)));
    GlobalUnlock(h);
  }
  return out;
}

bool SetClipBytes(UINT format, const void* data, size_t bytes) {
  HGLOBAL g = GlobalAlloc(GMEM_MOVEABLE, bytes);
  if (!g) return false;
  memcpy(GlobalLock(g), data, bytes);
  GlobalUnlock(g);
  if (SetClipboardData(format, g)) return true;
  GlobalFree(g);
  return false;
}

// The "HTML Format" header Windows apps expect around a UTF-8 fragment.
std::string ClipHtml(const std::string& fragment) {
  const std::string head =
      "Version:0.9\r\nStartHTML:0000000000\r\nEndHTML:0000000000\r\n"
      "StartFragment:0000000000\r\nEndFragment:0000000000\r\n";
  const std::string pre = "<html><body><!--StartFragment-->";
  const std::string post = "<!--EndFragment--></body></html>";
  std::string out = head + pre + fragment + post;
  auto put = [&out](const char* key, size_t v) {
    const size_t at = out.find(key) + strlen(key);
    char num[11];
    snprintf(num, sizeof num, "%010zu", v);
    out.replace(at, 10, num);
  };
  put("StartHTML:", head.size());
  put("EndHTML:", out.size());
  put("StartFragment:", head.size() + pre.size());
  put("EndFragment:", head.size() + pre.size() + fragment.size());
  return out;
}

bool IsConcealed() {
  static const UINT kExclude = RegisterClipboardFormatW(
      L"ExcludeClipboardContentFromMonitorProcessing");
  static const UINT kIgnore =
      RegisterClipboardFormatW(L"Clipboard Viewer Ignore");
  static const UINT kHistory =
      RegisterClipboardFormatW(L"CanIncludeInClipboardHistory");
  if (IsClipboardFormatAvailable(kExclude) ||
      IsClipboardFormatAvailable(kIgnore))
    return true;
  if (!IsClipboardFormatAvailable(kHistory)) return false;
  HANDLE h = GetClipboardData(kHistory);
  if (!h || GlobalSize(h) < sizeof(DWORD)) return true;
  auto* p = static_cast<const DWORD*>(GlobalLock(h));
  const bool concealed = !p || *p == 0;
  if (p) GlobalUnlock(h);
  return concealed;
}

// Undocumented but stable: lets the window's alpha reach the desktop.
void EnableTransparency(HWND hwnd) {
  struct Accent {
    int state, flags;
    DWORD color;
    int anim;
  };
  struct Data {
    int attr;
    void* data;
    SIZE_T size;
  };
  using Fn = BOOL(WINAPI*)(HWND, Data*);
  const auto fn = reinterpret_cast<Fn>(GetProcAddress(
      GetModuleHandleW(L"user32.dll"), "SetWindowCompositionAttribute"));
  const MARGINS margins{-1, -1, -1, -1};
  DwmExtendFrameIntoClientArea(hwnd, &margins);
  if (!fn) return;
  Accent a{2 /* ACCENT_ENABLE_TRANSPARENTGRADIENT */, 2, 0, 0};
  Data d{19 /* WCA_ACCENT_POLICY */, &a, sizeof(a)};
  fn(hwnd, &d);
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) return false;
  HWND hwnd = GetHandle();
  StyleWindow();

  RECT frame = GetClientArea();
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view())
    return false;
  // shortcut: no plugins in the island; the only one (speech_to_text) serves
  // the teleprompter window (U-1). Register here if the island needs one.

  channel_ = std::make_unique<flutter::MethodChannel<Value>>(
      flutter_controller_->engine()->messenger(), "notch/core",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    OnCall(call, std::move(result));
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  actions_.to_main = [hwnd](const std::string& a) {
    auto* p = new std::string(a);
    if (!PostMessageW(hwnd, kMsgMainAction, 0, (LPARAM)p)) delete p;
  };
  stickies_.on_event = [this](const notch::StickyEvent& e) {
    Emit("sticky", Value(Map{{Key("id"), Value(e.id)},
                             {Key("event"), Value(e.event)},
                             {Key("x"), Value((double)e.x)},
                             {Key("y"), Value((double)e.y)},
                             {Key("w"), Value((double)e.w)},
                             {Key("h"), Value((double)e.h)},
                             {Key("c"), Value(e.index)},
                             {Key("line"), Value(e.index)},
                             {Key("text"), Value(notch::Narrow(e.text))}}));
  };
  actions_.Start();
  engine_.Start(hwnd);
  audio_.Start(hwnd);
  RegisterHotKey(hwnd, kHotkeyLauncher, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT,
                 'K');
  WTSRegisterSessionNotification(hwnd, NOTIFY_FOR_THIS_SESSION);
  drop_.on_move = [this](POINT p, int n) {
    Map m = DropPoint(p);
    m[Key("count")] = Value(n);
    Emit("dragMove", Value(m));
  };
  drop_.on_leave = [this] { Emit("dragLeave"); };
  drop_.on_drop = [this](POINT p, std::vector<std::wstring> paths) {
    Map m = DropPoint(p);
    EncodableList list;
    for (const auto& s : paths) list.push_back(Value(notch::Narrow(s)));
    m[Key("paths")] = Value(list);
    Emit("drop", Value(m));
  };
  RegisterDragDrop(hwnd, &drop_);

  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    ApplyPill();
    shown_ = true;
    ShowPill();
  });
  // Only to hear when a program goes full screen; it takes no room.
  TrayIcon(hwnd, NIM_ADD);
  APPBARDATA bar{sizeof(bar), hwnd, kMsgAppBar};
  SHAppBarMessage(ABM_NEW, &bar);
  flutter_controller_->ForceRedraw();
  return true;
}

void FlutterWindow::StyleWindow() {
  HWND hwnd = GetHandle();
  SetWindowLongPtrW(hwnd, GWL_STYLE, WS_POPUP | WS_CLIPCHILDREN);
  SetWindowLongPtrW(hwnd, GWL_EXSTYLE,
                    WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE |
                        WS_EX_LAYERED | WS_EX_TRANSPARENT);
  SetLayeredWindowAttributes(hwnd, 0, 255, LWA_ALPHA);
  EnableTransparency(hwnd);
  const DWORD square = 1;  // DWMWCP_DONOTROUND
  DwmSetWindowAttribute(hwnd, 33, &square, sizeof(square));
  const DWORD no_border = 0xFFFFFFFE;  // DWMWA_COLOR_NONE
  DwmSetWindowAttribute(hwnd, 34, &no_border, sizeof(no_border));
  PlaceWindow();
}

HMONITOR FlutterWindow::MonitorForDock() const {
  const HMONITOR primary = MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
  if (monitor_ == "follow") {
    HWND h = GetForegroundWindow();
    if (h && notch::WindowPid(h) != GetCurrentProcessId())
      return MonitorFromWindow(h, MONITOR_DEFAULTTOPRIMARY);
    return on_monitor_ ? on_monitor_ : primary;
  }
  if (monitor_ == "primary") return primary;
  struct Pick {
    int want, n = 0;
    HMONITOR found = nullptr;
  } p{atoi(monitor_.c_str())};
  EnumDisplayMonitors(
      nullptr, nullptr,
      [](HMONITOR m, HDC, LPRECT, LPARAM lp) -> BOOL {
        auto* p = reinterpret_cast<Pick*>(lp);
        if (++p->n == p->want) p->found = m;
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&p));
  return p.found ? p.found : primary;
}

FlutterWindow::Value FlutterWindow::Monitors() const {
  EncodableList out;
  EnumDisplayMonitors(
      nullptr, nullptr,
      [](HMONITOR m, HDC, LPRECT, LPARAM lp) -> BOOL {
        MONITORINFO mi{sizeof(mi)};
        GetMonitorInfoW(m, &mi);
        auto* l = reinterpret_cast<EncodableList*>(lp);
        l->push_back(Value(
            Map{{Key("w"), Value((int)(mi.rcMonitor.right - mi.rcMonitor.left))},
                {Key("h"), Value((int)(mi.rcMonitor.bottom - mi.rcMonitor.top))},
                {Key("primary"),
                 Value((mi.dwFlags & MONITORINFOF_PRIMARY) != 0)}}));
        return TRUE;
      },
      reinterpret_cast<LPARAM>(&out));
  return Value(out);
}

void FlutterWindow::PlaceWindow() {
  on_monitor_ = MonitorForDock();
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(on_monitor_, &mi);
  dock_.monitor = mi.rcMonitor;
  dock_.work = mi.rcWork;
  dock_.scale = FlutterDesktopGetDpiForMonitor(on_monitor_) / 96.0;
  placed_ = notch::PlaceDock(dock_);
  SetWindowPos(GetHandle(), HWND_TOPMOST, placed_.x, placed_.y, placed_.w,
               placed_.h, SWP_NOACTIVATE | SWP_FRAMECHANGED);
}

FlutterWindow::Map FlutterWindow::DockState() const {
  return Map{{Key("pivot"), Value(placed_.pivot)},
             {Key("cross"), Value(placed_.cross)},
             {Key("up"), Value(placed_.up)}};
}

FlutterWindow::Value FlutterWindow::SetDock(const Map& m) {
  const std::string d = Str(m, "dock");
  dock_.dock = d == "bottom"  ? notch::Dock::kBottom
               : d == "left"  ? notch::Dock::kLeft
               : d == "right" ? notch::Dock::kRight
               : d == "float" ? notch::Dock::kFloat
                              : notch::Dock::kTop;
  dock_.along = std::clamp(Num(m, "along", .5), 0.0, 1.0);
  dock_.fx = std::clamp(Num(m, "fx", .5), 0.0, 1.0);
  dock_.fy = std::clamp(Num(m, "fy", .3), 0.0, 1.0);
  dock_.canvas_w = std::clamp(Num(m, "cw", 720), 200.0, 2000.0);
  dock_.canvas_h = std::clamp(Num(m, "ch", 560), 200.0, 2000.0);
  dock_.pill_w = Num(m, "pillW", 132);
  dock_.pill_h = Num(m, "pillH", 28);
  monitor_ = Str(m, "monitor");
  hide_full_ = Flag(m, "hideFull", true);
  PlaceWindow();
  ApplyPill();
  ShowPill();
  return Value(DockState());
}

// Follows the window in front to its screen, when that was chosen.
void FlutterWindow::Follow() {
  if (monitor_ != "follow" || MonitorForDock() == on_monitor_) return;
  PlaceWindow();
  ApplyPill();
  Emit("dock", Value(DockState()));
}

void FlutterWindow::ShowPill() {
  if (!shown_) return;
  ShowWindow(GetHandle(),
             full_ && hide_full_ && !focused_ ? SW_HIDE : SW_SHOWNOACTIVATE);
}

// Alt and drag moves the island: an outline shows where it would land.
bool FlutterWindow::BeginMove(bool force) {
  if (moving_ || !(GetAsyncKeyState(VK_LBUTTON) & 0x8000)) return false;
  if (!force && !(GetAsyncKeyState(VK_MENU) & 0x8000)) return false;
  moving_ = true;
  SetTimer(GetHandle(), kTimerMove, 15, nullptr);
  return true;
}

void FlutterWindow::MoveTick() {
  POINT p;
  GetCursorPos(&p);
  const HMONITOR mon = MonitorFromPoint(p, MONITOR_DEFAULTTONEAREST);
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(mon, &mi);
  const double scale = FlutterDesktopGetDpiForMonitor(mon) / 96.0;
  const notch::DropSpot spot =
      notch::SpotFor(mi.rcWork, p, scale, dock_.pill_w);
  const bool done = !(GetAsyncKeyState(VK_LBUTTON) & 0x8000);
  const bool stop = (GetAsyncKeyState(VK_ESCAPE) & 0x8000) != 0;
  if (!done && !stop) {
    notch::DockIn d = dock_;
    d.monitor = mi.rcMonitor;
    d.work = mi.rcWork;
    d.scale = scale;
    d.dock = spot.dock;
    d.along = spot.along;
    d.fx = spot.fx;
    d.fy = spot.fy;
    const bool side =
        d.dock == notch::Dock::kLeft || d.dock == notch::Dock::kRight;
    const double w = (side ? d.pill_h : d.pill_w) * scale,
                 h = (side ? d.pill_w : d.pill_h) * scale;
    const notch::DockOut o = notch::PlaceDock(d);
    double x = o.x + o.pivot * scale - w / 2, y = o.y;
    if (d.dock == notch::Dock::kBottom) y = o.y + o.h - h;
    if (side) {
      x = d.dock == notch::Dock::kLeft ? o.x : o.x + o.w - w;
      y = o.y + o.pivot * scale - h / 2;
    }
    if (d.dock == notch::Dock::kFloat)
      y = o.up ? o.y + o.h - o.cross * scale - h : o.y + o.cross * scale;
    preview_.Show({(LONG)x - 6, (LONG)y - 6, (LONG)(x + w) + 6,
                   (LONG)(y + h) + 6},
                  RGB(0xFF, 0x9F, 0x45));
    return;
  }
  KillTimer(GetHandle(), kTimerMove);
  moving_ = false;
  preview_.Hide();
  // The press was taken over; let Flutter know that it ended.
  PostMessageW(flutter_controller_->view()->GetNativeWindow(), WM_LBUTTONUP, 0,
               0);
  if (stop) return;
  static const char* kNames[] = {"top", "bottom", "left", "right", "float"};
  Emit("moved", Value(Map{{Key("dock"),
                           Value(std::string(kNames[(int)spot.dock]))},
                          {Key("along"), Value(spot.along)},
                          {Key("fx"), Value(spot.fx)},
                          {Key("fy"), Value(spot.fy)}}));
}

void FlutterWindow::SetPill(const Map& m) {
  pill_x_ = Num(m, "x");
  pill_y_ = Num(m, "y");
  pill_w_ = Num(m, "w", 1);
  pill_h_ = Num(m, "h", 1);
  pill_parts_.clear();
  if (const auto* p = Find(m, "parts"))
    if (const auto* l = std::get_if<EncodableList>(p))
      for (const auto& v : *l) {
        const auto* q = std::get_if<EncodableList>(&v);
        if (!q || q->size() != 4) continue;
        std::array<double, 4> a{};
        bool ok = true;
        for (size_t i = 0; i < 4; ++i) {
          const auto* d = std::get_if<double>(&(*q)[i]);
          ok = ok && d;
          if (d) a[i] = *d;
        }
        if (ok) pill_parts_.push_back(a);
      }
  click_through_ = Flag(m, "clickThrough", true);
  ApplyPill();
  TakeFocus(Flag(m, "focus"));
  if (full_) ShowPill();
}

// Clips the window to the pill and toggles pass-through.
void FlutterWindow::ApplyPill() {
  HWND hwnd = GetHandle();
  const double s = GetDpiForWindow(hwnd) / 96.0;
  RECT r{(LONG)floor(pill_x_ * s), (LONG)floor(pill_y_ * s),
         (LONG)ceil((pill_x_ + pill_w_) * s),
         (LONG)ceil((pill_y_ + pill_h_) * s)};
  // Only the visible pieces exist; gaps between them belong to the desktop.
  HRGN rgn = pill_parts_.empty() ? CreateRectRgnIndirect(&r)
                                 : CreateRectRgn(0, 0, 0, 0);
  for (const auto& p : pill_parts_) {
    HRGN one = CreateRectRgn((int)floor(p[0] * s), (int)floor(p[1] * s),
                             (int)ceil((p[0] + p[2]) * s),
                             (int)ceil((p[1] + p[3]) * s));
    CombineRgn(rgn, rgn, one, RGN_OR);
    DeleteObject(one);
  }
  SetWindowRgn(hwnd, rgn, TRUE);
  const LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  const LONG_PTR want = click_through_
                            ? ex | WS_EX_TRANSPARENT
                            : ex & ~static_cast<LONG_PTR>(WS_EX_TRANSPARENT);
  if (want != ex) SetWindowLongPtrW(hwnd, GWL_EXSTYLE, want);
  RECT wr;
  GetWindowRect(hwnd, &wr);
  OffsetRect(&r, wr.left, wr.top);
  engine_.SetPill(r, !click_through_);
}

void FlutterWindow::TakeFocus(bool on) {
  if (on == focused_) return;
  HWND hwnd = GetHandle();
  focused_ = on;
  const LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  if (on) {
    prev_focus_ = GetForegroundWindow();
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE,
                      ex & ~static_cast<LONG_PTR>(WS_EX_NOACTIVATE));
    // An empty input event makes this process eligible to take foreground.
    INPUT in{};
    in.type = INPUT_MOUSE;
    in.mi.dwExtraInfo = notch::kInputTag;
    SendInput(1, &in, sizeof(in));
    SetForegroundWindow(hwnd);
    SetFocus(flutter_controller_->view()->GetNativeWindow());
  } else {
    SetWindowLongPtrW(hwnd, GWL_EXSTYLE, ex | WS_EX_NOACTIVATE);
    if (GetForegroundWindow() == hwnd && prev_focus_ && IsWindow(prev_focus_))
      SetForegroundWindow(prev_focus_);
    prev_focus_ = nullptr;
  }
}

void FlutterWindow::Configure(const Map& m) {
  notch::EngineConfig c;
  if (const auto* t = Find(m, "tuning")) {
    const auto& tm = std::get<Map>(*t);
    auto& u = c.tuning;
    u.gesture_px = (int)Num(tm, "gesturePx", u.gesture_px);
    u.anchor_release_ms = (int)Num(tm, "anchorReleaseMs", u.anchor_release_ms);
    u.stepped_cooldown_ms =
        (int)Num(tm, "steppedCooldownMs", u.stepped_cooldown_ms);
    u.corner_dwell_ms = (int)Num(tm, "cornerDwellMs", u.corner_dwell_ms);
    u.hover_dwell_ms = (int)Num(tm, "hoverDwellMs", u.hover_dwell_ms);
    u.caps_long_ms = (int)Num(tm, "capsLongMs", u.caps_long_ms);
    u.edge_px = (int)Num(tm, "edgePx", u.edge_px);
    u.gestures = Flag(tm, "gestures", true);
    u.chords = Flag(tm, "chords", true);
    u.edges = Flag(tm, "edges", true);
    u.corners = Flag(tm, "corners", true);
    u.caps_layer = Flag(tm, "capsLayer", true);
  }
  if (const auto* b = Find(m, "bindings"))
    for (const auto& kv : std::get<Map>(*b))
      c.bindings[std::get<std::string>(kv.first)] =
          std::get<std::string>(kv.second);
  if (const auto* p = Find(m, "profiles"))
    for (const auto& kv : std::get<Map>(*p))
      for (const auto& b : std::get<Map>(kv.second))
        c.profiles[std::get<std::string>(kv.first)]
                  [std::get<std::string>(b.first)] =
            std::get<std::string>(b.second);
  if (const auto* e = Find(m, "excludedApps"))
    for (const auto& v : std::get<EncodableList>(*e))
      c.excluded.insert(std::get<std::string>(v));
  engine_.Configure(c);
}

void FlutterWindow::Emit(const char* name, Value v) {
  if (channel_) channel_->InvokeMethod(name, std::make_unique<Value>(v));
}

void FlutterWindow::EmitVolume() {
  float v = 0;
  bool m = false;
  if (audio_.Get(&v, &m))
    Emit("volume", Value(Map{{Key("volume"), Value((double)v)},
                             {Key("muted"), Value(m)}}));
}

void FlutterWindow::EmitPower() {
  SYSTEM_POWER_STATUS p;
  if (!GetSystemPowerStatus(&p) || p.BatteryLifePercent > 100) return;
  const int key = p.BatteryLifePercent * 2 + (p.ACLineStatus == 1 ? 1 : 0);
  if (key == power_key_) return;
  power_key_ = key;
  Emit("power", Value(Map{{Key("battery"), Value((int)p.BatteryLifePercent)},
                          {Key("charging"), Value(p.ACLineStatus == 1)}}));
}

void FlutterWindow::MainAction(const std::string& a) {
  if (a == "volume:up") {
    audio_.Step(0.02f);
  } else if (a == "volume:down") {
    audio_.Step(-0.02f);
  } else if (a == "volume:mute") {
    float v = 0;
    bool m = false;
    if (audio_.Get(&v, &m)) audio_.SetMute(!m);
  } else if (a == "mic:toggle") {
    audio_.SetMicMute(!audio_.MicMuted());
    Emit("mic", Value(Map{{Key("muted"), Value(audio_.MicMuted())}}));
  } else if (a.rfind("ui:", 0) == 0) {
    Emit("ui", Value(Map{{Key("id"), Value(a.substr(3))}}));
  }
}

void FlutterWindow::OnClipboard() {
  if (!clipboard_on_ || GetClipboardSequenceNumber() == own_clip_seq_) return;
  HWND owner = GetClipboardOwner();
  const std::string exe =
      owner ? notch::ProcessExe(notch::WindowPid(owner)) : std::string();
  if (!OpenClip(GetHandle())) return;
  std::wstring text;
  if (!IsConcealed()) {
    if (IsClipboardFormatAvailable(CF_UNICODETEXT)) {
      HANDLE h = GetClipboardData(CF_UNICODETEXT);
      if (h && GlobalSize(h) <= kMaxClipBytes * 2) text = ReadClipText();
    } else if (IsClipboardFormatAvailable(CF_HDROP)) {
      if (auto drop = static_cast<HDROP>(GetClipboardData(CF_HDROP))) {
        const UINT n = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
        for (UINT i = 0; i < n && i < 100; ++i) {
          std::wstring p(DragQueryFileW(drop, i, nullptr, 0) + 1, 0);
          p.resize(DragQueryFileW(drop, i, p.data(), (UINT)p.size()));
          text += (text.empty() ? L"" : L"\n") + p;
        }
      }
    }
  }
  // A copy of the bitmap is quick; encoding it must not hold the clipboard.
  HBITMAP image = nullptr;
  if (text.empty() && !clip_dir_.empty() && !IsConcealed() &&
      IsClipboardFormatAvailable(CF_BITMAP))
    if (auto* b = static_cast<HBITMAP>(GetClipboardData(CF_BITMAP)))
      image = static_cast<HBITMAP>(
          CopyImage(b, IMAGE_BITMAP, 0, 0, LR_CREATEDIBSECTION));
  CloseClipboard();
  if (image) {
    const std::wstring out = clip_dir_ + L"\\clip-" +
                             std::to_wstring(GetTickCount64()) + L"-" +
                             std::to_wstring(GetClipboardSequenceNumber()) +
                             L".png";
    std::thread([image, out, exe, hwnd = GetHandle()] {
      CoInitializeEx(nullptr, COINIT_MULTITHREADED);
      auto* c = new ClipImage{out, exe};
      const bool ok = notch::files::SaveBitmapFile(image, out, &c->size);
      DeleteObject(image);
      CoUninitialize();
      if (!ok || !PostMessageW(hwnd, kMsgClipImage, 0, (LPARAM)c)) {
        DeleteFileW(out.c_str());
        delete c;
      }
    }).detach();
    return;
  }
  const std::string utf8 = notch::Narrow(text);
  if (utf8.empty() || utf8.size() > kMaxClipBytes) return;
  Emit("clip", Value(Map{{Key("text"), Value(utf8)},
                         {Key("sourceExe"), Value(exe)}}));
}

bool FlutterWindow::WriteClipboard(const std::wstring& text, bool conceal) {
  if (!OpenClip(GetHandle())) return false;
  EmptyClipboard();
  const size_t bytes = (text.size() + 1) * sizeof(wchar_t);
  HGLOBAL g = GlobalAlloc(GMEM_MOVEABLE, bytes);
  bool ok = false;
  if (g) {
    memcpy(GlobalLock(g), text.c_str(), bytes);
    GlobalUnlock(g);
    ok = SetClipboardData(CF_UNICODETEXT, g) != nullptr;
    if (!ok) GlobalFree(g);
  }
  if (conceal) {
    HGLOBAL flag = GlobalAlloc(GMEM_MOVEABLE | GMEM_ZEROINIT, sizeof(DWORD));
    if (flag && !SetClipboardData(
                    RegisterClipboardFormatW(
                        L"ExcludeClipboardContentFromMonitorProcessing"),
                    flag))
      GlobalFree(flag);
  }
  CloseClipboard();
  own_clip_seq_ = GetClipboardSequenceNumber();
  return ok;
}

void FlutterWindow::Paste(const std::string& text, bool restore) {
  HWND target = actions_.LastWindow();
  restore_text_.reset();
  if (restore && OpenClip(GetHandle())) {
    if (IsClipboardFormatAvailable(CF_UNICODETEXT))
      restore_text_ = ReadClipText();
    CloseClipboard();
  }
  if (!WriteClipboard(notch::Widen(text), restore)) return;
  if (target) {
    SetForegroundWindow(target);
    actions_.PostTask([target] {
      // Wait for the target to be foreground so the keys cannot go elsewhere.
      for (int i = 0; i < 40 && GetForegroundWindow() != target; ++i) Sleep(5);
      if (GetForegroundWindow() == target) {
        Sleep(15);
        notch::Actions::SendKeys("ctrl+v");
      }
    });
  }
  if (restore_text_) SetTimer(GetHandle(), kTimerRestoreClip, 600, nullptr);
}

void FlutterWindow::DragOut() {
  std::vector<LPITEMIDLIST> pidls;
  for (const auto& p : drag_paths_)
    if (LPITEMIDLIST id = ILCreateFromPathW(p.c_str())) pidls.push_back(id);
  drag_paths_.clear();
  if (pidls.empty()) return;
  Microsoft::WRL::ComPtr<IDataObject> data;
  // Full pidls against the desktop folder allow files from many folders.
  LPITEMIDLIST desktop = nullptr;
  SHGetSpecialFolderLocation(nullptr, CSIDL_DESKTOP, &desktop);
  if (SUCCEEDED(SHCreateDataObject(
          desktop, (UINT)pidls.size(),
          const_cast<LPCITEMIDLIST*>(reinterpret_cast<LPITEMIDLIST*>(
              pidls.data())),
          nullptr, IID_PPV_ARGS(&data)))) {
    ReleaseCapture();
    DWORD effect = 0;
    SHDoDragDrop(GetHandle(), data.Get(), nullptr,
                 DROPEFFECT_COPY | DROPEFFECT_LINK, &effect);
    // The drag loop consumed the button release; tell Flutter about it.
    PostMessageW(flutter_controller_->view()->GetNativeWindow(), WM_LBUTTONUP,
                 0, 0);
  }
  CoTaskMemFree(desktop);
  for (auto* id : pidls) ILFree(id);
}

FlutterWindow::Value FlutterWindow::Stats() {
  FILETIME idle, kernel, user;
  GetSystemTimes(&idle, &kernel, &user);
  const auto u64 = [](FILETIME f) {
    return ((ULONGLONG)f.dwHighDateTime << 32) | f.dwLowDateTime;
  };
  const ULONGLONG i = u64(idle), t = u64(kernel) + u64(user);
  double cpu = -1;  // unknown until there are two samples
  if (cpu_total_ && t > cpu_total_)
    cpu = 100.0 * (1.0 - (double)(i - cpu_idle_) / (double)(t - cpu_total_));
  cpu_idle_ = i;
  cpu_total_ = t;
  MEMORYSTATUSEX mem{sizeof(mem)};
  GlobalMemoryStatusEx(&mem);
  SYSTEM_POWER_STATUS p{};
  GetSystemPowerStatus(&p);
  const int battery =
      p.BatteryLifePercent <= 100 ? (int)p.BatteryLifePercent : -1;
  return Value(
      Map{{Key("cpu"), Value(cpu)},
          {Key("ramUsed"), Value((double)(mem.ullTotalPhys - mem.ullAvailPhys))},
          {Key("ramTotal"), Value((double)mem.ullTotalPhys)},
          {Key("battery"), Value(battery)},
          {Key("charging"), Value(p.ACLineStatus == 1)}});
}

FlutterWindow::Value FlutterWindow::TargetWindow() {
  HWND h = actions_.LastWindow();
  if (!h) return Value();
  wchar_t title[256] = L"";
  GetWindowTextW(h, title, ARRAYSIZE(title));
  const DWORD pid = notch::WindowPid(h);
  return Value(Map{{Key("title"), Value(notch::Narrow(title))},
                   {Key("exe"), Value(notch::ProcessExe(pid))},
                   {Key("pid"), Value((int64_t)pid)},
                   {Key("pinned"), Value(notch::Actions::IsPinned(h))},
                   {Key("ghost"), Value(actions_.IsGhost(h))}});
}

FlutterWindow::Map FlutterWindow::DropPoint(POINT p) {
  ScreenToClient(GetHandle(), &p);
  const double k = GetDpiForWindow(GetHandle()) / 96.0;
  return Map{{Key("x"), Value(p.x / k)}, {Key("y"), Value(p.y / k)}};
}

// The work runs on its own thread and answers on this one.
void FlutterWindow::RunLater(
    FileCall call, std::unique_ptr<flutter::MethodResult<Value>> result) {
  std::thread([hwnd = GetHandle(), work = std::move(call.later), sta = call.sta,
               r = result.release()] {
    if (sta) OleInitialize(nullptr);
    auto* d = new Done{
        std::unique_ptr<flutter::MethodResult<Value>>(r), work()};
    if (sta) OleUninitialize();
    if (!PostMessageW(hwnd, kMsgDone, 0, (LPARAM)d)) delete d;
  }).detach();
}

// Brings the player forward, or starts it when it is a packaged app.
void FlutterWindow::OpenPlayer(const std::string& app) {
  struct Find {
    std::string exe;
    HWND hwnd = nullptr;
  } f;
  f.exe = app;
  for (auto& c : f.exe) c = (char)tolower((unsigned char)c);
  if (f.exe.size() > 4 && f.exe.compare(f.exe.size() - 4, 4, ".exe") == 0) {
    EnumWindows(
        [](HWND h, LPARAM lp) -> BOOL {
          auto* f = reinterpret_cast<Find*>(lp);
          if (!IsWindowVisible(h) || GetWindow(h, GW_OWNER) ||
              GetWindowTextLengthW(h) == 0 ||
              notch::ProcessExe(notch::WindowPid(h)) != f->exe)
            return TRUE;
          f->hwnd = h;
          return FALSE;
        },
        reinterpret_cast<LPARAM>(&f));
    if (f.hwnd) {
      if (IsIconic(f.hwnd)) ShowWindowAsync(f.hwnd, SW_RESTORE);
      SetForegroundWindow(f.hwnd);
      return;
    }
  }
  const std::wstring target = L"shell:AppsFolder\\" + notch::Widen(app);
  actions_.PostTask([target] {
    CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    ShellExecuteW(nullptr, nullptr, target.c_str(), nullptr, nullptr,
                  SW_SHOWNORMAL);
    CoUninitialize();
  });
}

void FlutterWindow::OnCall(
    const flutter::MethodCall<Value>& call,
    std::unique_ptr<flutter::MethodResult<Value>> result) {
  const std::string& name = call.method_name();
  static const Map kEmpty;
  const Value* args = call.arguments();
  const Map* mp = args ? std::get_if<Map>(args) : nullptr;
  const Map& m = mp ? *mp : kEmpty;
  const std::string* text = args ? std::get_if<std::string>(args) : nullptr;
  const bool* flag = args ? std::get_if<bool>(args) : nullptr;
  Value out;

  if (name == "setPill") {
    SetPill(m);
  } else if (name == "setDock") {
    out = SetDock(m);
  } else if (name == "beginMove") {
    out = Value(BeginMove(flag && *flag));
  } else if (name == "monitors") {
    out = Monitors();
  } else if (name == "listen") {
    engine_.Listen(flag && *flag);
  } else if (name == "toolLook") {
    tools_dark_ = Flag(m, "dark", true);
    const int c = (int)Num(m, "color", 0x050506);
    tools_caption_ = RGB((c >> 16) & 255, (c >> 8) & 255, c & 255);
    for (auto& [id, w] : tools_) w->SetLook(tools_dark_, tools_caption_);
  } else if (name == "configure") {
    Configure(m);
  } else if (name == "setCaptureExcluded") {
    capture_excluded_ = flag && *flag;
    SetWindowDisplayAffinity(
        GetHandle(), capture_excluded_ ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE);
    stickies_.SetCaptureExcluded(capture_excluded_);
    for (auto& [id, w] : tools_) w->SetCaptureExcluded(capture_excluded_);
  } else if (name == "runAction") {
    if (text) actions_.Post(*text);
  } else if (name == "open") {
    const std::wstring target = notch::Widen(Str(m, "target"));
    actions_.PostTask([target] {
      CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
      ShellExecuteW(nullptr, nullptr, target.c_str(), nullptr, nullptr,
                    SW_SHOWNORMAL);
      CoUninitialize();
    });
  } else if (name == "paste") {
    Paste(Str(m, "text"), Flag(m, "restore"));
  } else if (name == "setClipboard") {
    if (text) WriteClipboard(notch::Widen(*text), false);
  } else if (name == "setClipboardStickies") {
    // Stickies JSON, coloured HTML and plain text at once (stickies.live).
    if (mp && OpenClip(GetHandle())) {
      EmptyClipboard();
      const std::wstring t = notch::Widen(Str(m, "text"));
      SetClipBytes(CF_UNICODETEXT, t.c_str(), (t.size() + 1) * sizeof(wchar_t));
      const std::string html = ClipHtml(Str(m, "html"));
      SetClipBytes(RegisterClipboardFormatW(L"HTML Format"), html.c_str(),
                   html.size() + 1);
      const std::string json = Str(m, "json");
      SetClipBytes(RegisterClipboardFormatW(L"application/vnd.stickies+json"),
                   json.c_str(), json.size() + 1);
      CloseClipboard();
      own_clip_seq_ = GetClipboardSequenceNumber();
    }
  } else if (name == "readStickies") {
    Map r;
    if (OpenClip(GetHandle())) {
      r[Key("json")] = Value(ReadClipBytes(
          RegisterClipboardFormatW(L"application/vnd.stickies+json")));
      r[Key("html")] = Value(ReadClipBytes(RegisterClipboardFormatW(L"HTML Format")));
      r[Key("text")] = Value(notch::Narrow(ReadClipText()));
      CloseClipboard();
    }
    out = Value(r);
  } else if (name == "watchClipboard") {
    const bool on = flag && *flag;
    if (on != clipboard_on_) {
      if (on)
        AddClipboardFormatListener(GetHandle());
      else
        RemoveClipboardFormatListener(GetHandle());
      clipboard_on_ = on;
    }
  } else if (name == "watchMedia") {
    if (flag && *flag)
      media_.Start(GetHandle());
    else
      media_.Stop();
  } else if (name == "mediaSeek") {
    if (args) media_.Seek(args->LongValue());
  } else if (name == "audioState") {
    float v = 0;
    bool muted = false;
    audio_.Get(&v, &muted);
    out = Value(Map{{Key("volume"), Value((double)v)},
                    {Key("muted"), Value(muted)},
                    {Key("micMuted"), Value(audio_.MicMuted())}});
  } else if (name == "setVolume") {
    if (auto* d = args ? std::get_if<double>(args) : nullptr)
      audio_.SetVolume((float)*d);
  } else if (name == "setMute") {
    audio_.SetMute(flag && *flag);
  } else if (name == "setMicMute") {
    audio_.SetMicMute(flag && *flag);
    Emit("mic", Value(Map{{Key("muted"), Value(audio_.MicMuted())}}));
  } else if (name == "audioSessions") {
    EncodableList list;
    for (const auto& s : audio_.Sessions())
      list.push_back(Value(Map{{Key("pid"), Value((int64_t)s.pid)},
                               {Key("name"), Value(s.name)},
                               {Key("volume"), Value((double)s.volume)},
                               {Key("muted"), Value(s.muted)}}));
    out = Value(list);
  } else if (name == "setSession") {
    audio_.SetSession((DWORD)Num(m, "pid"), (float)Num(m, "volume"),
                      Flag(m, "muted"));
  } else if (name == "stats") {
    out = Stats();
  } else if (name == "keepAwake") {
    SetThreadExecutionState(
        flag && *flag
            ? ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED
            : ES_CONTINUOUS);
  } else if (name == "dragOut") {
    drag_paths_.clear();
    if (auto* l = args ? std::get_if<EncodableList>(args) : nullptr)
      for (const auto& v : *l)
        if (auto* s = std::get_if<std::string>(&v))
          drag_paths_.push_back(notch::Widen(*s));
    PostMessageW(GetHandle(), kMsgDragOut, 0, 0);  // after this reply
  } else if (name == "targetWindow") {
    out = TargetWindow();
  } else if (name == "killTarget") {
    out = Value(notch::Actions::KillProcess((DWORD)Num(m, "pid")));
  } else if (name == "hookStats") {
    const auto s = engine_.Stats();
    out = Value(Map{{Key("count"), Value((int64_t)s.count)},
                    {Key("p99us"), Value(s.p99_us)},
                    {Key("maxus"), Value(s.max_us)}});
  } else if (name == "syncStickies") {
    SyncStickies(m);
  } else if (name == "stickyArea") {
    out = StickyArea();
  } else if (name == "commitStickies") {
    stickies_.Commit();
  } else if (name == "raiseStickies") {
    stickies_.Raise();
  } else if (name == "editSticky") {
    if (text) stickies_.Edit(*text);
  } else if (name == "openWindow") {
    OpenTool(m);
  } else if (name == "closeWindow") {
    if (text) CloseTool(*text);
  } else if (name == "postWindow") {
    const auto it = tools_.find(Str(m, "id"));
    if (it != tools_.end()) it->second->Post(Str(m, "data"));
  } else if (name == "mediaCommand") {
    if (text) media_.Command(*text);
  } else if (name == "openPlayer") {
    if (text) OpenPlayer(*text);
  } else if (name == "clipImages") {
    clip_dir_ = text ? notch::Widen(*text) : std::wstring();
    if (!clip_dir_.empty()) CreateDirectoryW(clip_dir_.c_str(), nullptr);
  } else if (name == "pasteImage") {
    HWND target = actions_.LastWindow();
    if (text && notch::files::LoadClipboardImage(GetHandle(),
                                                 notch::Widen(*text))) {
      own_clip_seq_ = GetClipboardSequenceNumber();
      if (Flag(m, "copyOnly") || !target) {
        out = Value(true);
      } else {
        SetForegroundWindow(target);
        actions_.PostTask([target] {
          for (int i = 0; i < 40 && GetForegroundWindow() != target; ++i)
            Sleep(5);
          if (GetForegroundWindow() == target) {
            Sleep(15);
            notch::Actions::SendKeys("ctrl+v");
          }
        });
        out = Value(true);
      }
    } else {
      out = Value(false);
    }
  } else if (name == "copyImage") {
    const bool ok = text && notch::files::LoadClipboardImage(
                                GetHandle(), notch::Widen(*text));
    if (ok) own_clip_seq_ = GetClipboardSequenceNumber();
    out = Value(ok);
  } else if (name == "ambient") {
    std::vector<std::string> sounds;
    if (const auto* p = Find(m, "sounds"))
      if (const auto* l = std::get_if<EncodableList>(p))
        for (const auto& v : *l)
          if (const auto* q = std::get_if<std::string>(&v))
            sounds.push_back(*q);
    out = Value(ambient_.Play(sounds, (float)Num(m, "volume", .3)));
  } else if (name == "snapPreview") {
    RECT r;
    const std::string zone = Str(m, "zone");
    if (!zone.empty() &&
        notch::Actions::ZoneRect(actions_.LastWindow(), zone, &r)) {
      const int c = (int)Num(m, "color", 0xFF9F45);
      preview_.Show(r, RGB((c >> 16) & 255, (c >> 8) & 255, c & 255));
    } else {
      preview_.Hide();
    }
  } else if (name == "quit") {
    result->Success();
    PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
    return;
  } else {
    FileCall f;
    if (!HandleFileCall(name, m, args, GetHandle(), &f)) {
      result->NotImplemented();
    } else if (f.value) {
      result->Success(*f.value);
    } else {
      RunLater(std::move(f), std::move(result));
    }
    return;
  }
  result->Success(out);
}

void FlutterWindow::SyncStickies(const Map& m) {
  std::vector<uint32_t> palette;
  if (const auto* p = Find(m, "palette"))
    if (const auto* l = std::get_if<EncodableList>(p))
      for (const auto& v : *l) palette.push_back((uint32_t)v.LongValue());
  std::vector<std::wstring> names;
  if (const auto* p = Find(m, "names"))
    if (const auto* l = std::get_if<EncodableList>(p))
      for (const auto& v : *l)
        if (const auto* s = std::get_if<std::string>(&v))
          names.push_back(notch::Widen(*s));
  std::vector<notch::StickySpec> specs;
  if (const auto* p = Find(m, "items"))
    if (const auto* l = std::get_if<EncodableList>(p))
      for (const auto& v : *l) {
        const auto* i = std::get_if<Map>(&v);
        if (!i) continue;
        notch::StickySpec s;
        s.model.id = Str(*i, "id");
        s.model.text = notch::Widen(Str(*i, "text"));
        s.model.title = notch::Widen(Str(*i, "title"));
        s.model.color = (int)Num(*i, "c");
        s.model.style = (int)Num(*i, "style");
        s.model.w = (float)Num(*i, "w", 220);
        s.model.h = (float)Num(*i, "h", 180);
        s.model.folded = Flag(*i, "folded");
        s.model.top = Flag(*i, "top");
        s.x = (int)Num(*i, "x");
        s.y = (int)Num(*i, "y");
        specs.push_back(std::move(s));
      }
  stickies_.Sync(specs, palette, names);
}

FlutterWindow::Value FlutterWindow::StickyArea() {
  HMONITOR mon = MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(mon, &mi);
  const RECT& r = mi.rcWork;
  return Value(Map{{Key("x"), Value((double)r.left)},
                   {Key("y"), Value((double)r.top)},
                   {Key("w"), Value((double)(r.right - r.left))},
                   {Key("h"), Value((double)(r.bottom - r.top))},
                   {Key("scale"),
                    Value(FlutterDesktopGetDpiForMonitor(mon) / 96.0)}});
}

void FlutterWindow::OpenTool(const Map& m) {
  const std::string id = Str(m, "id");
  const auto it = tools_.find(id);
  if (it != tools_.end()) {
    it->second->BringForward();
    return;
  }
  auto w = std::make_unique<ToolWindow>(id);
  w->on_message = [this, id](const std::string& data) {
    Emit("window", Value(Map{{Key("id"), Value(id)},
                             {Key("event"), Value(std::string("message"))},
                             {Key("data"), Value(data)}}));
  };
  // Deferred, so the window is not deleted inside its own message.
  w->on_close = [this, id] {
    auto* p = new std::string(id);
    if (!PostMessageW(GetHandle(), kMsgToolClosed, 0, (LPARAM)p)) delete p;
  };
  w->run_later = [this](FileCall f, auto result) {
    RunLater(std::move(f), std::move(result));
  };
  ToolWindow::Options o;
  o.w = Num(m, "w", 800);
  o.h = Num(m, "h", 560);
  o.min_w = Num(m, "minW", 520);
  o.min_h = Num(m, "minH", 360);
  o.borderless = Flag(m, "borderless");
  o.top = Flag(m, "top");
  if (!w->Open(notch::Widen(Str(m, "title")), o)) {
    Emit("window", Value(Map{{Key("id"), Value(id)},
                             {Key("event"), Value(std::string("closed"))}}));
    return;
  }
  w->SetLook(tools_dark_, tools_caption_);
  if (capture_excluded_) w->SetCaptureExcluded(true);
  tools_[id] = std::move(w);
}

void FlutterWindow::CloseTool(const std::string& id) {
  if (!tools_.erase(id)) return;
  Emit("window", Value(Map{{Key("id"), Value(id)},
                           {Key("event"), Value(std::string("closed"))}}));
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    RevokeDragDrop(GetHandle());
    APPBARDATA bar{sizeof(bar), GetHandle(), kMsgAppBar};
    SHAppBarMessage(ABM_REMOVE, &bar);
    TrayIcon(GetHandle(), NIM_DELETE);
    ambient_.Stop();
    preview_.Hide();
    tools_.clear();
    stickies_.Clear();
    engine_.Stop();
    media_.Stop();
    actions_.Stop();
    audio_.Stop();
    channel_ = nullptr;
    flutter_controller_ = nullptr;
  }
  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_MOUSEACTIVATE && !focused_) return MA_NOACTIVATE;
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) return *result;
  }

  if (message == WM_COPYDATA) {
    const auto* cds = reinterpret_cast<const COPYDATASTRUCT*>(lparam);
    if (cds && cds->dwData == kArgsMagic && cds->lpData) {
      const std::string s((const char*)cds->lpData, cds->cbData);
      flutter::EncodableList args;
      size_t from = 0;
      for (size_t at; (at = s.find('\n', from)) != std::string::npos;
           from = at + 1)
        if (at > from) args.push_back(Value(s.substr(from, at - from)));
      Emit("args", Value(Map{{Key("args"), Value(args)}}));
      return TRUE;
    }
  }
  if (message == kTaskbarCreated) {
    TrayIcon(hwnd, NIM_ADD);
    return 0;
  }
  switch (message) {
    case kMsgTray:
      if (lparam == WM_LBUTTONUP) {
        Emit("tray", Value(Map{{Key("cmd"), Value(std::string("open"))}}));
      } else if (lparam == WM_RBUTTONUP) {
        HMENU menu = CreatePopupMenu();
        AppendMenuW(menu, MF_STRING, kTrayOpen, L"Open Notch");
        AppendMenuW(menu, MF_STRING, kTraySettings, L"Settings");
        AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
        AppendMenuW(menu, MF_STRING, kTrayQuit, L"Quit Notch");
        POINT p;
        GetCursorPos(&p);
        SetForegroundWindow(hwnd);  // so the menu closes when clicked away
        const UINT cmd = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON,
                                        p.x, p.y, 0, hwnd, nullptr);
        DestroyMenu(menu);
        const char* name = cmd == kTrayOpen       ? "open"
                           : cmd == kTraySettings ? "settings"
                           : cmd == kTrayQuit     ? "quit"
                                                  : nullptr;
        if (name) Emit("tray", Value(Map{{Key("cmd"), Value(std::string(name))}}));
      }
      return 0;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_NCCALCSIZE:
      if (wparam) return 0;
      break;
    case WM_DISPLAYCHANGE:
    case WM_DPICHANGED:
      PlaceWindow();
      ApplyPill();
      engine_.RefreshMonitors();
      stickies_.EnsureVisible();
      Emit("dock", Value(DockState()));
      Emit("display");
      return 0;
    case WM_SETTINGCHANGE:
      // The taskbar moved, or Windows changed its colours.
      if (wparam == SPI_SETWORKAREA) {
        PlaceWindow();
        ApplyPill();
        Emit("dock", Value(DockState()));
      } else if (lparam && wcscmp(reinterpret_cast<const wchar_t*>(lparam),
                                  L"ImmersiveColorSet") == 0) {
        Emit("look");
      }
      break;
    case kMsgAppBar:
      if (wparam == ABN_FULLSCREENAPP) {
        full_ = lparam != 0;
        ShowPill();
      }
      return 0;
    case notch::InputEngine::kMsgForeground:
      Follow();
      return 0;
    case notch::InputEngine::kMsgTrigger: {
      std::unique_ptr<std::string> p(reinterpret_cast<std::string*>(lparam));
      Emit("trigger", Value(Map{{Key("id"), Value(*p)}}));
      return 0;
    }
    case WM_HOTKEY:
      if (wparam == kHotkeyLauncher) MainAction("ui:launcher");
      return 0;
    case WM_CLIPBOARDUPDATE:
      OnClipboard();
      return 0;
    case WM_TIMER:
      if (wparam == kTimerMove) MoveTick();
      if (wparam == kTimerRestoreClip) {
        KillTimer(hwnd, kTimerRestoreClip);
        // Leave the clipboard alone if anything else was copied meanwhile.
        if (restore_text_ && GetClipboardSequenceNumber() == own_clip_seq_)
          WriteClipboard(*restore_text_, false);
        restore_text_.reset();
      }
      return 0;
    case kMsgDone: {
      std::unique_ptr<Done> d(reinterpret_cast<Done*>(lparam));
      d->result->Success(d->value);
      return 0;
    }
    case kMsgClipImage: {
      std::unique_ptr<ClipImage> c(reinterpret_cast<ClipImage*>(lparam));
      Emit("clip", Value(Map{{Key("image"), Value(notch::Narrow(c->path))},
                             {Key("w"), Value((int)c->size.cx)},
                             {Key("h"), Value((int)c->size.cy)},
                             {Key("sourceExe"), Value(c->exe)}}));
      return 0;
    }
    case WM_POWERBROADCAST:
      EmitPower();
      break;
    case WM_WTSSESSION_CHANGE:
      engine_.ResetState();
      break;
    case WM_ACTIVATE:
      if (LOWORD(wparam) == WA_INACTIVE) {
        if (focused_) Emit("collapse");
        return 0;
      }
      break;
    case notch::InputEngine::kMsgHover:
      if (lparam && wparam)
        Emit("dragOver");
      else
        Emit("hover", Value(Map{{Key("inside"), Value(lparam != 0)}}));
      return 0;
    case notch::InputEngine::kMsgCaps:
      Emit("caps", Value(Map{{Key("on"), Value(wparam != 0)}}));
      return 0;
    case notch::Audio::kMsgVolume:
      EmitVolume();
      return 0;
    case notch::Audio::kMsgDevice:
      audio_.Rebind();
      EmitVolume();
      return 0;
    case notch::Media::kMsg: {
      std::unique_ptr<notch::MediaInfo> i(
          reinterpret_cast<notch::MediaInfo*>(lparam));
      if (i->has) {
        Map m{{Key("title"), Value(notch::Narrow(i->title))},
              {Key("artist"), Value(notch::Narrow(i->artist))},
              {Key("album"), Value(notch::Narrow(i->album))},
              {Key("app"), Value(notch::Narrow(i->app))},
              {Key("shuffle"), Value(i->shuffle)},
              {Key("repeat"), Value(i->repeat)},
              {Key("playing"), Value(i->playing)},
              {Key("position"), Value(i->position_ms)},
              {Key("duration"), Value(i->duration_ms)},
              {Key("canSeek"), Value(i->can_seek)}};
        if (i->new_art) m[Key("art")] = Value(i->art);
        Emit("media", Value(m));
      } else {
        Emit("media");
      }
      return 0;
    }
    case kMsgMainAction: {
      std::unique_ptr<std::string> a(reinterpret_cast<std::string*>(lparam));
      MainAction(*a);
      return 0;
    }
    case kMsgToolClosed: {
      std::unique_ptr<std::string> id(reinterpret_cast<std::string*>(lparam));
      CloseTool(*id);
      return 0;
    }
    case kMsgDragOut:
      DragOut();
      return 0;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
