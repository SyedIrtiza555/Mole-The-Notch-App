#include "stickies.h"

#include <commctrl.h>
#include <dwmapi.h>
#include <windowsx.h>

#include <algorithm>
#include <cmath>
#include <set>

namespace notch {
namespace {

constexpr wchar_t kClass[] = L"NotchSticky";
constexpr UINT_PTR kTimerText = 1;
constexpr UINT kMsgEndEdit = WM_APP + 1;
constexpr int kEditId = 10;
enum MenuId { kMenuOpen = 1, kMenuPin, kMenuFold, kMenuUnpin, kMenuColor = 50 };

std::wstring Crlf(const std::wstring& s) {
  std::wstring out;
  for (const wchar_t c : s) {
    if (c == L'\n') out += L'\r';
    out += c;
  }
  return out;
}

std::wstring Lf(std::wstring s) {
  s.erase(std::remove(s.begin(), s.end(), L'\r'), s.end());
  return s;
}

}  // namespace

Stickies::~Stickies() {
  Clear();
  if (edit_brush_) DeleteObject(edit_brush_);
}

float Stickies::Scale(const Sticky& s) {
  return GetDpiForWindow(s.hwnd) / 96.f;
}

uint32_t Stickies::Paper(const Sticky& s) const {
  if (palette_.empty()) return 0xFFE066;
  return palette_[std::clamp(s.model.color, 0, (int)palette_.size() - 1)];
}

void Stickies::Sync(const std::vector<StickySpec>& specs,
                    const std::vector<uint32_t>& palette,
                    const std::vector<std::wstring>& names) {
  const bool recolor = palette != palette_;
  palette_ = palette;
  names_ = names;
  std::set<std::string> keep;
  for (const auto& spec : specs) keep.insert(spec.model.id);
  for (auto it = items_.begin(); it != items_.end();) {
    if (keep.count(it->first)) {
      ++it;
      continue;
    }
    const auto gone = std::move(it->second);
    it = items_.erase(it);
    PushText(*gone);
    gone->edit = nullptr;
    DestroyWindow(gone->hwnd);
    if (gone->font) DeleteObject(gone->font);
  }
  if (specs.empty() || !painter_.Init()) return;

  for (const auto& spec : specs) {
    const auto it = items_.find(spec.model.id);
    if (it == items_.end()) {
      Create(spec);
      continue;
    }
    Sticky& s = *it->second;
    // A drag or an edit in progress wins over an echo of older state.
    const bool held = s.press != StickyHit::kNone;
    StickyModel m = spec.model;
    if (held) {
      m.w = s.model.w;
      m.h = s.model.h;
    }
    if (s.edit) m.text = s.model.text;
    const bool top = m.top != s.model.top;
    const bool fold = m.folded != s.model.folded;
    const bool size = m.w != s.model.w || m.h != s.model.h || fold;
    const bool color = m.color != s.model.color || recolor;
    const bool paint = color || size || top ||
                       m.style != s.model.style || m.text != s.model.text ||
                       m.title != s.model.title;
    if (fold && m.folded) {
      EndEdit(s);
      s.state.picking = false;
    }
    if (m.title != s.model.title)
      SetWindowTextW(s.hwnd, m.title.c_str());
    s.model = m;
    if (!held) Place(s, spec.x, spec.y);
    if (top) SetTop(s);
    if (size) Tips(s);
    if (color && s.edit) InvalidateRect(s.edit, nullptr, TRUE);
    if (paint) InvalidateRect(s.hwnd, nullptr, FALSE);
  }
}

bool Stickies::Create(const StickySpec& spec) {
  static const bool registered = [] {
    WNDCLASSEXW wc{sizeof(wc)};
    wc.style = CS_DBLCLKS | CS_DROPSHADOW;
    wc.lpfnWndProc = Proc;
    wc.hInstance = GetModuleHandleW(nullptr);
    wc.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    wc.lpszClassName = kClass;
    return RegisterClassExW(&wc) != 0;
  }();
  if (!registered) return false;

  auto owned = std::make_unique<Sticky>();
  Sticky& s = *owned;
  s.owner = this;
  s.model = spec.model;
  items_[spec.model.id] = std::move(owned);
  s.hwnd = CreateWindowExW(
      WS_EX_TOOLWINDOW | (s.model.top ? WS_EX_TOPMOST : 0), kClass,
      s.model.title.c_str(), WS_POPUP | WS_CLIPCHILDREN, spec.x, spec.y, 10, 10,
      nullptr, nullptr, GetModuleHandleW(nullptr), &s);
  if (!s.hwnd) {
    items_.erase(spec.model.id);
    return false;
  }
  const DWORD round = 2;  // DWMWCP_ROUND
  DwmSetWindowAttribute(s.hwnd, 33, &round, sizeof(round));
  if (capture_excluded_)
    SetWindowDisplayAffinity(s.hwnd, WDA_EXCLUDEFROMCAPTURE);
  Place(s, spec.x, spec.y);
  ShowWindow(s.hwnd, SW_SHOWNOACTIVATE);
  return true;
}

// Keeps a sticky reachable even after a monitor is unplugged.
void Stickies::Place(Sticky& s, int x, int y) {
  const float k = Scale(s);
  const int w = (int)std::lround(s.model.w * k);
  const int h = (int)std::lround(StickyPainter::Height(s.model) * k);
  RECT r{x, y, x + w, y + h};
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(MonitorFromRect(&r, MONITOR_DEFAULTTONEAREST), &mi);
  const RECT& a = mi.rcWork;
  const int keep = (int)(48 * k);
  x = std::clamp(x, (int)a.left - w + keep, (int)a.right - keep);
  y = std::clamp(y, (int)a.top,
                 std::max((int)a.top, (int)a.bottom - (int)(kStickyFolded * k)));
  RECT now;
  GetWindowRect(s.hwnd, &now);
  if (now.left == x && now.top == y && now.right - x == w &&
      now.bottom - y == h)
    return;
  SetWindowPos(s.hwnd, nullptr, x, y, w, h,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOOWNERZORDER);
  FitEdit(s);
}

void Stickies::SetTop(Sticky& s) {
  SetWindowPos(s.hwnd, s.model.top ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
}

void Stickies::Raise() {
  for (auto& [id, s] : items_) {
    // Passing through topmost is the only way to surface without focus.
    SetWindowPos(s->hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    if (!s->model.top) SetTop(*s);
  }
}

void Stickies::EnsureVisible() {
  for (auto& [id, s] : items_) {
    RECT r;
    GetWindowRect(s->hwnd, &r);
    Place(*s, r.left, r.top);
  }
}

void Stickies::SetCaptureExcluded(bool on) {
  capture_excluded_ = on;
  for (auto& [id, s] : items_)
    SetWindowDisplayAffinity(s->hwnd, on ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE);
}

void Stickies::Commit() {
  for (auto& [id, s] : items_) PushText(*s);
}

void Stickies::Clear() {
  for (auto& [id, s] : items_) {
    PushText(*s);
    s->edit = nullptr;
    DestroyWindow(s->hwnd);
    if (s->font) DeleteObject(s->font);
  }
  items_.clear();
  rt_.Reset();
}

void Stickies::Emit(const Sticky& s, const char* event, int index,
                    const std::wstring& text) {
  if (!on_event) return;
  StickyEvent e;
  e.id = s.model.id;
  e.event = event;
  e.index = index;
  e.text = text;
  on_event(e);
}

void Stickies::EmitPlace(const Sticky& s) {
  if (!on_event) return;
  RECT r;
  GetWindowRect(s.hwnd, &r);
  StickyEvent e;
  e.id = s.model.id;
  e.event = "place";
  e.x = r.left;
  e.y = r.top;
  e.w = s.model.w;
  e.h = s.model.h;
  on_event(e);
}

void Stickies::Paint(Sticky& s) {
  PAINTSTRUCT ps;
  HDC dc = BeginPaint(s.hwnd, &ps);
  RECT r;
  GetClientRect(s.hwnd, &r);
  if (!rt_ && painter_.Init()) {
    const auto props = D2D1::RenderTargetProperties(
        D2D1_RENDER_TARGET_TYPE_DEFAULT,
        D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM,
                          D2D1_ALPHA_MODE_IGNORE));
    painter_.factory()->CreateDCRenderTarget(&props, &rt_);
  }
  if (rt_ && SUCCEEDED(rt_->BindDC(dc, &r))) {
    const float dpi = 96 * Scale(s);
    rt_->SetDpi(dpi, dpi);
    rt_->BeginDraw();
    painter_.Draw(rt_.Get(), s.model, s.state, palette_);
    if (rt_->EndDraw() == (HRESULT)D2DERR_RECREATE_TARGET) {
      rt_.Reset();
      InvalidateRect(s.hwnd, nullptr, FALSE);
    }
  }
  EndPaint(s.hwnd, &ps);
}

StickyPoint Stickies::At(Sticky& s, POINT p) {
  const float k = Scale(s);
  return painter_.Hit(s.model, s.state, p.x / k, p.y / k, (int)palette_.size());
}

// ------------------------------------------------------------------ editing

void Stickies::FitEdit(Sticky& s) {
  if (!s.edit) return;
  const float k = Scale(s);
  const auto a = StickyPainter::TextArea(s.model, s.state);
  MoveWindow(s.edit, (int)(a.left * k), (int)(a.top * k),
             (int)((a.right - a.left) * k), (int)((a.bottom - a.top) * k),
             TRUE);
}

void Stickies::BeginEdit(Sticky& s) {
  if (s.edit || s.model.folded) return;
  SetForegroundWindow(s.hwnd);
  s.edit = CreateWindowExW(
      0, L"EDIT", Crlf(s.model.text).c_str(),
      WS_CHILD | WS_VISIBLE | ES_MULTILINE | ES_AUTOVSCROLL | ES_WANTRETURN, 0,
      0, 10, 10, s.hwnd, reinterpret_cast<HMENU>((INT_PTR)kEditId),
      GetModuleHandleW(nullptr), nullptr);
  if (!s.edit) return;
  if (s.font) DeleteObject(s.font);
  s.font = CreateFontW(-(int)std::lround(13 * Scale(s)), 0, 0, 0, FW_NORMAL, 0,
                       0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0,
                       L"Segoe UI Variable");
  SendMessageW(s.edit, WM_SETFONT, (WPARAM)s.font, TRUE);
  SendMessageW(s.edit, EM_SETLIMITTEXT, 64 * 1024, 0);
  SetWindowSubclass(s.edit, EditProc, 1, reinterpret_cast<DWORD_PTR>(&s));
  s.state.editing = true;
  s.dirty_edit = false;
  FitEdit(s);
  SetFocus(s.edit);
  // A fresh sticky is ready to be typed over; otherwise continue at the end.
  const int len = GetWindowTextLengthW(s.edit);
  const bool fresh = s.model.text == L"New sticky";
  SendMessageW(s.edit, EM_SETSEL, fresh ? 0 : len, len);
  InvalidateRect(s.hwnd, nullptr, FALSE);
}

void Stickies::PushText(Sticky& s) {
  if (!s.edit || !s.dirty_edit) return;
  s.dirty_edit = false;
  KillTimer(s.hwnd, kTimerText);
  std::wstring t(GetWindowTextLengthW(s.edit) + 1, 0);
  t.resize(GetWindowTextW(s.edit, t.data(), (int)t.size()));
  s.model.text = Lf(t);
  Emit(s, "text", 0, s.model.text);
}

void Stickies::EndEdit(Sticky& s) {
  if (!s.edit) return;
  PushText(s);
  HWND e = s.edit;
  s.edit = nullptr;  // first: destroying it sends WM_KILLFOCUS
  s.state.editing = false;
  DestroyWindow(e);
  InvalidateRect(s.hwnd, nullptr, FALSE);
}

LRESULT CALLBACK Stickies::EditProc(HWND h, UINT msg, WPARAM wp, LPARAM lp,
                                    UINT_PTR, DWORD_PTR ref) {
  auto* s = reinterpret_cast<Sticky*>(ref);
  switch (msg) {
    case WM_KEYDOWN:
      if (wp == VK_ESCAPE) {
        PostMessageW(s->hwnd, kMsgEndEdit, 0, 0);
        return 0;
      }
      if (wp == VK_F12) {
        s->owner->Emit(*s, "top");
        return 0;
      }
      if (wp == 'A' && GetKeyState(VK_CONTROL) < 0) {
        SendMessageW(h, EM_SETSEL, 0, -1);
        return 0;
      }
      break;
    case WM_CHAR:
      if (wp == VK_ESCAPE || wp == 1) return 0;  // no beep
      break;
    case WM_NCDESTROY:
      RemoveWindowSubclass(h, EditProc, 1);
      break;
  }
  return DefSubclassProc(h, msg, wp, lp);
}

void Stickies::Edit(const std::string& id) {
  const auto it = items_.find(id);
  if (it != items_.end()) BeginEdit(*it->second);
}

// ------------------------------------------------------------------ pointer

void Stickies::Press(Sticky& s, POINT p) {
  const auto at = At(s, p);
  s.press = at.hit;
  s.press_index = at.index;
  s.dragging = false;
  GetCursorPos(&s.grab);
  GetWindowRect(s.hwnd, &s.origin);
  if (at.hit != StickyHit::kBody) SetCapture(s.hwnd);
}

void Stickies::Drag(Sticky& s) {
  POINT p;
  GetCursorPos(&p);
  const int dx = p.x - s.grab.x, dy = p.y - s.grab.y;
  if (!s.dragging) {
    if (abs(dx) < GetSystemMetrics(SM_CXDRAG) &&
        abs(dy) < GetSystemMetrics(SM_CYDRAG))
      return;
    s.dragging = true;
    SetWindowPos(s.hwnd, HWND_TOP, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  }
  const float k = Scale(s);
  if (s.press == StickyHit::kGrip) {
    s.model.w = std::clamp((s.origin.right - s.origin.left + dx) / k, 140.f,
                           900.f);
    s.model.h = std::clamp((s.origin.bottom - s.origin.top + dy) / k, 80.f,
                           1200.f);
    Place(s, s.origin.left, s.origin.top);
    InvalidateRect(s.hwnd, nullptr, FALSE);
    return;
  }
  const int w = s.origin.right - s.origin.left;
  const int h = s.origin.bottom - s.origin.top;
  MONITORINFO mi{sizeof(mi)};
  GetMonitorInfoW(MonitorFromPoint(p, MONITOR_DEFAULTTONEAREST), &mi);
  std::vector<int> gx{mi.rcWork.left, mi.rcWork.right};
  std::vector<int> gy{mi.rcWork.top, mi.rcWork.bottom};
  for (const auto& [id, o] : items_) {
    if (o.get() == &s) continue;
    RECT r;
    GetWindowRect(o->hwnd, &r);
    gx.insert(gx.end(), {r.left, r.right});
    gy.insert(gy.end(), {r.top, r.bottom});
  }
  const int reach = (int)(8 * k);
  Place(s, SnapEdge(s.origin.left + dx, w, gx, reach),
        SnapEdge(s.origin.top + dy, h, gy, reach));
}

void Stickies::Release(Sticky& s) {
  const auto press = s.press;
  const int index = s.press_index;
  const bool dragged = s.dragging;
  s.press = StickyHit::kNone;
  s.dragging = false;
  if (GetCapture() == s.hwnd) ReleaseCapture();
  if (dragged) {
    EmitPlace(s);
    return;
  }
  POINT p;
  GetCursorPos(&p);
  ScreenToClient(s.hwnd, &p);
  const auto at = At(s, p);
  if (at.hit == press && at.index == index) Command(s, press, index);
}

void Stickies::Command(Sticky& s, StickyHit hit, int index) {
  switch (hit) {
    case StickyHit::kColor:
      if (s.model.folded) {  // no room for the row: use the menu
        POINT p;
        GetCursorPos(&p);
        Menu(s, p);
        break;
      }
      s.state.picking = !s.state.picking;
      FitEdit(s);
      InvalidateRect(s.hwnd, nullptr, FALSE);
      break;
    case StickyHit::kPin:
      Emit(s, "top");
      break;
    case StickyHit::kFold:
      Emit(s, "fold");
      break;
    case StickyHit::kClose:
      PushText(s);
      Emit(s, "unpin");
      break;
    case StickyHit::kSwatch:
      s.state.picking = false;
      FitEdit(s);
      InvalidateRect(s.hwnd, nullptr, FALSE);
      Emit(s, "color", index);
      break;
    case StickyHit::kCheck:
      Emit(s, "check", index);
      break;
    default:
      break;
  }
}

// The menu repeats every button, so nothing depends on the mouse.
void Stickies::Menu(Sticky& s, POINT screen) {
  HMENU menu = CreatePopupMenu(), colors = CreatePopupMenu();
  for (size_t i = 0; i < names_.size(); ++i)
    AppendMenuW(colors, MF_STRING | ((int)i == s.model.color ? MF_CHECKED : 0),
                kMenuColor + i, names_[i].c_str());
  AppendMenuW(menu, MF_STRING, kMenuOpen, L"Open in Notes");
  AppendMenuW(menu, MF_STRING | (s.model.top ? MF_CHECKED : 0), kMenuPin,
              L"Keep on top\tF12");
  AppendMenuW(menu, MF_STRING, kMenuFold, s.model.folded ? L"Unfold" : L"Fold");
  AppendMenuW(menu, MF_POPUP, reinterpret_cast<UINT_PTR>(colors), L"Colour");
  AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  AppendMenuW(menu, MF_STRING, kMenuUnpin, L"Remove from desktop");
  SetForegroundWindow(s.hwnd);
  // The menu runs its own loop; the sticky may be gone when it returns.
  const std::string id = s.model.id;
  const int c =
      TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                     screen.x, screen.y, 0, s.hwnd, nullptr);
  DestroyMenu(menu);
  const auto it = items_.find(id);
  if (it == items_.end()) return;
  Sticky& now = *it->second;
  if (c == kMenuOpen) Emit(now, "open");
  if (c == kMenuPin) Emit(now, "top");
  if (c == kMenuFold) Emit(now, "fold");
  if (c == kMenuUnpin) Command(now, StickyHit::kClose, 0);
  if (c >= kMenuColor) Emit(now, "color", c - kMenuColor);
}

void Stickies::Tips(Sticky& s) {
  const bool fresh = !s.tip;
  if (fresh) {
    if (!s.state.hover) return;  // made on first hover only
    s.tip = CreateWindowExW(WS_EX_TOPMOST, TOOLTIPS_CLASSW, nullptr,
                            WS_POPUP | TTS_ALWAYSTIP | TTS_NOPREFIX, 0, 0, 0, 0,
                            s.hwnd, nullptr, GetModuleHandleW(nullptr),
                            nullptr);
    if (!s.tip) return;
  }
  const struct {
    StickyHit hit;
    const wchar_t* text;
  } tips[] = {{StickyHit::kColor, L"Colour"},
              {StickyHit::kPin, L"Keep on top  F12"},
              {StickyHit::kFold, L"Fold"},
              {StickyHit::kClose, L"Remove from desktop"}};
  const float k = Scale(s);
  for (const auto& t : tips) {
    const auto b = StickyPainter::Button(s.model, t.hit);
    TTTOOLINFOW ti{};
    ti.cbSize = TTTOOLINFOW_V2_SIZE;
    ti.uFlags = TTF_SUBCLASS;
    ti.hwnd = s.hwnd;
    ti.uId = (UINT_PTR)t.hit;
    ti.rect = {(LONG)(b.left * k), (LONG)(b.top * k), (LONG)(b.right * k),
               (LONG)(b.bottom * k)};
    ti.lpszText = const_cast<wchar_t*>(t.text);
    SendMessageW(s.tip, fresh ? TTM_ADDTOOLW : TTM_NEWTOOLRECTW, 0,
                 reinterpret_cast<LPARAM>(&ti));
  }
}

// ----------------------------------------------------------------- messages

LRESULT CALLBACK Stickies::Proc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
  if (msg == WM_NCCREATE) {
    auto* s = static_cast<Sticky*>(
        reinterpret_cast<CREATESTRUCTW*>(lp)->lpCreateParams);
    s->hwnd = h;
    SetWindowLongPtrW(h, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(s));
  }
  auto* s = reinterpret_cast<Sticky*>(GetWindowLongPtrW(h, GWLP_USERDATA));
  if (msg == WM_NCDESTROY) SetWindowLongPtrW(h, GWLP_USERDATA, 0);
  return s ? s->owner->Handle(*s, msg, wp, lp) : DefWindowProcW(h, msg, wp, lp);
}

LRESULT Stickies::Handle(Sticky& s, UINT msg, WPARAM wp, LPARAM lp) {
  HWND h = s.hwnd;
  switch (msg) {
    case WM_PAINT:
      Paint(s);
      return 0;
    case WM_ERASEBKGND:
      return 1;
    case WM_MOUSEACTIVATE: {
      // Moving or pressing a button must not take focus from another app.
      POINT p;
      GetCursorPos(&p);
      ScreenToClient(h, &p);
      return At(s, p).hit == StickyHit::kBody ? MA_ACTIVATE : MA_NOACTIVATE;
    }
    case WM_SETCURSOR:
      if (LOWORD(lp) == HTCLIENT && (HWND)wp == h) {
        POINT p;
        GetCursorPos(&p);
        ScreenToClient(h, &p);
        const auto hit = At(s, p).hit;
        SetCursor(LoadCursorW(nullptr, hit == StickyHit::kBody   ? IDC_IBEAM
                                       : hit == StickyHit::kGrip ? IDC_SIZENWSE
                                                                 : IDC_ARROW));
        return TRUE;
      }
      break;
    case WM_LBUTTONDOWN:
    case WM_LBUTTONDBLCLK: {
      const POINT p{GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
      if (msg == WM_LBUTTONDBLCLK && At(s, p).hit == StickyHit::kBar) {
        Emit(s, "fold");
        return 0;
      }
      if (At(s, p).hit != StickyHit::kBody && GetFocus() != s.edit) EndEdit(s);
      Press(s, p);
      if (s.press == StickyHit::kBody) {
        s.press = StickyHit::kNone;
        BeginEdit(s);
      }
      return 0;
    }
    case WM_MOUSEMOVE: {
      if (s.press == StickyHit::kBar || s.press == StickyHit::kGrip) {
        Drag(s);
        return 0;
      }
      if (!s.tracking) {
        TRACKMOUSEEVENT t{sizeof(t), TME_LEAVE, h, 0};
        s.tracking = TrackMouseEvent(&t) != 0;
        s.state.hover = true;
        Tips(s);
        InvalidateRect(h, nullptr, FALSE);
      }
      const auto hit = At(s, {GET_X_LPARAM(lp), GET_Y_LPARAM(lp)}).hit;
      if (hit != s.state.hot) {
        s.state.hot = hit;
        InvalidateRect(h, nullptr, FALSE);
      }
      return 0;
    }
    case WM_MOUSELEAVE: {
      s.tracking = false;
      POINT p;
      RECT r;
      GetCursorPos(&p);
      GetWindowRect(h, &r);
      // Entering the edit control also counts as leaving this window.
      s.state.hover = s.edit && PtInRect(&r, p);
      s.state.hot = StickyHit::kNone;
      InvalidateRect(h, nullptr, FALSE);
      return 0;
    }
    case WM_LBUTTONUP:
      if (s.press != StickyHit::kNone) Release(s);
      return 0;
    case WM_CAPTURECHANGED:
      if ((HWND)lp != h && s.dragging) {
        s.dragging = false;
        s.press = StickyHit::kNone;
        EmitPlace(s);
      }
      return 0;
    case WM_CONTEXTMENU: {
      if ((HWND)wp != h) break;  // the edit control has its own menu
      POINT p{GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
      if (p.x == -1 && p.y == -1) {
        RECT r;
        GetWindowRect(h, &r);
        p = {r.left + 20, r.top + 20};
      }
      Menu(s, p);
      return 0;
    }
    case WM_KEYDOWN:
      if (wp == VK_F12)
        Emit(s, "top");
      else if (wp == VK_RETURN || wp == VK_F2)
        BeginEdit(s);
      else
        break;
      return 0;
    case WM_COMMAND:
      if (LOWORD(wp) == kEditId && (HWND)lp == s.edit && s.edit) {
        if (HIWORD(wp) == EN_CHANGE) {
          s.dirty_edit = true;
          SetTimer(h, kTimerText, 400, nullptr);
        } else if (HIWORD(wp) == EN_KILLFOCUS) {
          PostMessageW(h, kMsgEndEdit, 0, 0);
        }
      }
      return 0;
    case WM_CTLCOLOREDIT: {
      const uint32_t c = Paper(s);
      const COLORREF paper = RGB((c >> 16) & 255, (c >> 8) & 255, c & 255);
      if (edit_brush_) DeleteObject(edit_brush_);
      edit_brush_ = CreateSolidBrush(paper);
      SetBkColor((HDC)wp, paper);
      SetTextColor((HDC)wp, RGB(0x1F, 0x1B, 0x16));
      return (LRESULT)edit_brush_;
    }
    case WM_TIMER:
      if (wp == kTimerText) PushText(s);
      return 0;
    case kMsgEndEdit:
      EndEdit(s);
      return 0;
    case WM_DPICHANGED: {
      const auto* r = reinterpret_cast<RECT*>(lp);
      if (s.dragging) {  // the grab point scales with the window
        GetCursorPos(&s.grab);
        s.origin = *r;
      }
      Place(s, r->left, r->top);
      Tips(s);
      InvalidateRect(h, nullptr, FALSE);
      return 0;
    }
    case WM_CLOSE:
      Command(s, StickyHit::kClose, 0);
      return 0;
  }
  return DefWindowProcW(h, msg, wp, lp);
}

}  // namespace notch
