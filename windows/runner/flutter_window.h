#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <array>
#include <map>
#include <memory>
#include <optional>
#include <string>

#include "native/actions.h"
#include "native/audio.h"
#include "native/input_engine.h"
#include "native/ambient.h"
#include "native/dock.h"
#include "native/drop_target.h"
#include "native/media.h"
#include "native/preview.h"
#include "native/stickies.h"
#include "tool_window.h"
#include "win32_window.h"

// WM_COPYDATA tag for arguments handed over by a second launch.
constexpr ULONG_PTR kArgsMagic = 0x4E4F5443;

// Hosts the island and bridges it to the native services.
class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  using Value = flutter::EncodableValue;
  using Map = flutter::EncodableMap;

  void Emit(const char* name, Value v = Value());
  void OnCall(const flutter::MethodCall<Value>& call,
              std::unique_ptr<flutter::MethodResult<Value>> result);
  void StyleWindow();
  void PlaceWindow();
  Value SetDock(const Map& m);
  Map DockState() const;
  HMONITOR MonitorForDock() const;
  void Follow();
  void ShowPill();
  bool BeginMove(bool force);
  void MoveTick();
  Value Monitors() const;
  void SetPill(const Map& m);
  void ApplyPill();
  void TakeFocus(bool on);
  void Configure(const Map& m);
  void OnClipboard();
  void EmitPower();
  void EmitVolume();
  void MainAction(const std::string& action);
  void Paste(const std::string& text, bool restore);
  bool WriteClipboard(const std::wstring& text, bool conceal);
  void DragOut();
  Value Stats();
  Value TargetWindow();
  void SyncStickies(const Map& m);
  Value StickyArea();
  void OpenTool(const Map& m);
  void CloseTool(const std::string& id);
  void RunLater(FileCall call,
                std::unique_ptr<flutter::MethodResult<Value>> result);
  Map DropPoint(POINT screen);
  void OpenPlayer(const std::string& app);

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<Value>> channel_;

  notch::Actions actions_;
  notch::InputEngine engine_{&actions_};
  notch::Audio audio_;
  notch::Media media_;
  notch::Stickies stickies_;
  std::map<std::string, std::unique_ptr<ToolWindow>> tools_;
  bool capture_excluded_ = false;
  notch::Ambient ambient_;
  notch::Preview preview_;
  notch::DockIn dock_;
  notch::DockOut placed_;
  std::string monitor_ = "primary";
  HMONITOR on_monitor_ = nullptr;
  bool hide_full_ = true, full_ = false, shown_ = false;
  bool moving_ = false;
  bool tools_dark_ = true;
  COLORREF tools_caption_ = RGB(0x05, 0x05, 0x06);
  notch::DropTarget drop_;
  std::wstring clip_dir_;

  std::vector<std::array<double, 4>> pill_parts_;
  double pill_x_ = 0, pill_y_ = 0, pill_w_ = 1, pill_h_ = 1;
  bool click_through_ = true, focused_ = false;
  HWND prev_focus_ = nullptr;
  bool clipboard_on_ = false;
  DWORD own_clip_seq_ = 0;
  std::optional<std::wstring> restore_text_;
  std::vector<std::wstring> drag_paths_;
  ULONGLONG cpu_idle_ = 0, cpu_total_ = 0;
  int power_key_ = -2;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
