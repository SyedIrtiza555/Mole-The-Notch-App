#ifndef NOTCH_DROP_TARGET_H_
#define NOTCH_DROP_TARGET_H_

#include <windows.h>

#include <ole2.h>
#include <shellapi.h>

#include <functional>
#include <string>
#include <vector>

namespace notch {

// Reports where files are while they are dragged over the island, so an
// action can light up before the button is released.
class DropTarget : public IDropTarget {
 public:
  std::function<void(POINT screen, int files)> on_move;
  std::function<void()> on_leave;
  std::function<void(POINT screen, std::vector<std::wstring> paths)> on_drop;

  HRESULT __stdcall QueryInterface(REFIID id, void** out) override {
    if (id != IID_IUnknown && id != IID_IDropTarget) {
      *out = nullptr;
      return E_NOINTERFACE;
    }
    *out = this;
    AddRef();
    return S_OK;
  }
  // Owned by the window, which revokes it before it goes.
  ULONG __stdcall AddRef() override { return 2; }
  ULONG __stdcall Release() override { return 1; }

  HRESULT __stdcall DragEnter(IDataObject* d, DWORD, POINTL p,
                              DWORD* effect) override {
    count_ = (int)Paths(d).size();
    return Over(p, effect);
  }
  HRESULT __stdcall DragOver(DWORD, POINTL p, DWORD* effect) override {
    return Over(p, effect);
  }
  HRESULT __stdcall DragLeave() override {
    count_ = 0;
    if (on_leave) on_leave();
    return S_OK;
  }
  HRESULT __stdcall Drop(IDataObject* d, DWORD, POINTL p,
                         DWORD* effect) override {
    auto paths = Paths(d);
    *effect = paths.empty() ? DROPEFFECT_NONE : DROPEFFECT_LINK;
    count_ = 0;
    if (!paths.empty() && on_drop) on_drop({p.x, p.y}, std::move(paths));
    return S_OK;
  }

 private:
  HRESULT Over(POINTL p, DWORD* effect) {
    const DWORD allowed = *effect;
    // Nothing is moved or copied; the shelf keeps a reference.
    *effect = count_ == 0                  ? DROPEFFECT_NONE
              : allowed & DROPEFFECT_LINK  ? DROPEFFECT_LINK
              : allowed & DROPEFFECT_COPY  ? DROPEFFECT_COPY
                                           : DROPEFFECT_NONE;
    if (count_ && on_move) on_move({p.x, p.y}, count_);
    return S_OK;
  }

  static std::vector<std::wstring> Paths(IDataObject* d) {
    std::vector<std::wstring> out;
    FORMATETC f{CF_HDROP, nullptr, DVASPECT_CONTENT, -1, TYMED_HGLOBAL};
    STGMEDIUM m{};
    if (!d || FAILED(d->GetData(&f, &m))) return out;
    if (auto drop = static_cast<HDROP>(GlobalLock(m.hGlobal))) {
      const UINT n = DragQueryFileW(drop, 0xFFFFFFFF, nullptr, 0);
      for (UINT i = 0; i < n; ++i) {
        std::wstring p(DragQueryFileW(drop, i, nullptr, 0) + 1, 0);
        p.resize(DragQueryFileW(drop, i, p.data(), (UINT)p.size()));
        out.push_back(std::move(p));
      }
      GlobalUnlock(m.hGlobal);
    }
    ReleaseStgMedium(&m);
    return out;
  }

  int count_ = 0;
};

}  // namespace notch

#endif  // NOTCH_DROP_TARGET_H_
