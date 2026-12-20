#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "single_instance.h"
#include "utils.h"

#ifndef APPLICATION_NAME
#ifdef _DEBUG
#define APPLICATION_NAME L"Sardry Debug"
#else
#define APPLICATION_NAME L"Sardry"
#endif
#endif

namespace {

// The primary instance may be tearing down its hidden window before it closes
// the mutex. Retry acquiring the mutex briefly so a launch during that window
// can take over as the primary instead of failing.
constexpr int kSingleInstanceRetryAttempts = 20;
constexpr DWORD kSingleInstanceRetryDelayMs = 50;

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Only one instance may run per logon session. A second launch must not
  // touch the database or the Flutter engine; it just brings the existing
  // window to the foreground. This runs before any of that is initialized.
  if (!AcquireSingleInstanceMutex()) {
    if (ActivateExistingInstance()) {
      ReleaseSingleInstance();
      return EXIT_SUCCESS;
    }
    // Close the handle opened for the existing mutex before retrying;
    // AcquireSingleInstanceMutex() leaves g_mutex set when it returns false.
    ReleaseSingleInstance();
    bool acquired = false;
    for (int attempt = 0; attempt < kSingleInstanceRetryAttempts; ++attempt) {
      ::Sleep(kSingleInstanceRetryDelayMs);
      if (AcquireSingleInstanceMutex()) {
        acquired = true;
        break;
      }
      ReleaseSingleInstance();
    }
    if (!acquired) {
      ::OutputDebugStringW(
          L"Sardry: could not activate the running instance");
      return EXIT_FAILURE;
    }
  }

  // Lets later launches ask this process to come to the front. The mutex alone
  // still keeps the application single-instance if this window cannot be made.
  if (!CreateSingleInstanceWindow(instance)) {
    ::OutputDebugStringW(
        L"Sardry: continuing without activation support");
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
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(APPLICATION_NAME, origin, size)) {
    ReleaseSingleInstance();
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  SetSingleInstanceMainWindow(nullptr);
  ReleaseSingleInstance();
  return EXIT_SUCCESS;
}
