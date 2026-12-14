#include "files.h"

#include <shobjidl_core.h>

#include <winrt/Windows.ApplicationModel.DataTransfer.h>
#include <winrt/Windows.Data.Pdf.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Storage.h>

#include <algorithm>

namespace notch::tools {

using namespace winrt;
using namespace winrt::Windows::Storage;
using files::Result;

namespace {

// Each tool owns its apartment; callers run them on a worker thread.
struct Apartment {
  Apartment() { init_apartment(); }
  ~Apartment() { uninit_apartment(); }
};

}  // namespace

Result ReadText(const std::wstring& image) {
  Apartment a;
  try {
    const auto file = StorageFile::GetFileFromPathAsync(image).get();
    const auto stream = file.OpenAsync(FileAccessMode::Read).get();
    const auto dec =
        Windows::Graphics::Imaging::BitmapDecoder::CreateAsync(stream).get();
    const auto engine =
        Windows::Media::Ocr::OcrEngine::TryCreateFromUserProfileLanguages();
    if (!engine)
      return {L"Add a language with text recognition in Windows settings."};
    const uint32_t limit = Windows::Media::Ocr::OcrEngine::MaxImageDimension();
    Windows::Graphics::Imaging::BitmapTransform t;
    const uint32_t side = std::max(dec.PixelWidth(), dec.PixelHeight());
    if (side > limit) {
      const double k = (double)limit / side;
      t.ScaledWidth((uint32_t)(dec.PixelWidth() * k));
      t.ScaledHeight((uint32_t)(dec.PixelHeight() * k));
    }
    const auto bmp =
        dec.GetSoftwareBitmapAsync(
               Windows::Graphics::Imaging::BitmapPixelFormat::Bgra8,
               Windows::Graphics::Imaging::BitmapAlphaMode::Premultiplied, t,
               Windows::Graphics::Imaging::ExifOrientationMode::
                   RespectExifOrientation,
               Windows::Graphics::Imaging::ColorManagementMode::
                   DoNotColorManage)
            .get();
    const auto r = engine.RecognizeAsync(bmp).get();
    Result out;
    for (const auto& line : r.Lines()) {
      if (!out.text.empty()) out.text += L"\n";
      out.text += line.Text();
    }
    if (out.text.empty()) out.error = L"No text was found in this picture.";
    return out;
  } catch (const hresult_error&) {
    return {L"The text could not be read."};
  }
}

Result PdfPages(const std::wstring& pdf, const std::wstring& stem,
                int max_pages, int width) {
  Apartment a;
  Result out;
  try {
    const auto file = StorageFile::GetFileFromPathAsync(pdf).get();
    const auto doc =
        Windows::Data::Pdf::PdfDocument::LoadFromFileAsync(file).get();
    if (doc.IsPasswordProtected())
      return {L"This PDF is locked with a password."};
    const uint32_t n =
        max_pages > 0 ? std::min(doc.PageCount(), (uint32_t)max_pages)
                      : doc.PageCount();
    for (uint32_t i = 0; i < n; ++i) {
      const auto page = doc.GetPage(i);
      Windows::Data::Pdf::PdfPageRenderOptions opt;
      if (width > 0) opt.DestinationWidth((uint32_t)width);
      Streams::InMemoryRandomAccessStream mem;
      page.RenderToStreamAsync(mem, opt).get();
      Streams::DataReader reader(mem.GetInputStreamAt(0));
      const auto size = (uint32_t)mem.Size();
      reader.LoadAsync(size).get();
      std::vector<uint8_t> bytes(size);
      reader.ReadBytes(bytes);
      wchar_t num[16];
      swprintf_s(num, L" %0*u.png", n > 99 ? 3 : n > 9 ? 2 : 1, i + 1);
      const std::wstring path = stem + (n == 1 ? std::wstring(L".png") : num);
      // Never replaces a file that is already there.
      HANDLE f = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr,
                             CREATE_NEW, FILE_ATTRIBUTE_NORMAL, nullptr);
      if (f == INVALID_HANDLE_VALUE) {
        out.error = GetLastError() == ERROR_FILE_EXISTS
                        ? L"Those pages were already saved here."
                        : L"The pages could not be written here.";
        return out;
      }
      DWORD wrote = 0;
      WriteFile(f, bytes.data(), (DWORD)bytes.size(), &wrote, nullptr);
      CloseHandle(f);
      out.paths.push_back(path);
    }
  } catch (const hresult_error&) {
    out.error = L"This PDF could not be read.";
  }
  return out;
}

// Called on the window's own thread, as the share sheet belongs to it.
Result Share(HWND owner, const std::vector<std::wstring>& paths) {
  namespace dt = Windows::ApplicationModel::DataTransfer;
  try {
    const auto interop =
        get_activation_factory<dt::DataTransferManager,
                               IDataTransferManagerInterop>();
    dt::DataTransferManager mgr{nullptr};
    check_hresult(interop->GetForWindow(
        owner, guid_of<dt::IDataTransferManager>(), put_abi(mgr)));
    static event_token token{};
    if (token) mgr.DataRequested(token);
    token = mgr.DataRequested([paths](auto&&, const dt::DataRequestedEventArgs& e)
                                  -> fire_and_forget {
      const auto request = e.Request();
      const auto wait = request.GetDeferral();
      request.Data().Properties().Title(
          paths.size() == 1
              ? hstring(paths[0].substr(paths[0].find_last_of(L'\\') + 1))
              : hstring(std::to_wstring(paths.size()) + L" files"));
      auto items = single_threaded_vector<IStorageItem>();
      for (const auto& p : paths) {
        try {
          items.Append(co_await StorageFile::GetFileFromPathAsync(p));
        } catch (const hresult_error&) {
          // a folder, or gone: share the rest
        }
      }
      request.Data().SetStorageItems(items);
      wait.Complete();
    });
    check_hresult(interop->ShowShareUIForWindow(owner));
    return {};
  } catch (const hresult_error&) {
    return {L"Windows could not open sharing."};
  }
}

}  // namespace notch::tools
