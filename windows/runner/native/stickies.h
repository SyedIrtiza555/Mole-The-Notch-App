#ifndef NOTCH_STICKIES_H_
#define NOTCH_STICKIES_H_

#include <windows.h>

#include <d2d1_1.h>
#include <wrl/client.h>

#include <functional>
#include <map>
#include <memory>
#include <string>
#include <vector>

#include "sticky_view.h"

namespace notch {

// What Dart wants on the desktop. Positions are physical pixels.
struct StickySpec {
  StickyModel model;
  int x = 0, y = 0;
};

// One thing a person did to a sticky.
struct StickyEvent {
  std::string id, event;
  int x = 0, y = 0;
  float w = 0, h = 0;
  int index = 0;
  std::wstring text;
};

// Desktop notes as small plain windows. One shared render target draws them
// all, only when Windows asks, so a resting sticky costs no CPU.
// Every call happens on the main thread.
class Stickies {
 public:
  ~Stickies();
  std::function<void(const StickyEvent&)> on_event;

  void Sync(const std::vector<StickySpec>& specs,
            const std::vector<uint32_t>& palette,
            const std::vector<std::wstring>& names);
  void Raise();
  void Edit(const std::string& id);
  void SetCaptureExcluded(bool on);
  void EnsureVisible();
  // Reports any text still being typed.
  void Commit();
  // Ends any edit, then removes every window.
  void Clear();

 private:
  struct Sticky {
    Stickies* owner = nullptr;
    HWND hwnd = nullptr, edit = nullptr, tip = nullptr;
    HFONT font = nullptr;
    StickyModel model;
    StickyState state;
    bool tracking = false, dirty_edit = false;
    StickyHit press = StickyHit::kNone;
    int press_index = -1;
    bool dragging = false;
    POINT grab{};   // pointer at press, screen
    RECT origin{};  // window at press
  };

  static LRESULT CALLBACK Proc(HWND, UINT, WPARAM, LPARAM);
  static LRESULT CALLBACK EditProc(HWND, UINT, WPARAM, LPARAM, UINT_PTR,
                                   DWORD_PTR);
  LRESULT Handle(Sticky& s, UINT msg, WPARAM wp, LPARAM lp);
  bool Create(const StickySpec& spec);
  void Place(Sticky& s, int x, int y);
  void Paint(Sticky& s);
  void Emit(const Sticky& s, const char* event, int index = 0,
            const std::wstring& text = {});
  void EmitPlace(const Sticky& s);
  void BeginEdit(Sticky& s);
  void PushText(Sticky& s);
  void EndEdit(Sticky& s);
  void FitEdit(Sticky& s);
  void Press(Sticky& s, POINT client);
  void Drag(Sticky& s);
  void Release(Sticky& s);
  void Command(Sticky& s, StickyHit hit, int index);
  void Menu(Sticky& s, POINT screen);
  void Tips(Sticky& s);
  void SetTop(Sticky& s);
  static float Scale(const Sticky& s);
  StickyPoint At(Sticky& s, POINT client);
  uint32_t Paper(const Sticky& s) const;

  StickyPainter painter_;
  Microsoft::WRL::ComPtr<ID2D1DCRenderTarget> rt_;
  std::map<std::string, std::unique_ptr<Sticky>> items_;
  std::vector<uint32_t> palette_;
  std::vector<std::wstring> names_;
  HBRUSH edit_brush_ = nullptr;
  bool capture_excluded_ = false;
};

}  // namespace notch

#endif  // NOTCH_STICKIES_H_
