#ifndef NOTCH_UTIL_H_
#define NOTCH_UTIL_H_

#include <windows.h>

#include <string>

namespace notch {

// Marks input synthesised by this app so the hooks ignore it.
constexpr ULONG_PTR kInputTag = 0x4E4F5443;

inline std::string Narrow(const std::wstring& w) {
  if (w.empty()) return {};
  const int n = WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(),
                                    nullptr, 0, nullptr, nullptr);
  std::string s(n, 0);
  WideCharToMultiByte(CP_UTF8, 0, w.data(), (int)w.size(), s.data(), n, nullptr,
                      nullptr);
  return s;
}

inline std::wstring Widen(const std::string& s) {
  if (s.empty()) return {};
  const int n =
      MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), nullptr, 0);
  std::wstring w(n, 0);
  MultiByteToWideChar(CP_UTF8, 0, s.data(), (int)s.size(), w.data(), n);
  return w;
}

// Lower-case executable file name of a process, or empty.
inline std::string ProcessExe(DWORD pid) {
  HANDLE h = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!h) return {};
  wchar_t buf[MAX_PATH * 2];
  DWORD n = ARRAYSIZE(buf);
  std::wstring path;
  if (QueryFullProcessImageNameW(h, 0, buf, &n)) path.assign(buf, n);
  CloseHandle(h);
  const size_t slash = path.find_last_of(L'\\');
  if (slash != std::wstring::npos) path.erase(0, slash + 1);
  for (auto& c : path) c = (wchar_t)towlower(c);
  return Narrow(path);
}

inline DWORD WindowPid(HWND h) {
  DWORD pid = 0;
  GetWindowThreadProcessId(h, &pid);
  return pid;
}

inline std::wstring ClassOf(HWND h) {
  wchar_t buf[128] = L"";
  GetClassNameW(h, buf, ARRAYSIZE(buf));
  return buf;
}

// Desktop, taskbar and shell surfaces are never window-action targets.
inline bool IsShellWindow(HWND h) {
  const std::wstring c = ClassOf(h);
  return c == L"Progman" || c == L"WorkerW" || c == L"Shell_TrayWnd" ||
         c == L"Shell_SecondaryTrayWnd" ||
         c == L"XamlExplorerHostIslandWindow" || c == L"ForegroundStaging" ||
         c == L"MultitaskingViewFrame" || c == L"Windows.UI.Core.CoreWindow";
}

}  // namespace notch

#endif  // NOTCH_UTIL_H_
