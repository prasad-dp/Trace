import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var pendingRoute: String?

  func handleIncomingUrl(_ url: URL) -> Bool {
    if url.scheme == "trace" {
      pendingRoute = url.host ?? "draw"
      return true
    }
    return false
  }

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      _ = handleIncomingUrl(url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if handleIncomingUrl(url) {
      return true
    }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "com.trace.launcher/bridge",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )

    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "canOpenUrl":
        guard let args = call.arguments as? [String: Any],
              let urlStr = args["url"] as? String,
              let url = URL(string: urlStr) else {
          result(false)
          return
        }
        result(UIApplication.shared.canOpenURL(url))

      case "performSystemAction":
        guard let args = call.arguments as? [String: Any],
              let action = args["action"] as? String else {
          result("Invalid action")
          return
        }
        result(self?.runSystemAction(action) ?? "Unavailable")

      case "consumePendingLaunchRoute":
        let route = self?.pendingRoute
        self?.pendingRoute = nil
        result(route)

      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func runSystemAction(_ action: String) -> String {
    switch action {
    case "flashlight":
      return toggleTorch()
    case "camera":
      return openSystemUrl("shortcuts://run-shortcut?name=Camera", fallback: "camera://", label: "Opened Camera")
    case "timer", "alarm":
      return openSystemUrl("clock-alarm://", fallback: "shortcuts://", label: "Opened Clock / Shortcuts")
    case "wifiSettings", "bluetoothSettings":
      return openSystemUrl(UIApplication.openSettingsURLString, fallback: nil, label: "Opened Settings")
    default:
      return "Run via iOS Shortcuts for \(action)"
    }
  }

  private func toggleTorch() -> String {
    guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
      return "Flashlight unavailable on this device"
    }
    do {
      try device.lockForConfiguration()
      let next = device.torchMode != .on
      device.torchMode = next ? .on : .off
      device.unlockForConfiguration()
      return next ? "Flashlight ON" : "Flashlight OFF"
    } catch {
      return "Flashlight error: \(error.localizedDescription)"
    }
  }

  private func openSystemUrl(_ primary: String, fallback: String?, label: String) -> String {
    if let url = URL(string: primary), UIApplication.shared.canOpenURL(url) {
      UIApplication.shared.open(url, options: [:], completionHandler: nil)
      return label
    }
    if let fb = fallback, let fbUrl = URL(string: fb), UIApplication.shared.canOpenURL(fbUrl) {
      UIApplication.shared.open(fbUrl, options: [:], completionHandler: nil)
      return label
    }
    return "Configure iOS Shortcuts for \(label)"
  }
}
