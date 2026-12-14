// Picture, zone, sealing, reading and sound helpers. Works in a temporary
// folder; opens no window and plays nothing.
#include "../runner/native/ambient.h"
#include "../runner/native/files.h"

#include <cstdio>
#include <cstdlib>

using namespace notch;

static int fails = 0;
#define CHECK(c)                                \
  if (!(c)) {                                   \
    ++fails;                                    \
    printf("FAIL line %d: %s\n", __LINE__, #c); \
  }

static HBITMAP Picture(int w, int h, const wchar_t* text) {
  BITMAPINFO bi{};
  bi.bmiHeader = {sizeof(BITMAPINFOHEADER), w, -h, 1, 32, BI_RGB, 0, 0, 0, 0, 0};
  void* bits = nullptr;
  HBITMAP b = CreateDIBSection(nullptr, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
  HDC dc = CreateCompatibleDC(nullptr);
  HGDIOBJ old = SelectObject(dc, b);
  RECT r{0, 0, w, h};
  FillRect(dc, &r, (HBRUSH)GetStockObject(WHITE_BRUSH));
  HFONT f = CreateFontW(-48, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0,
                        CLEARTYPE_QUALITY, 0, L"Segoe UI");
  HGDIOBJ old_font = SelectObject(dc, f);
  DrawTextW(dc, text, -1, &r, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
  GdiFlush();
  SelectObject(dc, old_font);
  SelectObject(dc, old);
  DeleteObject(f);
  DeleteDC(dc);
  // Alpha must be solid for the encoder.
  auto* p = static_cast<uint32_t*>(bits);
  for (int i = 0; i < w * h; ++i) p[i] |= 0xFF000000;
  return b;
}

static int64_t Utc(int y, int m, int d, int h) {
  SYSTEMTIME s{(WORD)y, (WORD)m, 0, (WORD)d, (WORD)h, 0, 0, 0};
  FILETIME f;
  SystemTimeToFileTime(&s, &f);
  const int64_t t = ((int64_t)f.dwHighDateTime << 32) | f.dwLowDateTime;
  return t / 10000 - 11644473600000;
}

static std::wstring Dir() {
  wchar_t tmp[MAX_PATH];
  GetTempPathW(MAX_PATH, tmp);
  std::wstring d = std::wstring(tmp) + L"notch_files_test";
  CreateDirectoryW(d.c_str(), nullptr);
  return d + L"\\";
}

static bool Write(const std::wstring& p, const std::string& s) {
  FILE* f = nullptr;
  if (_wfopen_s(&f, p.c_str(), L"wb") || !f) return false;
  fwrite(s.data(), 1, s.size(), f);
  fclose(f);
  return true;
}

int wmain() {
  if (FAILED(CoInitializeEx(nullptr, COINIT_MULTITHREADED))) return 2;
  const std::wstring dir = Dir();

  // Zones, on both sides of a clock change, and Windows' own names.
  CHECK(files::ZoneOffset(L"Europe/London", Utc(2026, 1, 5, 12)) == 0);
  CHECK(files::ZoneOffset(L"Europe/London", Utc(2026, 7, 5, 12)) == 60);
  CHECK(files::ZoneOffset(L"Europe/London", Utc(2026, 3, 29, 0)) == 0);
  CHECK(files::ZoneOffset(L"Europe/London", Utc(2026, 3, 29, 2)) == 60);
  CHECK(files::ZoneOffset(L"Asia/Kolkata", Utc(2026, 1, 5, 12)) == 330);
  CHECK(files::ZoneOffset(L"Australia/Sydney", Utc(2026, 1, 5, 12)) == 660);
  CHECK(files::ZoneOffset(L"Pacific Standard Time", Utc(2026, 1, 5, 12)) == -480);
  CHECK(files::ZoneOffset(L"Not/AZone", Utc(2026, 1, 5, 12)) == files::kNoZone);
  CHECK(files::ZoneOffset(L"", Utc(2026, 1, 5, 12)) == files::kNoZone);
  CHECK(!files::LocalZone().empty());

  // Sealing: comes back the same, is not readable, and notices a change.
  const std::vector<uint8_t> plain{'s', 'e', 'c', 'r', 'e', 't'};
  auto sealed = files::Protect(plain);
  CHECK(sealed.size() > plain.size());
  CHECK(files::Unprotect(sealed) == plain);
  sealed[sealed.size() / 2] ^= 1;
  CHECK(files::Unprotect(sealed).empty());
  CHECK(files::Unprotect({1, 2, 3}).empty());

  // Pictures.
  const std::wstring png = dir + L"words.png", jpg = dir + L"small.jpg";
  SIZE size{};
  HBITMAP b = Picture(900, 200, L"Hello from Notch");
  CHECK(files::SaveBitmapFile(b, png, &size));
  DeleteObject(b);
  CHECK(size.cx == 900 && size.cy == 200);
  files::ImageJob job;
  job.out = jpg;
  job.scale = .5;
  const auto r = files::ConvertImage(png, job);
  CHECK(r.error.empty() && r.paths.size() == 1);
  SIZE half = files::ImageSize(jpg);
  CHECK(half.cx == 450 && half.cy == 100);
  job = {};
  job.out = dir + L"turned.png";
  job.rotate = 1;
  CHECK(files::ConvertImage(png, job).error.empty());
  SIZE turned = files::ImageSize(job.out);
  CHECK(turned.cx == 200 && turned.cy == 900);
  job = {};
  job.out = dir + L"capped.jpg";
  job.max_side = 300;
  CHECK(files::ConvertImage(png, job).error.empty());
  CHECK(files::ImageSize(job.out).cx == 300);
  const std::wstring junk = dir + L"junk.png";
  Write(junk, "not a picture");
  CHECK(!files::ConvertImage(junk, job).error.empty());
  CHECK(files::ImageSize(junk).cx == 0);
  CHECK(!files::Thumbnail(png, 96).empty());

  // Reading words, and drawing the pages of a PDF.
  const auto text = tools::ReadText(png);
  if (!text.error.empty()) {
    wprintf(L"note: %s\n", text.error.c_str());  // no language pack here
  } else {
    CHECK(text.text.find(L"Notch") != std::wstring::npos);
  }
  CHECK(!tools::ReadText(junk).error.empty());
  std::string pdf = "%PDF-1.4\n";
  std::vector<size_t> at;
  for (const char* o :
       {"<</Type/Catalog/Pages 2 0 R>>", "<</Type/Pages/Count 2/Kids[3 0 R 4 0 R]>>",
        "<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 100]>>",
        "<</Type/Page/Parent 2 0 R/MediaBox[0 0 100 200]>>"}) {
    at.push_back(pdf.size());
    pdf += std::to_string(at.size()) + " 0 obj\n" + o + "\nendobj\n";
  }
  const size_t xref = pdf.size();
  pdf += "xref\n0 5\n0000000000 65535 f \n";
  for (const size_t o : at) {
    char line[32];
    sprintf_s(line, "%010zu 00000 n \n", o);
    pdf += line;
  }
  pdf += "trailer<</Size 5/Root 1 0 R>>\nstartxref\n" + std::to_string(xref) +
         "\n%%EOF";
  Write(dir + L"two.pdf", pdf);
  const auto pages = tools::PdfPages(dir + L"two.pdf", dir + L"two", 0, 400);
  if (!pages.error.empty()) wprintf(L"pdf: %s\n", pages.error.c_str());
  CHECK(pages.paths.size() == 2);
  if (pages.paths.size() == 2) {
    CHECK(files::ImageSize(pages.paths[0]).cx == 400);
    CHECK(files::ImageSize(pages.paths[0]).cy == 200);
  }
  CHECK(!tools::PdfPages(junk, dir + L"x", 0, 400).error.empty());

  // Sounds: audible, never clipped, and joined without a click.
  for (const char* s : {"rain", "brown", "cafe"}) {
    const auto pcm = Ambient::Build({s}, 1);
    CHECK(pcm.size() == (size_t)Ambient::kRate * Ambient::kSeconds);
    double sum = 0;
    int peak = 0;
    for (const int16_t v : pcm) {
      sum += (double)v * v;
      peak = std::max(peak, std::abs((int)v));
    }
    CHECK(peak <= 32767 * .81);
    CHECK(std::sqrt(sum / pcm.size()) > 400);
    if (std::string(s) == "brown") {
      CHECK(std::abs(pcm.back() - pcm.front()) < 3000);
    }
  }
  const auto quiet = Ambient::Build({"brown"}, .1f);
  int peak = 0;
  for (const int16_t v : quiet) peak = std::max(peak, std::abs((int)v));
  CHECK(peak < 2800);

  WIN32_FIND_DATAW f;
  HANDLE h = FindFirstFileW((dir + L"*").c_str(), &f);
  if (h != INVALID_HANDLE_VALUE) {
    do {
      if (f.cFileName[0] != L'.') DeleteFileW((dir + f.cFileName).c_str());
    } while (FindNextFileW(h, &f));
    FindClose(h);
  }
  RemoveDirectoryW(dir.c_str());
  CoUninitialize();
  printf(fails ? "%d failed\n" : "files: all passed\n", fails);
  return fails ? 1 : 0;
}
