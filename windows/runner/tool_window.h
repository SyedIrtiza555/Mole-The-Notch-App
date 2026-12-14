#ifndef RUNNER_TOOL_WINDOW_H_
#define RUNNER_TOOL_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <functional>
#include <memory>
#include <string>

#include "file_calls.h"
#include "win32_window.h"

// A full window for longer work. It runs its own engine, created on open and
// freed on close, and talks to the island only through its owner.
class ToolWindow : public Win32Window {
 public:
  explicit ToolWindow(std::string id);
  ~ToolWindow() override;

  struct Options {
    double w = 800, h = 560, min_w = 520, min_h = 360;
    bool borderless = false, top = false;
  };
  bool Open(const std::wstring& title, const Options& o);
  void Post(const std::string& data);
  void BringForward();
  void SetCaptureExcluded(bool on);
  // The caption matches the skin.
  void SetLook(bool dark, COLORREF caption);

  std::function<void(const std::string& data)> on_message;
  std::function<void(FileCall, std::unique_ptr<flutter::MethodResult<
                                   flutter::EncodableValue>>)>
      run_later;
  // Asked once the person closes the window; the owner then deletes it.
  std::function<void()> on_close;

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  std::string id_;
  Options opt_;
  bool excluded_ = false, hidden_ = false;
  std::unique_ptr<flutter::FlutterViewController> controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
};

#endif  // RUNNER_TOOL_WINDOW_H_
