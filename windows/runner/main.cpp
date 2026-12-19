#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

namespace {

// The app's window: win32_window.cpp's class, with the title given below.
constexpr wchar_t kWindowClassName[] = L"FLUTTER_RUNNER_WIN32_WINDOW";
constexpr wchar_t kWindowTitle[] = L"Floresta";

// One app per Windows session. Without it, a second launch (a pinned taskbar
// icon or a shortcut that Windows did not group with the open window, or
// floresta_gui.exe opened again) opened a second window, which reconnected to
// the same florestad: two windows controlling one node.
constexpr wchar_t kInstanceMutexName[] =
    L"Local\\io.github.cristiansolutchak.floresta_gui";

// Brings the running instance's window forward. False when it has none: it
// is still starting, or closing.
bool ShowRunningInstance() {
  HWND window = ::FindWindowW(kWindowClassName, kWindowTitle);
  if (window == nullptr) {
    return false;
  }
  if (::IsIconic(window)) {
    ::ShowWindow(window, SW_RESTORE);
  }
  ::SetForegroundWindow(window);
  return true;
}

// Returns the instance mutex, owned, when this is the only instance. When
// another one runs, brings its window forward and returns nullptr. Waits up
// to 5 s for one that has no window yet (starting) or any more (closing),
// and takes over if it exits meanwhile.
HANDLE ClaimSingleInstance() {
  HANDLE mutex = ::CreateMutexW(nullptr, TRUE, kInstanceMutexName);
  if (mutex == nullptr) {
    // Cannot tell: opening a second window beats not opening at all.
    return INVALID_HANDLE_VALUE;
  }
  if (::GetLastError() != ERROR_ALREADY_EXISTS) {
    return mutex;
  }
  for (int attempt = 0; attempt < 50; ++attempt) {
    if (ShowRunningInstance()) {
      break;
    }
    const DWORD waited = ::WaitForSingleObject(mutex, 100);
    if (waited == WAIT_OBJECT_0 || waited == WAIT_ABANDONED) {
      return mutex;  // the other instance exited
    }
  }
  ::CloseHandle(mutex);
  return nullptr;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  HANDLE instance_mutex = ClaimSingleInstance();
  if (instance_mutex == nullptr) {
    return EXIT_SUCCESS;
  }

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
  // The dashboard's full layout (as on macOS); Create() scales for DPI.
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 820);
  if (!window.Create(kWindowTitle, origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instance_mutex != INVALID_HANDLE_VALUE) {
    ::ReleaseMutex(instance_mutex);
    ::CloseHandle(instance_mutex);
  }
  return EXIT_SUCCESS;
}
