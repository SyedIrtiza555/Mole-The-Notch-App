#ifndef NOTCH_FILES_H_
#define NOTCH_FILES_H_

#include <windows.h>

#include <cstdint>
#include <string>
#include <vector>

// File, picture and shell helpers. Each call is self-contained and may run on
// any thread that has COM initialised; none keeps state.
namespace notch::files {

// Errors are short sentences meant for people; empty means success.
struct Result {
  std::wstring error;
  std::vector<std::wstring> paths;  // what was made
  std::wstring text;
};

// A preview from the shell as PNG bytes; empty when there is none.
std::vector<uint8_t> Thumbnail(const std::wstring& path, int size);

struct ImageJob {
  std::wstring out;        // the file to write; its extension picks the format
  double scale = 1;        // of both sides
  int max_side = 0;        // 0 keeps the size
  int rotate = 0;          // clockwise quarter turns
  double quality = .8;     // JPEG only
};
Result ConvertImage(const std::wstring& path, const ImageJob& job);
// Width and height, zero when it is not a picture.
SIZE ImageSize(const std::wstring& path);

Result Recycle(HWND owner, const std::vector<std::wstring>& paths);
Result Print(const std::wstring& path);
Result Mail(const std::vector<std::wstring>& paths);
Result CopyFiles(const std::vector<std::wstring>& paths);
Result ShowInFolder(const std::wstring& path);
Result OpenWith(HWND owner, const std::wstring& path, const std::wstring& app);
// Programs Windows recommends for this kind of file.
std::vector<std::wstring> Handlers(const std::wstring& path);

// Dialogs. Empty when cancelled.
std::wstring PickFolder(HWND owner, const std::wstring& title);
std::vector<std::wstring> PickFiles(HWND owner, const std::wstring& title,
                                    const std::wstring& name,
                                    const std::wstring& pattern, bool many);
std::wstring SaveAs(HWND owner, const std::wstring& title,
                    const std::wstring& name, const std::wstring& pattern,
                    const std::wstring& file);

// Clipboard pictures. Writes a copied bitmap as PNG.
bool SaveBitmapFile(HBITMAP bmp, const std::wstring& out, SIZE* size);
bool LoadClipboardImage(HWND owner, const std::wstring& path);

// Per-user encryption for sign-in tokens.
std::vector<uint8_t> Protect(const std::vector<uint8_t>& plain);
std::vector<uint8_t> Unprotect(const std::vector<uint8_t>& sealed);

// The connected network's name as Windows shows it, or empty.
std::wstring NetworkName();

// Windows' own accent as 0xRRGGBB, and whether apps are set to light.
struct Look {
  uint32_t accent = 0x0078D4;
  bool light = false;
};
Look WindowsLook();

// Starting with Windows, for this user only.
bool AutoStart();
bool SetAutoStart(bool on);
// "Stick to desktop" in Explorer's menu for files matching [applies] (AQS).
bool StickyVerb();
bool SetStickyVerb(bool on, const std::wstring& applies);

// Minutes east of UTC for an IANA zone at a moment; kNoZone when unknown.
constexpr int kNoZone = 99999;
int ZoneOffset(const std::wstring& zone, int64_t utc_ms);
std::wstring LocalZone();

}  // namespace notch::files

// Runtime pieces that need exceptions; defined in winrt_tools.cpp.
namespace notch::tools {

files::Result ReadText(const std::wstring& image);
// Renders pages as PNG files into a folder; max 0 means all.
files::Result PdfPages(const std::wstring& pdf, const std::wstring& out_stem,
                       int max_pages, int width);
files::Result Share(HWND owner, const std::vector<std::wstring>& paths);

}  // namespace notch::tools

#endif  // NOTCH_FILES_H_
