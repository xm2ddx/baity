import Darwin
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BaytiMonotonicClock") {
      MonotonicClock.register(messenger: registrar.messenger())
    }
  }
}

/// Boot-bound time for the offline emergency copy's 24-hour lease, the iOS twin
/// of MonotonicClockChannel.kt on `com.bayti/monotonic`.
///
/// `elapsedMs` is CLOCK_MONOTONIC, which keeps counting while the phone sleeps
/// and ignores changes to the date and time. iOS has no boot counter, so
/// `bootCount` carries the kernel boot time in seconds: it changes on every
/// restart. Changing the phone's clock can shift it too, which locks the copy;
/// locking is the safe direction.
enum MonotonicClock {
  private static var channel: FlutterMethodChannel?

  static func register(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "com.bayti/monotonic", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "now" else {
        result(FlutterMethodNotImplemented)
        return
      }
      var boot = timeval()
      var size = MemoryLayout<timeval>.stride
      var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
      guard sysctl(&mib, u_int(mib.count), &boot, &size, nil, 0) == 0, boot.tv_sec > 0 else {
        result(FlutterError(code: "unavailable", message: "Boot time unavailable", details: nil))
        return
      }
      let elapsedMs = Int(clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1_000_000)
      result(["bootCount": Int(boot.tv_sec), "elapsedMs": elapsedMs])
    }
    self.channel = channel
  }
}
