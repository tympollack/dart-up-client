#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <string>
#include <vector>

#include "flutter_window.h"
#include "utils.h"

namespace {

constexpr ULONG_PTR kAuthCallbackCopyDataId = 0x44415254;  // 'DART'
constexpr const char* kAuthSchemePrefix = "io.sunshade.dartup://";

void RegisterCustomUrlProtocol() {
  wchar_t exe_path[MAX_PATH] = {};
  DWORD path_len = ::GetModuleFileNameW(nullptr, exe_path, MAX_PATH);
  if (path_len == 0 || path_len >= MAX_PATH) {
    return;
  }

  HKEY protocol_key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER,
                        L"Software\\Classes\\io.sunshade.dartup", 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr,
                        &protocol_key, nullptr) != ERROR_SUCCESS) {
    return;
  }

  const wchar_t description[] = L"URL:Dart Up Protocol";
  ::RegSetValueExW(protocol_key, nullptr, 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(description),
                   static_cast<DWORD>(sizeof(description)));
  const wchar_t empty_val[] = L"";
  ::RegSetValueExW(protocol_key, L"URL Protocol", 0, REG_SZ,
                   reinterpret_cast<const BYTE*>(empty_val),
                   static_cast<DWORD>(sizeof(empty_val)));

  HKEY command_key = nullptr;
  if (::RegCreateKeyExW(protocol_key, L"shell\\open\\command", 0, nullptr,
                        REG_OPTION_NON_VOLATILE, KEY_WRITE, nullptr,
                        &command_key, nullptr) == ERROR_SUCCESS) {
    std::wstring cmd = L"\"";
    cmd += exe_path;
    cmd += L"\" \"%1\"";
    ::RegSetValueExW(
        command_key, nullptr, 0, REG_SZ,
        reinterpret_cast<const BYTE*>(cmd.c_str()),
        static_cast<DWORD>((cmd.size() + 1) * sizeof(wchar_t)));
    ::RegCloseKey(command_key);
  }
  ::RegCloseKey(protocol_key);
}

bool ForwardAuthCallbackIfRunning(const std::vector<std::string>& args) {
  std::string callback_uri;
  for (const auto& arg : args) {
    if (arg.rfind(kAuthSchemePrefix, 0) == 0) {
      callback_uri = arg;
      break;
    }
  }
  if (callback_uri.empty()) {
    return false;
  }

  HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"sd_client");
  if (!existing) {
    return false;
  }

  COPYDATASTRUCT cds = {};
  cds.dwData = kAuthCallbackCopyDataId;
  cds.cbData = static_cast<DWORD>(callback_uri.size());
  cds.lpData = const_cast<char*>(callback_uri.data());
  ::SendMessageW(existing, WM_COPYDATA, 0, reinterpret_cast<LPARAM>(&cds));
  ::SetForegroundWindow(existing);
  return true;
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  if (ForwardAuthCallbackIfRunning(command_line_arguments)) {
    return EXIT_SUCCESS;
  }

  RegisterCustomUrlProtocol();

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"sd_client", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
