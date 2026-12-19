#include "flutter_window.h"

#include <optional>
#include <variant>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::SetFullscreen(bool fullscreen) {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr || !::IsWindow(hwnd)) {
    return false;
  }
  if (fullscreen == is_fullscreen_) {
    return true;
  }

  if (fullscreen) {
    ::SetLastError(0);
    const LONG current_style = ::GetWindowLong(hwnd, GWL_STYLE);
    if (current_style == 0 && ::GetLastError() != 0) {
      return false;
    }
    WINDOWPLACEMENT placement{};
    placement.length = sizeof(WINDOWPLACEMENT);
    if (!::GetWindowPlacement(hwnd, &placement)) {
      return false;
    }

    MONITORINFO monitor_info{};
    monitor_info.cbSize = sizeof(MONITORINFO);
    HMONITOR monitor = ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTOPRIMARY);
    if (!::GetMonitorInfo(monitor, &monitor_info)) {
      return false;
    }

    saved_window_style_ = current_style;
    saved_window_placement_ = placement;

    const LONG style = saved_window_style_ & ~WS_OVERLAPPEDWINDOW;
    ::SetWindowLong(hwnd, GWL_STYLE, style);
    const RECT& rc = monitor_info.rcMonitor;
    if (!::SetWindowPos(hwnd, HWND_TOP, rc.left, rc.top, rc.right - rc.left,
                        rc.bottom - rc.top,
                        SWP_NOOWNERZORDER | SWP_FRAMECHANGED)) {
      ::SetWindowLong(hwnd, GWL_STYLE, saved_window_style_);
      ::SetWindowPlacement(hwnd, &saved_window_placement_);
      return false;
    }
    is_fullscreen_ = true;
    return true;
  }

  ::SetWindowLong(hwnd, GWL_STYLE, saved_window_style_);
  ::SetWindowPlacement(hwnd, &saved_window_placement_);
  ::SetWindowPos(hwnd, nullptr, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_NOOWNERZORDER |
                     SWP_FRAMECHANGED);
  is_fullscreen_ = false;
  return true;
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "com.delfan/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) {
        if (call.method_name() == "setFullscreen") {
          const flutter::EncodableValue* args = call.arguments();
          const bool* fullscreen =
              args != nullptr ? std::get_if<bool>(args) : nullptr;
          if (fullscreen == nullptr) {
            result->Error("INVALID_ARGS",
                          "Expected boolean argument for setFullscreen");
            return;
          }
          if (SetFullscreen(*fullscreen)) {
            result->Success(flutter::EncodableValue(true));
          } else {
            result->Error("WINDOW_UNAVAILABLE",
                          "Application window is no longer active.");
          }
        } else {
          result->NotImplemented();
        }
      });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (window_channel_) {
    window_channel_->SetMethodCallHandler(nullptr);
    window_channel_.reset();
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
