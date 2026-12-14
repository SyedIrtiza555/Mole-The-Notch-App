#ifndef NOTCH_PREVIEW_H_
#define NOTCH_PREVIEW_H_

#include <windows.h>

namespace notch {

// A see-through rectangle showing where a window would go.
class Preview {
 public:
  ~Preview() { Hide(); }

  void Show(const RECT& r, COLORREF color) {
    color_ = color;
    if (!hwnd_) {
      static const bool registered = [] {
        WNDCLASSW wc{};
        wc.lpfnWndProc = Proc;
        wc.hInstance = GetModuleHandleW(nullptr);
        wc.lpszClassName = L"NotchPreview";
        return RegisterClassW(&wc) != 0;
      }();
      if (!registered) return;
      hwnd_ = CreateWindowExW(
          WS_EX_LAYERED | WS_EX_TRANSPARENT | WS_EX_TOPMOST |
              WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE,
          L"NotchPreview", L"", WS_POPUP, 0, 0, 0, 0, nullptr, nullptr,
          GetModuleHandleW(nullptr), nullptr);
      if (!hwnd_) return;
      SetWindowLongPtrW(hwnd_, GWLP_USERDATA,
                        reinterpret_cast<LONG_PTR>(this));
      SetLayeredWindowAttributes(hwnd_, 0, 110, LWA_ALPHA);
    }
    SetWindowPos(hwnd_, HWND_TOPMOST, r.left + 6, r.top + 6,
                 r.right - r.left - 12, r.bottom - r.top - 12,
                 SWP_NOACTIVATE | SWP_SHOWWINDOW);
    InvalidateRect(hwnd_, nullptr, TRUE);
  }

  void Hide() {
    if (hwnd_) DestroyWindow(hwnd_);
    hwnd_ = nullptr;
  }

 private:
  static LRESULT CALLBACK Proc(HWND h, UINT msg, WPARAM wp, LPARAM lp) {
    if (msg == WM_PAINT) {
      const auto* self =
          reinterpret_cast<Preview*>(GetWindowLongPtrW(h, GWLP_USERDATA));
      PAINTSTRUCT ps;
      HDC dc = BeginPaint(h, &ps);
      RECT r;
      GetClientRect(h, &r);
      if (self) {
        HBRUSH edge = CreateSolidBrush(self->color_);
        FillRect(dc, &r, edge);
        InflateRect(&r, -3, -3);
        HBRUSH fill = CreateSolidBrush(
            RGB(GetRValue(self->color_) / 3, GetGValue(self->color_) / 3,
                GetBValue(self->color_) / 3));
        FillRect(dc, &r, fill);
        DeleteObject(fill);
        DeleteObject(edge);
      }
      EndPaint(h, &ps);
      return 0;
    }
    return DefWindowProcW(h, msg, wp, lp);
  }

  HWND hwnd_ = nullptr;
  COLORREF color_ = 0;
};

}  // namespace notch

#endif  // NOTCH_PREVIEW_H_
