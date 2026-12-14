#include "actions.h"

#include <dwmapi.h>

#include <algorithm>
#include <vector>

#include "util.h"

namespace notch {

void Actions::Start() {
  thread_ = std::thread([this] { Loop(); });
}

void Actions::Stop() {
  {
    std::lock_guard<std::mutex> l(mu_);
    stop_ = true;
  }
  cv_.notify_all();
  if (thread_.joinable()) thread_.join();

  std::lock_guard<std::mutex> l(state_mu_);
  for (HWND h : pinned_)
    if (IsWindow(h))
      SetWindowPos(h, HWND_NOTOPMOST, 0, 0, 0, 0,
                   SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE |
                       SWP_ASYNCWINDOWPOS);
  for (const auto& g : ghosts_) {
    if (!IsWindow(g.first)) continue;
    SetLayeredWindowAttributes(g.first, 0, g.second.alpha, LWA_ALPHA);
    if (!(g.second.ex_style & WS_EX_LAYERED))
      SetWindowLongPtrW(g.first, GWL_EXSTYLE,
                        GetWindowLongPtrW(g.first, GWL_EXSTYLE) &
                            ~static_cast<LONG_PTR>(WS_EX_LAYERED));
  }
  pinned_.clear();
  ghosts_.clear();
}

void Actions::PostTask(std::function<void()> task) {
  {
    std::lock_guard<std::mutex> l(mu_);
    if (queue_.size() > 64) return;  // drop rather than lag behind the user
    queue_.push_back(std::move(task));
  }
  cv_.notify_one();
}

void Actions::Post(std::string action, HWND target) {
  if (action.empty()) return;
  PostTask([this, a = std::move(action), target] { Run(a, target); });
}

void Actions::Loop() {
  for (;;) {
    std::function<void()> task;
    {
      std::unique_lock<std::mutex> l(mu_);
      cv_.wait(l, [this] { return stop_ || !queue_.empty(); });
      if (stop_) return;
      task = std::move(queue_.front());
      queue_.pop_front();
    }
    task();
  }
}

void Actions::SetLastWindow(HWND h) {
  std::lock_guard<std::mutex> l(state_mu_);
  last_ = h;
}

HWND Actions::LastWindow() {
  std::lock_guard<std::mutex> l(state_mu_);
  return last_ && IsWindow(last_) ? last_ : nullptr;
}

bool Actions::IsPinned(HWND h) {
  return (GetWindowLongPtrW(h, GWL_EXSTYLE) & WS_EX_TOPMOST) != 0;
}

bool Actions::IsGhost(HWND h) {
  std::lock_guard<std::mutex> l(state_mu_);
  const auto it = alpha_.find(h);
  return it != alpha_.end() && it->second < 255;
}

namespace {

WORD VkOf(const std::string& k) {
  static const std::map<std::string, int> kNamed = {
      {"ctrl", VK_CONTROL},
      {"alt", VK_MENU},
      {"shift", VK_SHIFT},
      {"win", VK_LWIN},
      {"tab", VK_TAB},
      {"esc", VK_ESCAPE},
      {"enter", VK_RETURN},
      {"space", VK_SPACE},
      {"left", VK_LEFT},
      {"right", VK_RIGHT},
      {"up", VK_UP},
      {"down", VK_DOWN},
      {"home", VK_HOME},
      {"end", VK_END},
      {"delete", VK_DELETE},
      {"back", VK_BACK},
      {"pageup", VK_PRIOR},
      {"pagedown", VK_NEXT},
      {"printscreen", VK_SNAPSHOT},
      {"browserback", VK_BROWSER_BACK},
      {"browserforward", VK_BROWSER_FORWARD}};
  const auto it = kNamed.find(k);
  if (it != kNamed.end()) return (WORD)it->second;
  if (k.size() == 1) {
    const SHORT s = VkKeyScanA(k[0]);
    return s == -1 ? (WORD)0 : (WORD)(s & 0xFF);
  }
  if (k.size() >= 2 && k[0] == 'f') {
    const int n = atoi(k.c_str() + 1);
    if (n >= 1 && n <= 24) return (WORD)(VK_F1 + n - 1);
  }
  return 0;
}

bool IsExtended(WORD vk) {
  switch (vk) {
    case VK_LEFT:
    case VK_RIGHT:
    case VK_UP:
    case VK_DOWN:
    case VK_HOME:
    case VK_END:
    case VK_DELETE:
    case VK_PRIOR:
    case VK_NEXT:
    case VK_LWIN:
    case VK_SNAPSHOT:
    case VK_MEDIA_PLAY_PAUSE:
    case VK_MEDIA_NEXT_TRACK:
    case VK_MEDIA_PREV_TRACK:
    case VK_BROWSER_BACK:
    case VK_BROWSER_FORWARD:
      return true;
  }
  return false;
}

INPUT KeyInput(WORD vk, bool up) {
  INPUT i{};
  i.type = INPUT_KEYBOARD;
  i.ki.wVk = vk;
  i.ki.wScan = (WORD)MapVirtualKeyW(vk, MAPVK_VK_TO_VSC);
  i.ki.dwFlags =
      (up ? KEYEVENTF_KEYUP : 0) | (IsExtended(vk) ? KEYEVENTF_EXTENDEDKEY : 0);
  i.ki.dwExtraInfo = kInputTag;
  return i;
}

void Tap(WORD vk) {
  INPUT in[2] = {KeyInput(vk, false), KeyInput(vk, true)};
  SendInput(2, in, sizeof(INPUT));
}

}  // namespace

void Actions::SendKeys(const std::string& combo) {
  std::vector<WORD> keys;
  size_t pos = 0;
  while (pos <= combo.size()) {
    size_t next = combo.find('+', pos);
    if (next == std::string::npos) next = combo.size();
    const WORD vk = VkOf(combo.substr(pos, next - pos));
    if (!vk) return;  // never send a partial combination
    keys.push_back(vk);
    pos = next + 1;
  }
  std::vector<INPUT> in;
  for (WORD k : keys) in.push_back(KeyInput(k, false));
  for (auto it = keys.rbegin(); it != keys.rend(); ++it)
    in.push_back(KeyInput(*it, true));
  SendInput((UINT)in.size(), in.data(), sizeof(INPUT));
}

void Actions::Run(const std::string& action, HWND target) {
  const size_t colon = action.find(':');
  if (colon == std::string::npos) return;
  const std::string kind = action.substr(0, colon);
  const std::string arg = action.substr(colon + 1);
  if (kind == "keys") {
    SendKeys(arg);
  } else if (kind == "media") {
    Tap(arg == "next"   ? (WORD)VK_MEDIA_NEXT_TRACK
        : arg == "prev" ? (WORD)VK_MEDIA_PREV_TRACK
                        : (WORD)VK_MEDIA_PLAY_PAUSE);
  } else if (kind == "desktop") {
    SendKeys(arg == "next"       ? "ctrl+win+right"
             : arg == "prev"     ? "ctrl+win+left"
             : arg == "taskview" ? "win+tab"
                                 : "win+d");
  } else if (kind == "sys") {
    if (arg == "lock") LockWorkStation();
  } else if (kind == "window") {
    HWND h = target && IsWindow(target) ? target : LastWindow();
    if (h && !IsShellWindow(h) && WindowPid(h) != GetCurrentProcessId())
      Window(arg, h);
  } else if (to_main) {
    to_main(action);
  }
}

void Actions::Window(const std::string& op, HWND h) {
  if (op == "pin") {
    const bool on = !IsPinned(h);
    SetWindowPos(h, on ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS);
    std::lock_guard<std::mutex> l(state_mu_);
    if (on)
      pinned_.insert(h);
    else
      pinned_.erase(h);
  } else if (op == "ghost") {
    Ghost(h, IsGhost(h) ? 255 : 150);
  } else if (op == "ghost-up" || op == "ghost-down") {
    int a = 255;
    {
      std::lock_guard<std::mutex> l(state_mu_);
      const auto it = alpha_.find(h);
      if (it != alpha_.end()) a = it->second;
    }
    Ghost(h, std::clamp(a + (op == "ghost-up" ? 15 : -15), 60, 255));
  } else if (op == "min") {
    ShowWindowAsync(h, SW_MINIMIZE);
  } else if (op == "max") {
    ShowWindowAsync(h, IsZoomed(h) ? SW_RESTORE : SW_MAXIMIZE);
  } else if (op == "close") {
    PostMessageW(h, WM_SYSCOMMAND, SC_CLOSE, 0);
  } else if (op.rfind("zone:", 0) == 0) {
    Zone(h, op.substr(5));
  } else {
    Snap(h, op);
  }
}

void Actions::Ghost(HWND h, int alpha) {
  const LONG_PTR ex = GetWindowLongPtrW(h, GWL_EXSTYLE);
  std::lock_guard<std::mutex> l(state_mu_);
  if (!ghosts_.count(h)) {
    Saved s{ex, 255, 0};
    // A per-pixel layered window cannot be made uniformly transparent.
    if ((ex & WS_EX_LAYERED) &&
        !GetLayeredWindowAttributes(h, nullptr, &s.alpha, &s.flags))
      return;
    if ((ex & WS_EX_LAYERED) && !(s.flags & LWA_ALPHA)) s.alpha = 255;
    ghosts_[h] = s;
  }
  if (!(ex & WS_EX_LAYERED))
    SetWindowLongPtrW(h, GWL_EXSTYLE, ex | WS_EX_LAYERED);
  SetLayeredWindowAttributes(h, 0, (BYTE)alpha, LWA_ALPHA);
  alpha_[h] = alpha;
}

bool Actions::ZoneRect(HWND h, const std::string& zone, RECT* out) {
  int x = 0, y = 0, w = 0, ht = 0;
  if (!h || sscanf_s(zone.c_str(), "%d,%d,%d,%d", &x, &y, &w, &ht) != 4 ||
      x < 0 || y < 0 || w < 100 || ht < 100 || x + w > 1000 || y + ht > 1000)
    return false;
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi);
  const RECT a = mi.rcWork;
  const LONG aw = a.right - a.left, ah = a.bottom - a.top;
  *out = {a.left + MulDiv(aw, x, 1000), a.top + MulDiv(ah, y, 1000),
          a.left + MulDiv(aw, x + w, 1000), a.top + MulDiv(ah, y + ht, 1000)};
  return true;
}

void Actions::Zone(HWND h, const std::string& zone) {
  if (IsZoomed(h) || IsIconic(h)) ShowWindow(h, SW_RESTORE);
  RECT r, outer{}, frame{};
  if (!ZoneRect(h, zone, &r)) return;
  GetWindowRect(h, &outer);
  if (FAILED(DwmGetWindowAttribute(h, DWMWA_EXTENDED_FRAME_BOUNDS, &frame,
                                   sizeof(frame))))
    frame = outer;
  r.left += outer.left - frame.left;
  r.top += outer.top - frame.top;
  r.right += outer.right - frame.right;
  r.bottom += outer.bottom - frame.bottom;
  SetWindowPos(h, nullptr, r.left, r.top, r.right - r.left, r.bottom - r.top,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS);
}

void Actions::Snap(HWND h, const std::string& side) {
  if (IsZoomed(h) || IsIconic(h)) ShowWindow(h, SW_RESTORE);
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mi);
  const RECT w = mi.rcWork;
  RECT outer{}, frame{};
  GetWindowRect(h, &outer);
  if (FAILED(DwmGetWindowAttribute(h, DWMWA_EXTENDED_FRAME_BOUNDS, &frame,
                                   sizeof(frame))))
    frame = outer;
  const LONG mx = (w.left + w.right) / 2, my = (w.top + w.bottom) / 2;
  RECT r = w;
  if (side == "left") {
    r.right = mx;
  } else if (side == "right") {
    r.left = mx;
  } else if (side == "top") {
    r.bottom = my;
  } else if (side == "bottom") {
    r.top = my;
  } else if (side == "center") {
    const LONG fw = frame.right - frame.left, fh = frame.bottom - frame.top;
    r.left = mx - fw / 2;
    r.top = std::max(w.top, my - fh / 2);
    r.right = r.left + fw;
    r.bottom = r.top + fh;
  } else {
    return;
  }
  // Compensate for the invisible resize border.
  r.left += outer.left - frame.left;
  r.top += outer.top - frame.top;
  r.right += outer.right - frame.right;
  r.bottom += outer.bottom - frame.bottom;
  SetWindowPos(h, nullptr, r.left, r.top, r.right - r.left, r.bottom - r.top,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_ASYNCWINDOWPOS |
                   (side == "center" ? SWP_NOSIZE : 0));
}

bool Actions::KillProcess(DWORD pid) {
  static const std::set<std::string> kProtected = {
      "explorer.exe",        "csrss.exe",
      "winlogon.exe",        "wininit.exe",
      "services.exe",        "lsass.exe",
      "smss.exe",            "svchost.exe",
      "dwm.exe",             "sihost.exe",
      "fontdrvhost.exe",     "ctfmon.exe",
      "taskhostw.exe",       "startmenuexperiencehost.exe",
      "searchhost.exe",      "shellexperiencehost.exe",
      "runtimebroker.exe",   "applicationframehost.exe"};
  if (pid <= 4 || pid == GetCurrentProcessId()) return false;
  const std::string exe = ProcessExe(pid);
  if (exe.empty() || kProtected.count(exe)) return false;
  HANDLE h = OpenProcess(PROCESS_TERMINATE | PROCESS_QUERY_LIMITED_INFORMATION,
                         FALSE, pid);
  if (!h) return false;
  BOOL critical = FALSE;
  const bool ok = IsProcessCritical(h, &critical) && !critical &&
                  TerminateProcess(h, 1);
  CloseHandle(h);
  return ok;
}

}  // namespace notch
