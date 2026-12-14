#include "tool_window.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <algorithm>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "native/speech.h"
#include "native/util.h"

using flutter::EncodableValue;

ToolWindow::ToolWindow(std::string id) : id_(std::move(id)) {}

ToolWindow::~ToolWindow() { Destroy(); }

bool ToolWindow::Open(const std::wstring& title, const Options& o) {
  opt_ = o;
  if (!Create(title, Point(0, 0), Size((unsigned)o.w, (unsigned)o.h)))
    return false;
  HWND hwnd = GetHandle();
  if (o.borderless) {
    // Still resizable and snappable; only the caption is gone.
    SetWindowLongPtrW(hwnd, GWL_STYLE,
                      WS_POPUP | WS_THICKFRAME | WS_CLIPCHILDREN);
    const DWORD round = 2;  // DWMWCP_ROUND
    DwmSetWindowAttribute(hwnd, 33, &round, sizeof(round));
  }
  if (o.top)
    SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  RECT r;
  GetWindowRect(hwnd, &r);
  MONITORINFO mi{sizeof(mi)};
  POINT p;
  GetCursorPos(&p);
  GetMonitorInfoW(MonitorFromPoint(p, MONITOR_DEFAULTTOPRIMARY), &mi);
  const LONG aw = mi.rcWork.right - mi.rcWork.left;
  const LONG ah = mi.rcWork.bottom - mi.rcWork.top;
  const LONG ww = std::min(r.right - r.left, aw);
  const LONG wh = std::min(r.bottom - r.top, ah);
  SetWindowPos(hwnd, nullptr, mi.rcWork.left + (aw - ww) / 2,
               mi.rcWork.top + (ah - wh) / 2, ww, wh,
               SWP_NOZORDER | SWP_NOACTIVATE | SWP_FRAMECHANGED);
  DragAcceptFiles(hwnd, TRUE);
  return true;
}

bool ToolWindow::OnCreate() {
  if (!Win32Window::OnCreate()) return false;
  flutter::DartProject project(L"data");
  project.set_dart_entrypoint("windowMain");
  project.set_dart_entrypoint_arguments({id_});
  const RECT f = GetClientArea();
  controller_ = std::make_unique<flutter::FlutterViewController>(
      f.right - f.left, f.bottom - f.top, project);
  if (!controller_->engine() || !controller_->view()) return false;
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      controller_->engine()->messenger(), "notch/window",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const EncodableValue* a = call.arguments();
    if (call.method_name() == "send") {
      if (const auto* s = a ? std::get_if<std::string>(a) : nullptr)
        if (on_message) on_message(*s);
    } else if (call.method_name() == "keepOnTop") {
      const auto* b = a ? std::get_if<bool>(a) : nullptr;
      SetWindowPos(GetHandle(), b && *b ? HWND_TOPMOST : HWND_NOTOPMOST, 0, 0,
                   0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    } else if (call.method_name() == "hideFromCapture") {
      const auto* b = a ? std::get_if<bool>(a) : nullptr;
      hidden_ = b && *b;
      SetCaptureExcluded(excluded_);
    } else if (call.method_name() == "drag" ||
               call.method_name() == "resize") {
      ReleaseCapture();
      PostMessageW(GetHandle(), WM_NCLBUTTONDOWN,
                   call.method_name() == "drag" ? HTCAPTION : HTBOTTOMRIGHT, 0);
    } else if (call.method_name() == "minimise") {
      ShowWindow(GetHandle(), SW_MINIMIZE);
    } else if (call.method_name() == "close") {
      PostMessageW(GetHandle(), WM_CLOSE, 0, 0);
    } else if (call.method_name() == "say") {
      const auto* t = a ? std::get_if<std::string>(a) : nullptr;
      return result->Success(EncodableValue(t && speech::Say(*t)));
    } else if (call.method_name() == "hush") {
      speech::Hush();
    } else if (call.method_name() == "sayingAt") {
      return result->Success(EncodableValue(int64_t{speech::SayingAt()}));
    } else if (call.method_name() == "micStart") {
      return result->Success(EncodableValue(speech::MicStart()));
    } else if (call.method_name() == "micTake") {
      return result->Success(EncodableValue(speech::MicTake()));
    } else if (call.method_name() == "micStop") {
      speech::MicStop();
    } else {
      static const flutter::EncodableMap kEmpty;
      const auto* m = a ? std::get_if<flutter::EncodableMap>(a) : nullptr;
      FileCall f;
      if (!HandleFileCall(call.method_name(), m ? *m : kEmpty, a, GetHandle(),
                          &f)) {
        result->NotImplemented();
      } else if (f.value) {
        result->Success(*f.value);
      } else if (run_later) {
        run_later(std::move(f), std::move(result));
      } else {
        result->Success();
      }
      return;
    }
    result->Success();
  });
  // After the channel: plugins take a while, and Dart is already running.
  // Only the teleprompter listens; speech in other engines costs memory (U-1).
  if (id_ == "teleprompter") RegisterPlugins(controller_->engine());
  SetChildContent(controller_->view()->GetNativeWindow());
  controller_->engine()->SetNextFrameCallback([this]() {
    Show();
    SetForegroundWindow(GetHandle());
  });
  controller_->ForceRedraw();
  return true;
}

void ToolWindow::Post(const std::string& data) {
  if (channel_)
    channel_->InvokeMethod("message", std::make_unique<EncodableValue>(data));
}

void ToolWindow::BringForward() {
  HWND h = GetHandle();
  if (IsIconic(h)) ShowWindow(h, SW_RESTORE);
  SetForegroundWindow(h);
}

// The frame stays native: snap layouts, keyboard, screen readers.
void ToolWindow::SetLook(bool dark, COLORREF caption) {
  const BOOL d = dark;
  DwmSetWindowAttribute(GetHandle(), DWMWA_USE_IMMERSIVE_DARK_MODE, &d,
                        sizeof(d));
  DwmSetWindowAttribute(GetHandle(), 35 /* DWMWA_CAPTION_COLOR */, &caption,
                        sizeof(caption));
}

void ToolWindow::SetCaptureExcluded(bool on) {
  excluded_ = on;
  SetWindowDisplayAffinity(
      GetHandle(), on || hidden_ ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE);
}

void ToolWindow::OnDestroy() {
  // The teleprompter is the one window that speaks and listens.
  if (id_ == "teleprompter") {
    speech::Hush();
    speech::MicStop();
  }
  channel_ = nullptr;
  controller_ = nullptr;
  Win32Window::OnDestroy();
}

LRESULT ToolWindow::MessageHandler(HWND hwnd, UINT const message,
                                   WPARAM const wparam,
                                   LPARAM const lparam) noexcept {
  if (controller_) {
    const std::optional<LRESULT> r =
        controller_->HandleTopLevelWindowProc(hwnd, message, wparam, lparam);
    if (r) return *r;
  }
  switch (message) {
    case WM_CLOSE:
      if (on_close) on_close();
      return 0;
    case WM_FONTCHANGE:
      if (controller_) controller_->engine()->ReloadSystemFonts();
      break;
    case WM_GETMINMAXINFO: {
      const double s = GetDpiForWindow(hwnd) / 96.0;
      auto* m = reinterpret_cast<MINMAXINFO*>(lparam);
      m->ptMinTrackSize = {(LONG)(opt_.min_w * s), (LONG)(opt_.min_h * s)};
      return 0;
    }
    case WM_NCCALCSIZE:
      if (opt_.borderless && wparam) return 0;
      break;
    case WM_DROPFILES: {
      const auto drop = reinterpret_cast<HDROP>(wparam);
      flutter::EncodableList list;
      const UINT n = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
      for (UINT i = 0; i < n; ++i) {
        std::wstring p(DragQueryFileW(drop, i, nullptr, 0) + 1, 0);
        p.resize(DragQueryFileW(drop, i, p.data(), (UINT)p.size()));
        list.push_back(EncodableValue(notch::Narrow(p)));
      }
      DragFinish(drop);
      if (channel_)
        channel_->InvokeMethod("drop", std::make_unique<EncodableValue>(list));
      return 0;
    }
  }
  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
