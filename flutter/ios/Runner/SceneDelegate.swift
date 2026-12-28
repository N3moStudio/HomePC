import UIKit
import Flutter
import LocalAuthentication
import Security

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?
  private let privacyCover = UIView()
  private let homePC = HomePCVault()

  func sceneWillResignActive(_ scene: UIScene) {
    guard let window = window else { return }
    privacyCover.frame = window.bounds
    privacyCover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    privacyCover.backgroundColor = .systemBackground
    window.addSubview(privacyCover)
  }

  func sceneDidBecomeActive(_ scene: UIScene) {
    privacyCover.removeFromSuperview()
  }

  func sceneDidEnterBackground(_ scene: UIScene) {
    homePC.cancel()
  }

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    (UIApplication.shared.delegate as? AppDelegate)?.sceneWillConnect(
      window: window, launchURL: nil)
    if let controller = window?.rootViewController as? FlutterViewController {
      let channel = FlutterMethodChannel(name: "homepc/credentials", binaryMessenger: controller.binaryMessenger)
      channel.setMethodCallHandler(homePC.handle)
    }
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    guard let appDelegate = UIApplication.shared.delegate as? AppDelegate else { return }
    for context in URLContexts {
      _ = appDelegate.application(UIApplication.shared, open: context.url, options: [:])
    }
  }
}

private final class HomePCVault {
  private let defaults = UserDefaults.standard
  private let profileKey = "HomePC.device"
  private var current: LAContext?

  private var item: [String: Any] {
    [kSecClass as String: kSecClassGenericPassword,
     kSecAttrService as String: "HomePC.rustdesk.login",
     kSecAttrSynchronizable as String: false]
  }

  func cancel() {
    current?.invalidate()
    current = nil
  }

  private func clear() -> Bool {
    cancel()
    let status = SecItemDelete(item as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else { return false }
    defaults.removeObject(forKey: profileKey)
    return true
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let unavailable = FlutterError(code: "unavailable", message: "Login unavailable", details: nil)
    switch call.method {
    case "load":
      var profile = defaults.dictionary(forKey: profileKey)
      if profile?["protected"] as? Bool == true {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        profile?["touchID"] = context.biometryType == .touchID
      }
      result(profile)
    case "forget":
      guard clear() else { result(unavailable); return }
      result(nil)
    case "save":
      guard let args = call.arguments as? [String: Any], let host = args["host"] as? String,
            !host.isEmpty, clear() else { result(unavailable); return }
      defaults.set(["host": host, "protected": false], forKey: profileKey)
      if let secret = args["secret"] as? String, !secret.isEmpty {
        guard LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
              let access = SecAccessControlCreateWithFlags(nil,
                kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .biometryCurrentSet, nil)
        else { result(unavailable); return }
        var query = item
        query[kSecAttrAccount as String] = host
        query[kSecAttrAccessControl as String] = access
        query[kSecValueData as String] = Data(secret.utf8)
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else {
          result(unavailable); return
        }
        defaults.set(["host": host, "protected": true], forKey: profileKey)
      }
      result(nil)
    case "unlock":
      guard let host = call.arguments as? String,
            let saved = defaults.dictionary(forKey: profileKey),
            saved["host"] as? String == host, saved["protected"] as? Bool == true,
            current == nil else { result(unavailable); return }
      let context = LAContext()
      current = context
      let base = item
      DispatchQueue.global(qos: .userInitiated).async {
        var query = base
        query[kSecAttrAccount as String] = host
        query[kSecUseAuthenticationContext as String] = context
        query[kSecUseOperationPrompt as String] = "Connect to " + host
        query[kSecReturnData as String] = true
        var data: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &data)
        let secret = (data as? Data).flatMap { String(data: $0, encoding: .utf8) }
        DispatchQueue.main.async {
          guard self.current === context else {
            result(FlutterError(code: "cancelled", message: nil, details: nil)); return
          }
          self.cancel()
          if status == errSecSuccess, let value = secret {
            result(value)
          } else if status == errSecUserCanceled || status == errSecAuthFailed {
            result(FlutterError(code: "cancelled", message: nil, details: nil))
          } else {
            result(unavailable)
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
