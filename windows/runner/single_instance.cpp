#include "single_instance.h"

#ifndef APPLICATION_ID_WIDE
#ifdef _DEBUG
#define APPLICATION_ID_WIDE L"com.tomadoi.app.sardry.debug"
#else
#define APPLICATION_ID_WIDE L"com.tomadoi.app.sardry"
#endif
#endif

namespace {

// Only one instance may run per logon session. "Local\\" keeps the mutex
// private to the session, so separate users can each run their own instance.
constexpr const wchar_t kMutexName[] = L"Local\\" APPLICATION_ID_WIDE;

// Unique class name of the hidden window that relays activation requests.
constexpr const wchar_t kWindowClassName[] =
    L"SardrySingleInstanceWindow-" APPLICATION_ID_WIDE;

// Private message asking the primary instance to show its main window.
constexpr UINT kActivateMessage = WM_APP + 1;

// A second instance can start while the primary is still creating its window,
// so look for the hidden window for up to about one second.
constexpr int kFindWindowAttempts = 20;
constexpr DWORD kFindWindowRetryDelayMs = 50;

HANDLE g_mutex = nullptr;
HWND g_message_window = nullptr;
HWND g_main_window = nullptr;
bool g_class_registered = false;

// Set when an activation request arrives before the main window exists.
bool g_activation_pending = false;

// Set by the Dart side once shutdown has started. Activates are then ignored so
// that the window hidden for the shutdown wait is not shown again.
bool g_quitting = false;

// Brings the main window to the foreground, restoring it from a minimized or
// hidden state. The Dart side hides the window with SW_HIDE (for example when
// it is stored in the tray), which SW_SHOW reverses.
void ActivateMainWindow() {
  if (g_quitting) {
    // The process is shutting down; do not show the window again and do not
    // leave a pending request behind.
    return;
  }
  if (g_main_window == nullptr || !IsWindow(g_main_window)) {
    // Only a window that has not been created yet can be activated later; a
    // destroyed window must not be revived.
    g_activation_pending = g_main_window == nullptr;
    return;
  }

  if (IsIconic(g_main_window)) {
    ShowWindow(g_main_window, SW_RESTORE);
  } else {
    ShowWindow(g_main_window, SW_SHOW);
  }
  BringWindowToTop(g_main_window);
  SetWindowPos(g_main_window, HWND_TOP, 0, 0, 0, 0,
               SWP_NOMOVE | SWP_NOSIZE | SWP_SHOWWINDOW);
  SetForegroundWindow(g_main_window);
}

LRESULT CALLBACK MessageWindowProc(HWND window,
                                   UINT const message,
                                   WPARAM const wparam,
                                   LPARAM const lparam) {
  if (message == kActivateMessage) {
    ActivateMainWindow();
    return 0;
  }
  return DefWindowProc(window, message, wparam, lparam);
}

}  // namespace

bool AcquireSingleInstanceMutex() {
  g_mutex = CreateMutexW(nullptr, FALSE, kMutexName);
  if (g_mutex == nullptr) {
    const DWORD error = GetLastError();
    // ERROR_ACCESS_DENIED means a primary instance running at a higher
    // integrity level (for example elevated) owns the mutex and this process
    // cannot open it. Treat that as an existing instance so a second launch
    // never opens the same database from two processes.
    return error != ERROR_ACCESS_DENIED;
  }
  return GetLastError() != ERROR_ALREADY_EXISTS;
}

bool CreateSingleInstanceWindow(HINSTANCE instance) {
  WNDCLASS window_class{};
  window_class.hInstance = instance;
  window_class.lpfnWndProc = MessageWindowProc;
  window_class.lpszClassName = kWindowClassName;
  if (!RegisterClassW(&window_class) &&
      GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
    OutputDebugStringW(
        L"Sardry: failed to register the single-instance window class");
    return false;
  }
  g_class_registered = true;

  // Invisible top-level window: it only exists to receive kActivateMessage on
  // the thread that runs the message loop. WS_POPUP keeps it off the taskbar.
  g_message_window =
      CreateWindowExW(0, kWindowClassName, L"", WS_POPUP, 0, 0, 0, 0, nullptr,
                      nullptr, instance, nullptr);
  if (g_message_window == nullptr) {
    OutputDebugStringW(
        L"Sardry: failed to create the single-instance window");
    return false;
  }

  // Accept the activation message from lower integrity levels as well (UIPI).
  ChangeWindowMessageFilterEx(g_message_window, kActivateMessage, MSGFLT_ALLOW,
                              nullptr);
  return true;
}

void SetSingleInstanceMainWindow(HWND window) {
  g_main_window = window;
  if (window == nullptr) {
    // The message loop has finished; there is nothing left to activate.
    return;
  }
  if (g_activation_pending) {
    g_activation_pending = false;
    ActivateMainWindow();
  }
}

void SetSingleInstanceQuitting(bool quitting) { g_quitting = quitting; }

bool IsSingleInstanceQuitting() { return g_quitting; }

bool ActivateExistingInstance() {
  HWND window = FindWindowW(kWindowClassName, nullptr);
  for (int attempt = 1; window == nullptr && attempt < kFindWindowAttempts;
       ++attempt) {
    Sleep(kFindWindowRetryDelayMs);
    window = FindWindowW(kWindowClassName, nullptr);
  }
  if (window == nullptr) {
    OutputDebugStringW(
        L"Sardry: could not find the running instance's window");
    return false;
  }

  DWORD process_id = 0;
  GetWindowThreadProcessId(window, &process_id);
  if (process_id != 0) {
    // Allow the primary instance to take the foreground on our behalf.
    AllowSetForegroundWindow(process_id);
  }
  if (!PostMessageW(window, kActivateMessage, 0, 0)) {
    OutputDebugStringW(
        L"Sardry: failed to post the activation message");
    return false;
  }
  return true;
}

void ReleaseSingleInstance() {
  if (g_message_window != nullptr) {
    DestroyWindow(g_message_window);
    g_message_window = nullptr;
  }
  if (g_class_registered) {
    UnregisterClassW(kWindowClassName, GetModuleHandle(nullptr));
    g_class_registered = false;
  }
  if (g_mutex != nullptr) {
    CloseHandle(g_mutex);
    g_mutex = nullptr;
  }
}
