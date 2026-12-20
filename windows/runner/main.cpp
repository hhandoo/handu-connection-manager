#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"handuLINK", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  // When the app asks Flutter to quit (its own close button, the updater),
  // the loop above ends with the window still open. Close it here, exactly as
  // closing the window does (DestroyWindow hides it, then Flutter shuts down
  // in WM_DESTROY), while COM is still up. Left to ~FlutterWindow, Flutter
  // shut down from inside a destructor: window messages reached a
  // half-destroyed controller and the process crashed (0xC000041D), and
  // Windows kept the frozen window up while it reported the crash.
  if (HWND hwnd = window.GetHandle()) {
    ::DestroyWindow(hwnd);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
