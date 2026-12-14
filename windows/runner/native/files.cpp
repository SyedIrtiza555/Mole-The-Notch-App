#include "files.h"

#include <dpapi.h>
#include <icu.h>
#include <netlistmgr.h>
#include <shellapi.h>
#include <shlobj.h>
#include <shlwapi.h>
#include <shobjidl.h>
#include <wincodec.h>
#include <wrl/client.h>

#include <algorithm>
#include <cmath>

namespace notch::files {
namespace {

using Microsoft::WRL::ComPtr;

ComPtr<IWICImagingFactory> Wic() {
  ComPtr<IWICImagingFactory> f;
  CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
                   IID_PPV_ARGS(&f));
  return f;
}

std::wstring Ext(const std::wstring& p) {
  std::wstring e = PathFindExtensionW(p.c_str());
  for (auto& c : e) c = (wchar_t)towlower(c);
  return e;
}

// Pixels with the camera's rotation already applied.
ComPtr<IWICBitmapSource> Load(IWICImagingFactory* f, const std::wstring& path,
                              ComPtr<IWICBitmapDecoder>* keep) {
  ComPtr<IWICBitmapFrameDecode> frame;
  if (FAILED(f->CreateDecoderFromFilename(path.c_str(), nullptr, GENERIC_READ,
                                          WICDecodeMetadataCacheOnDemand,
                                          keep->ReleaseAndGetAddressOf())) ||
      FAILED((*keep)->GetFrame(0, &frame)))
    return nullptr;
  ComPtr<IWICBitmapSource> src = frame;
  ComPtr<IWICMetadataQueryReader> meta;
  if (SUCCEEDED(frame->GetMetadataQueryReader(&meta))) {
    PROPVARIANT v;
    PropVariantInit(&v);
    if (SUCCEEDED(meta->GetMetadataByName(L"/app1/ifd/{ushort=274}", &v)) &&
        v.vt == VT_UI2) {
      WICBitmapTransformOptions o = WICBitmapTransformRotate0;
      switch (v.uiVal) {
        case 3: o = WICBitmapTransformRotate180; break;
        case 6: o = WICBitmapTransformRotate90; break;
        case 8: o = WICBitmapTransformRotate270; break;
      }
      ComPtr<IWICBitmapFlipRotator> r;
      if (o != WICBitmapTransformRotate0 &&
          SUCCEEDED(f->CreateBitmapFlipRotator(&r)) &&
          SUCCEEDED(r->Initialize(src.Get(), o)))
        src = r;
    }
    PropVariantClear(&v);
  }
  return src;
}

HRESULT SaveBitmap(IWICImagingFactory* f, IWICBitmapSource* src,
                   IStream* stream, REFGUID container, double quality) {
  ComPtr<IWICBitmapEncoder> enc;
  ComPtr<IWICBitmapFrameEncode> frame;
  ComPtr<IPropertyBag2> bag;
  HRESULT hr = f->CreateEncoder(container, nullptr, &enc);
  if (SUCCEEDED(hr)) hr = enc->Initialize(stream, WICBitmapEncoderNoCache);
  if (SUCCEEDED(hr)) hr = enc->CreateNewFrame(&frame, &bag);
  if (SUCCEEDED(hr) && container == GUID_ContainerFormatJpeg) {
    PROPBAG2 opt{};
    opt.pstrName = const_cast<wchar_t*>(L"ImageQuality");
    VARIANT v;
    VariantInit(&v);
    v.vt = VT_R4;
    v.fltVal = (float)std::clamp(quality, .05, 1.0);
    bag->Write(1, &opt, &v);
  }
  if (SUCCEEDED(hr)) hr = frame->Initialize(bag.Get());
  UINT w = 0, h = 0;
  if (SUCCEEDED(hr)) hr = src->GetSize(&w, &h);
  if (SUCCEEDED(hr)) hr = frame->SetSize(w, h);
  WICPixelFormatGUID fmt = container == GUID_ContainerFormatJpeg
                               ? GUID_WICPixelFormat24bppBGR
                               : GUID_WICPixelFormat32bppBGRA;
  if (SUCCEEDED(hr)) hr = frame->SetPixelFormat(&fmt);
  ComPtr<IWICFormatConverter> conv;
  if (SUCCEEDED(hr)) hr = f->CreateFormatConverter(&conv);
  if (SUCCEEDED(hr))
    hr = conv->Initialize(src, fmt, WICBitmapDitherTypeNone, nullptr, 0,
                          WICBitmapPaletteTypeCustom);
  if (SUCCEEDED(hr)) hr = frame->WriteSource(conv.Get(), nullptr);
  if (SUCCEEDED(hr)) hr = frame->Commit();
  if (SUCCEEDED(hr)) hr = enc->Commit();
  return hr;
}

ComPtr<IShellItem> Item(const std::wstring& p) {
  ComPtr<IShellItem> i;
  SHCreateItemFromParsingName(p.c_str(), nullptr, IID_PPV_ARGS(&i));
  return i;
}

ComPtr<IDataObject> DataFor(const std::vector<std::wstring>& paths) {
  std::vector<LPITEMIDLIST> ids;
  for (const auto& p : paths)
    if (LPITEMIDLIST id = ILCreateFromPathW(p.c_str())) ids.push_back(id);
  ComPtr<IDataObject> data;
  LPITEMIDLIST desktop = nullptr;
  SHGetSpecialFolderLocation(nullptr, CSIDL_DESKTOP, &desktop);
  if (!ids.empty())
    SHCreateDataObject(desktop, (UINT)ids.size(),
                       const_cast<LPCITEMIDLIST*>(
                           reinterpret_cast<LPITEMIDLIST*>(ids.data())),
                       nullptr, IID_PPV_ARGS(&data));
  CoTaskMemFree(desktop);
  for (auto* i : ids) ILFree(i);
  return data;
}

std::wstring PathOf(IShellItem* i) {
  std::wstring out;
  PWSTR s = nullptr;
  if (i && SUCCEEDED(i->GetDisplayName(SIGDN_FILESYSPATH, &s))) {
    out = s;
    CoTaskMemFree(s);
  }
  return out;
}

}  // namespace

std::vector<uint8_t> Thumbnail(const std::wstring& path, int size) {
  std::vector<uint8_t> out;
  ComPtr<IShellItemImageFactory> fac;
  if (FAILED(SHCreateItemFromParsingName(path.c_str(), nullptr,
                                         IID_PPV_ARGS(&fac))))
    return out;
  HBITMAP bmp = nullptr;
  if (FAILED(fac->GetImage({size, size}, SIIGBF_RESIZETOFIT, &bmp)) || !bmp)
    return out;
  const auto f = Wic();
  ComPtr<IWICBitmap> wb;
  ComPtr<IStream> mem;
  if (f &&
      SUCCEEDED(f->CreateBitmapFromHBITMAP(bmp, nullptr,
                                           WICBitmapUseAlpha, &wb)) &&
      SUCCEEDED(CreateStreamOnHGlobal(nullptr, TRUE, &mem)) &&
      SUCCEEDED(SaveBitmap(f.Get(), wb.Get(), mem.Get(),
                           GUID_ContainerFormatPng, 1))) {
    HGLOBAL g = nullptr;
    STATSTG st{};
    mem->Stat(&st, STATFLAG_NONAME);
    if (SUCCEEDED(GetHGlobalFromStream(mem.Get(), &g))) {
      const auto* p = static_cast<const uint8_t*>(GlobalLock(g));
      if (p) out.assign(p, p + st.cbSize.QuadPart);
      GlobalUnlock(g);
    }
  }
  DeleteObject(bmp);
  return out;
}

SIZE ImageSize(const std::wstring& path) {
  const auto f = Wic();
  ComPtr<IWICBitmapDecoder> keep;
  UINT w = 0, h = 0;
  if (f)
    if (auto s = Load(f.Get(), path, &keep)) s->GetSize(&w, &h);
  return {(LONG)w, (LONG)h};
}

Result ConvertImage(const std::wstring& path, const ImageJob& job) {
  const auto f = Wic();
  if (!f) return {L"Pictures are not available on this PC."};
  ComPtr<IWICBitmapDecoder> keep;
  ComPtr<IWICBitmapSource> src = Load(f.Get(), path, &keep);
  if (!src) return {L"This file is not a picture Windows can read."};
  UINT w = 0, h = 0;
  src->GetSize(&w, &h);
  double k = job.scale;
  if (job.max_side > 0) k = std::min(k, (double)job.max_side / std::max(w, h));
  if (k < .9999 && k > 0) {
    ComPtr<IWICBitmapScaler> s;
    if (FAILED(f->CreateBitmapScaler(&s)) ||
        FAILED(s->Initialize(src.Get(), std::max(1u, (UINT)std::lround(w * k)),
                             std::max(1u, (UINT)std::lround(h * k)),
                             WICBitmapInterpolationModeHighQualityCubic)))
      return {L"The picture could not be resized."};
    src = s;
  }
  const int turn = ((job.rotate % 4) + 4) % 4;
  if (turn) {
    // The rotator reads out of order, so give it pixels in memory.
    ComPtr<IWICBitmap> copy;
    ComPtr<IWICBitmapFlipRotator> r;
    if (FAILED(f->CreateBitmapFromSource(src.Get(), WICBitmapCacheOnLoad,
                                         &copy)) ||
        FAILED(f->CreateBitmapFlipRotator(&r)) ||
        FAILED(r->Initialize(copy.Get(), (WICBitmapTransformOptions)turn)))
      return {L"The picture could not be turned."};
    src = r;
  }
  const std::wstring e = Ext(job.out);
  const GUID* c = e == L".jpg" || e == L".jpeg" ? &GUID_ContainerFormatJpeg
                  : e == L".bmp"                ? &GUID_ContainerFormatBmp
                  : e == L".tif" || e == L".tiff" ? &GUID_ContainerFormatTiff
                                                  : &GUID_ContainerFormatPng;
  ComPtr<IWICStream> st;
  if (FAILED(f->CreateStream(&st)) ||
      FAILED(st->InitializeFromFilename(job.out.c_str(), GENERIC_WRITE)))
    return {L"The new file could not be written here."};
  if (FAILED(SaveBitmap(f.Get(), src.Get(), st.Get(), *c, job.quality))) {
    st.Reset();
    DeleteFileW(job.out.c_str());
    return {L"The picture could not be saved."};
  }
  return {L"", {job.out}};
}

Result Recycle(HWND owner, const std::vector<std::wstring>& paths) {
  ComPtr<IFileOperation> op;
  if (FAILED(CoCreateInstance(CLSID_FileOperation, nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&op))))
    return {L"Files could not be removed."};
  op->SetOwnerWindow(owner);
  // Only ever to the Recycle Bin: a file that cannot go there is kept.
  op->SetOperationFlags(FOFX_RECYCLEONDELETE | FOF_NOCONFIRMATION |
                        FOF_SILENT | FOFX_EARLYFAILURE);
  for (const auto& p : paths)
    if (auto i = Item(p)) op->DeleteItem(i.Get(), nullptr);
  BOOL aborted = FALSE;
  if (FAILED(op->PerformOperations()) ||
      (SUCCEEDED(op->GetAnyOperationsAborted(&aborted)) && aborted))
    return {L"Some files could not go to the Recycle Bin."};
  return {};
}

Result Print(const std::wstring& path) {
  const auto r = (INT_PTR)ShellExecuteW(nullptr, L"print", path.c_str(),
                                        nullptr, nullptr, SW_HIDE);
  return r > 32 ? Result{} : Result{L"No app on this PC can print this file."};
}

Result Mail(const std::vector<std::wstring>& paths) {
  // The shell's own "Mail recipient" target.
  static const CLSID kSendMail = {
      0x9E56BE60, 0xC50F, 0x11CF,
      {0x9A, 0x2C, 0x00, 0xA0, 0xC9, 0x0A, 0x90, 0xCE}};
  ComPtr<IDropTarget> t;
  const auto data = DataFor(paths);
  if (!data || FAILED(CoCreateInstance(kSendMail, nullptr, CLSCTX_ALL,
                                       IID_PPV_ARGS(&t))))
    return {L"No mail app is set up."};
  DWORD effect = DROPEFFECT_COPY;
  const POINTL at{0, 0};
  if (FAILED(t->DragEnter(data.Get(), MK_LBUTTON, at, &effect)) ||
      FAILED(t->Drop(data.Get(), MK_LBUTTON, at, &effect)))
    return {L"No mail app is set up."};
  return {};
}

Result CopyFiles(const std::vector<std::wstring>& paths) {
  const auto data = DataFor(paths);
  // Flushed at once, so nothing depends on this thread staying.
  if (!data || FAILED(OleSetClipboard(data.Get())) ||
      FAILED(OleFlushClipboard()))
    return {L"The files could not be copied."};
  return {};
}

Result ShowInFolder(const std::wstring& path) {
  LPITEMIDLIST id = ILCreateFromPathW(path.c_str());
  if (!id) return {L"That file is no longer there."};
  const HRESULT hr = SHOpenFolderAndSelectItems(id, 0, nullptr, 0);
  ILFree(id);
  return SUCCEEDED(hr) ? Result{} : Result{L"The folder could not be opened."};
}

std::vector<std::wstring> Handlers(const std::wstring& path) {
  std::vector<std::wstring> out;
  ComPtr<IEnumAssocHandlers> e;
  if (FAILED(SHAssocEnumHandlers(PathFindExtensionW(path.c_str()),
                                 ASSOC_FILTER_RECOMMENDED, &e)))
    return out;
  ComPtr<IAssocHandler> h;
  while (out.size() < 6 &&
         e->Next(1, h.ReleaseAndGetAddressOf(), nullptr) == S_OK) {
    PWSTR s = nullptr;
    if (SUCCEEDED(h->GetUIName(&s))) {
      out.emplace_back(s);
      CoTaskMemFree(s);
    }
  }
  return out;
}

Result OpenWith(HWND owner, const std::wstring& path, const std::wstring& app) {
  if (app.empty()) {
    OPENASINFO info{path.c_str(), nullptr, OAIF_EXEC | OAIF_HIDE_REGISTRATION};
    SHOpenWithDialog(owner, &info);
    return {};
  }
  ComPtr<IEnumAssocHandlers> e;
  if (SUCCEEDED(SHAssocEnumHandlers(PathFindExtensionW(path.c_str()),
                                    ASSOC_FILTER_RECOMMENDED, &e))) {
    ComPtr<IAssocHandler> h;
    while (e->Next(1, h.ReleaseAndGetAddressOf(), nullptr) == S_OK) {
      PWSTR s = nullptr;
      const bool hit = SUCCEEDED(h->GetUIName(&s)) && app == s;
      CoTaskMemFree(s);
      if (!hit) continue;
      const auto data = DataFor({path});
      if (data && SUCCEEDED(h->Invoke(data.Get()))) return {};
      break;
    }
  }
  return {L"That app could not open the file."};
}

std::wstring PickFolder(HWND owner, const std::wstring& title) {
  ComPtr<IFileOpenDialog> d;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&d))))
    return {};
  d->SetOptions(FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM);
  d->SetTitle(title.c_str());
  ComPtr<IShellItem> i;
  return SUCCEEDED(d->Show(owner)) && SUCCEEDED(d->GetResult(&i))
             ? PathOf(i.Get())
             : std::wstring();
}

std::vector<std::wstring> PickFiles(HWND owner, const std::wstring& title,
                                    const std::wstring& name,
                                    const std::wstring& pattern, bool many) {
  std::vector<std::wstring> out;
  ComPtr<IFileOpenDialog> d;
  if (FAILED(CoCreateInstance(CLSID_FileOpenDialog, nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&d))))
    return out;
  d->SetOptions(FOS_FORCEFILESYSTEM | FOS_FILEMUSTEXIST |
                (many ? FOS_ALLOWMULTISELECT : 0));
  d->SetTitle(title.c_str());
  const COMDLG_FILTERSPEC spec{name.c_str(), pattern.c_str()};
  if (!pattern.empty()) d->SetFileTypes(1, &spec);
  ComPtr<IShellItemArray> list;
  if (FAILED(d->Show(owner)) || FAILED(d->GetResults(&list))) return out;
  DWORD n = 0;
  list->GetCount(&n);
  for (DWORD k = 0; k < n; ++k) {
    ComPtr<IShellItem> i;
    if (SUCCEEDED(list->GetItemAt(k, &i))) out.push_back(PathOf(i.Get()));
  }
  return out;
}

std::wstring SaveAs(HWND owner, const std::wstring& title,
                    const std::wstring& name, const std::wstring& pattern,
                    const std::wstring& file) {
  ComPtr<IFileSaveDialog> d;
  if (FAILED(CoCreateInstance(CLSID_FileSaveDialog, nullptr, CLSCTX_ALL,
                              IID_PPV_ARGS(&d))))
    return {};
  d->SetTitle(title.c_str());
  const COMDLG_FILTERSPEC spec{name.c_str(), pattern.c_str()};
  d->SetFileTypes(1, &spec);
  if (pattern.size() > 2) d->SetDefaultExtension(pattern.c_str() + 2);
  d->SetFileName(file.c_str());
  ComPtr<IShellItem> i;
  return SUCCEEDED(d->Show(owner)) && SUCCEEDED(d->GetResult(&i))
             ? PathOf(i.Get())
             : std::wstring();
}

bool SaveBitmapFile(HBITMAP bmp, const std::wstring& out, SIZE* size) {
  BITMAP info{};
  GetObjectW(bmp, sizeof(info), &info);
  *size = {info.bmWidth, info.bmHeight};
  // About 64 megapixels; larger pictures are not kept.
  if (info.bmWidth <= 0 || info.bmHeight <= 0 ||
      (int64_t)info.bmWidth * info.bmHeight > 64000000)
    return false;
  const auto f = Wic();
  ComPtr<IWICBitmap> wb;
  ComPtr<IWICStream> st;
  return f &&
         SUCCEEDED(f->CreateBitmapFromHBITMAP(bmp, nullptr,
                                              WICBitmapIgnoreAlpha, &wb)) &&
         SUCCEEDED(f->CreateStream(&st)) &&
         SUCCEEDED(st->InitializeFromFilename(out.c_str(), GENERIC_WRITE)) &&
         SUCCEEDED(SaveBitmap(f.Get(), wb.Get(), st.Get(),
                              GUID_ContainerFormatPng, 1));
}

bool LoadClipboardImage(HWND owner, const std::wstring& path) {
  const auto f = Wic();
  ComPtr<IWICBitmapDecoder> keep;
  if (!f) return false;
  ComPtr<IWICBitmapSource> src = Load(f.Get(), path, &keep);
  if (!src) return false;
  UINT w = 0, h = 0;
  src->GetSize(&w, &h);
  ComPtr<IWICFormatConverter> conv;
  if (FAILED(f->CreateFormatConverter(&conv)) ||
      FAILED(conv->Initialize(src.Get(), GUID_WICPixelFormat32bppBGRA,
                              WICBitmapDitherTypeNone, nullptr, 0,
                              WICBitmapPaletteTypeCustom)))
    return false;
  const size_t stride = (size_t)w * 4, bytes = stride * h;
  HGLOBAL g = GlobalAlloc(GMEM_MOVEABLE, sizeof(BITMAPINFOHEADER) + bytes);
  if (!g) return false;
  auto* bi = static_cast<BITMAPINFOHEADER*>(GlobalLock(g));
  *bi = {sizeof(BITMAPINFOHEADER), (LONG)w, (LONG)h, 1, 32, BI_RGB,
         (DWORD)bytes};
  auto* px = reinterpret_cast<BYTE*>(bi + 1);
  bool ok = true;
  for (UINT y = 0; ok && y < h; ++y) {  // a DIB is stored bottom up
    const WICRect r{0, (INT)y, (INT)w, 1};
    ok = SUCCEEDED(conv->CopyPixels(&r, (UINT)stride, (UINT)stride,
                                    px + (size_t)(h - 1 - y) * stride));
  }
  GlobalUnlock(g);
  if (!ok || !OpenClipboard(owner)) {
    GlobalFree(g);
    return false;
  }
  EmptyClipboard();
  ok = SetClipboardData(CF_DIB, g) != nullptr;
  if (!ok) GlobalFree(g);
  CloseClipboard();
  return ok;
}

std::vector<uint8_t> Protect(const std::vector<uint8_t>& plain) {
  DATA_BLOB in{(DWORD)plain.size(), const_cast<BYTE*>(plain.data())}, out{};
  std::vector<uint8_t> v;
  if (CryptProtectData(&in, L"Notch", nullptr, nullptr, nullptr,
                       CRYPTPROTECT_UI_FORBIDDEN, &out)) {
    v.assign(out.pbData, out.pbData + out.cbData);
    LocalFree(out.pbData);
  }
  return v;
}

std::vector<uint8_t> Unprotect(const std::vector<uint8_t>& sealed) {
  DATA_BLOB in{(DWORD)sealed.size(), const_cast<BYTE*>(sealed.data())}, out{};
  std::vector<uint8_t> v;
  if (CryptUnprotectData(&in, nullptr, nullptr, nullptr, nullptr,
                         CRYPTPROTECT_UI_FORBIDDEN, &out)) {
    v.assign(out.pbData, out.pbData + out.cbData);
    SecureZeroMemory(out.pbData, out.cbData);
    LocalFree(out.pbData);
  }
  return v;
}

std::wstring NetworkName() {
  std::wstring out;
  ComPtr<INetworkListManager> m;
  ComPtr<IEnumNetworks> e;
  ComPtr<INetwork> n;
  if (SUCCEEDED(CoCreateInstance(CLSID_NetworkListManager, nullptr, CLSCTX_ALL,
                                 IID_PPV_ARGS(&m))) &&
      SUCCEEDED(m->GetNetworks(NLM_ENUM_NETWORK_CONNECTED, &e)) &&
      e->Next(1, &n, nullptr) == S_OK) {
    BSTR s = nullptr;
    if (SUCCEEDED(n->GetName(&s)) && s) out = s;
    SysFreeString(s);
  }
  return out;
}

int ZoneOffset(const std::wstring& zone, int64_t utc_ms) {
  UErrorCode e = U_ZERO_ERROR;
  // Unknown names quietly become GMT, so check the name first.
  UChar canon[96];
  UBool system_id = 0;
  ucal_getCanonicalTimeZoneID(reinterpret_cast<const UChar*>(zone.c_str()),
                              (int32_t)zone.size(), canon, 96, &system_id, &e);
  std::wstring id = zone;
  if (U_FAILURE(e)) {
    // Some calendars use Windows' own names for zones.
    e = U_ZERO_ERROR;
    UChar iana[96]{};
    const int32_t n = ucal_getTimeZoneIDForWindowsID(
        reinterpret_cast<const UChar*>(zone.c_str()), (int32_t)zone.size(),
        nullptr, iana, 96, &e);
    if (U_FAILURE(e) || n <= 0) return kNoZone;
    id.assign(reinterpret_cast<wchar_t*>(iana), n);
  }
  UCalendar* c = ucal_open(reinterpret_cast<const UChar*>(id.c_str()),
                           (int32_t)id.size(), "en", UCAL_GREGORIAN, &e);
  if (U_FAILURE(e)) return kNoZone;
  ucal_setMillis(c, (UDate)utc_ms, &e);
  const int32_t ms = ucal_get(c, UCAL_ZONE_OFFSET, &e) +
                     ucal_get(c, UCAL_DST_OFFSET, &e);
  ucal_close(c);
  return U_FAILURE(e) ? kNoZone : ms / 60000;
}

std::wstring LocalZone() {
  UErrorCode e = U_ZERO_ERROR;
  UChar buf[96]{};
  const int32_t n = ucal_getDefaultTimeZone(buf, 96, &e);
  return U_FAILURE(e) ? std::wstring()
                      : std::wstring(reinterpret_cast<wchar_t*>(buf), n);
}

namespace {
constexpr wchar_t kRunKey[] =
    L"Software\\Microsoft\\Windows\\CurrentVersion\\Run";

bool ReadDword(const wchar_t* key, const wchar_t* name, DWORD* v) {
  DWORD size = sizeof(*v);
  return RegGetValueW(HKEY_CURRENT_USER, key, name, RRF_RT_REG_DWORD, nullptr,
                      v, &size) == ERROR_SUCCESS;
}
}  // namespace

Look WindowsLook() {
  Look l;
  DWORD v = 0;
  // Stored as ABGR.
  if (ReadDword(L"Software\\Microsoft\\Windows\\DWM", L"AccentColor", &v))
    l.accent = ((v & 0xFF) << 16) | (v & 0xFF00) | ((v >> 16) & 0xFF);
  if (ReadDword(
          L"Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize",
          L"AppsUseLightTheme", &v))
    l.light = v != 0;
  return l;
}

bool AutoStart() {
  DWORD size = 0;
  return RegGetValueW(HKEY_CURRENT_USER, kRunKey, L"Notch", RRF_RT_REG_SZ,
                      nullptr, nullptr, &size) == ERROR_SUCCESS;
}

bool SetAutoStart(bool on) {
  if (!on) {
    const LSTATUS s = RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, L"Notch");
    return s == ERROR_SUCCESS || s == ERROR_FILE_NOT_FOUND;
  }
  wchar_t exe[MAX_PATH];
  const DWORD n = GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (!n || n >= MAX_PATH) return false;
  const std::wstring v = L"\"" + std::wstring(exe) + L"\"";
  return RegSetKeyValueW(HKEY_CURRENT_USER, kRunKey, L"Notch", REG_SZ,
                         v.c_str(), (DWORD)((v.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

constexpr wchar_t kVerbKey[] =
    L"Software\\Classes\\*\\shell\\NotchSticky";

bool StickyVerb() {
  HKEY k = nullptr;
  if (RegOpenKeyExW(HKEY_CURRENT_USER, kVerbKey, 0, KEY_READ, &k) !=
      ERROR_SUCCESS)
    return false;
  RegCloseKey(k);
  return true;
}

bool SetStickyVerb(bool on, const std::wstring& applies) {
  if (!on) {
    const LSTATUS s = RegDeleteTreeW(HKEY_CURRENT_USER, kVerbKey);
    return s == ERROR_SUCCESS || s == ERROR_FILE_NOT_FOUND;
  }
  wchar_t exe[MAX_PATH];
  const DWORD n = GetModuleFileNameW(nullptr, exe, MAX_PATH);
  if (!n || n >= MAX_PATH) return false;
  auto set = [](const wchar_t* key, const wchar_t* name,
                const std::wstring& v) {
    return RegSetKeyValueW(HKEY_CURRENT_USER, key, name, REG_SZ, v.c_str(),
                           (DWORD)((v.size() + 1) * sizeof(wchar_t))) ==
           ERROR_SUCCESS;
  };
  const std::wstring cmd =
      std::wstring(kVerbKey) + L"\\command";
  return set(kVerbKey, nullptr, L"Stick to desktop") &&
         set(kVerbKey, L"Icon", std::wstring(exe)) &&
         (applies.empty() || set(kVerbKey, L"AppliesTo", applies)) &&
         set(cmd.c_str(), nullptr,
             L"\"" + std::wstring(exe) + L"\" --sticky \"%1\"");
}

}  // namespace notch::files
