#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <ole2.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One instance owns the hooks.
  HANDLE once = ::CreateMutexW(nullptr, TRUE, L"Local\\NotchAppSingleInstance");
  if (!once || ::GetLastError() == ERROR_ALREADY_EXISTS) {
    // Hand the arguments (e.g. --sticky <file> from Explorer) to the island.
    std::string joined;
    for (const auto& a : GetCommandLineArguments()) joined += a + "\n";
    HWND island = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Notch");
    if (island && !joined.empty()) {
      COPYDATASTRUCT cds{kArgsMagic, (DWORD)joined.size(), joined.data()};
      ::SendMessageW(island, WM_COPYDATA, 0, (LPARAM)&cds);
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::OleInitialize(nullptr);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(720, 470);
  if (!window.Create(L"Notch", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::OleUninitialize();
  return EXIT_SUCCESS;
}
