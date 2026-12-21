import Cocoa
import CryptoKit
import FlutterMacOS
import LocalAuthentication

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // The few macOS calls no plugin covers (lib/core/platform/macos_bridge.dart).
    let channel = FlutterMethodChannel(
      name: "handu_link/macos",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "biometricDomainState":
        result(MainFlutterWindow.biometricDomainState())
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    super.awakeFromNib()
  }

  /// A SHA-256 of the Touch ID enrolment state, which changes when a
  /// fingerprint is added or removed; nil without Touch ID. The state itself
  /// is opaque and only compared, never shown or sent anywhere.
  static func biometricDomainState() -> String? {
    let context = LAContext()
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error),
      let state = context.evaluatedPolicyDomainState
    else { return nil }
    return SHA256.hash(data: state).map { String(format: "%02x", $0) }.joined()
  }
}
