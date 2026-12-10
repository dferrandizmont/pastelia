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
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "FavoritesBackupFiles") {
      FavoritesBackupFiles.register(with: registrar)
    }
    // The state of the device (the days of use and the requests) must not
    // travel in the copies of iOS.
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "PasteliaBackup") {
      BackupExclusion.register(with: registrar)
    }
  }
}

/// Leaves a file or a directory out of the copies of the system.
///
/// The copies of iOS include the documents directory of the app, so the
/// state of the device would travel to another phone. Android does not
/// copy it: its rules only carry the favorites and the settings.
final class BackupExclusion: NSObject, FlutterPlugin {
  private static let instance = BackupExclusion()

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "es.pastelia.app/backup",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "excludeFromBackup",
          let path = call.arguments as? String else {
      result(FlutterMethodNotImplemented)
      return
    }
    var url = URL(fileURLWithPath: path)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    do {
      try url.setResourceValues(values)
      result(nil)
    } catch {
      result(FlutterError(
        code: "backup-exclusion-failed",
        message: error.localizedDescription,
        details: nil
      ))
    }
  }
}
