import Flutter
import UIKit
import UniformTypeIdentifiers

final class FavoritesBackupFiles: NSObject, FlutterPlugin, UIDocumentPickerDelegate,
  UIAdaptivePresentationControllerDelegate {
  private enum Operation {
    case open(maxBytes: Int)
    case save(directory: URL)
  }

  private final class Selection {
    let operation: Operation
    let result: FlutterResult

    init(_ operation: Operation, result: @escaping FlutterResult) {
      self.operation = operation
      self.result = result
    }
  }

  // Serialize staging and cleanup so detaching during a write cannot orphan the file.
  private static let temporaryFiles = DispatchQueue(
    label: "es.pastelia.app.favorites_backup.temporary_files", qos: .userInitiated
  )

  private var registrar: FlutterPluginRegistrar?
  private weak var picker: UIDocumentPickerViewController?
  private var pending: Selection?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "es.pastelia.app/favorites_backup",
      binaryMessenger: registrar.messenger()
    )
    let instance = FavoritesBackupFiles()
    instance.registrar = registrar
    registrar.publish(instance)
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    self.registrar = nil
    let picker = self.picker
    finish(Self.error("UNAVAILABLE"))
    picker?.dismiss(animated: false)
  }

  deinit {
    Self.removeTemporaryDirectory(for: pending?.operation)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "recoverLostSelection" {
      result(nil)
      return
    }
    guard pending == nil else {
      result(Self.error("BUSY"))
      return
    }
    let arguments = call.arguments as? [String: Any]
    switch call.method {
    case "open":
      guard let maxBytes = arguments?["maxBytes"] as? Int, maxBytes > 0 else {
        result(Self.error("INVALID_ARGUMENTS"))
        return
      }
      pending = Selection(.open(maxBytes: maxBytes), result: result)
      present(UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false))
    case "save":
      guard let name = arguments?["name"] as? String, name.hasSuffix(".json"), !name.contains("/"),
        let bytes = arguments?["bytes"] as? FlutterStandardTypedData
      else {
        result(Self.error("INVALID_ARGUMENTS"))
        return
      }
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
        UUID().uuidString, isDirectory: true
      )
      let file = directory.appendingPathComponent(name, isDirectory: false)
      let selection = Selection(.save(directory: directory), result: result)
      pending = selection
      let data = bytes.data
      Self.temporaryFiles.async { [weak self, weak selection] in
        let written: Bool
        do {
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
          try data.write(to: file)
          written = true
        } catch {
          written = false
        }
        DispatchQueue.main.async { [weak self, weak selection] in
          guard let self, let selection, self.pending === selection else { return }
          guard written else {
            self.finish(Self.error("IO"))
            return
          }
          self.present(UIDocumentPickerViewController(forExporting: [file], asCopy: true))
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func present(_ picker: UIDocumentPickerViewController) {
    guard let presenter = registrar?.viewController, presenter.viewIfLoaded?.window != nil else {
      finish(Self.error("UNAVAILABLE"))
      return
    }
    guard presenter.presentedViewController == nil,
      !presenter.isBeingDismissed, !presenter.isBeingPresented else {
      finish(Self.error("BUSY"))
      return
    }
    self.picker = picker
    picker.delegate = self
    picker.presentationController?.delegate = self
    // The document picker of iOS 26 is presented asynchronously, so check
    // that it got on screen once the presentation completes.
    presenter.present(picker, animated: true) { [weak self, weak picker] in
      guard let self, let picker, self.picker === picker else { return }
      if picker.presentingViewController == nil { self.finish(Self.error("BUSY")) }
    }
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard picker === controller, let pending else { return }
    picker = nil
    guard let url = urls.first else {
      finish(Self.error("IO"))
      return
    }
    switch pending.operation {
    case .save:
      finish(true)
    case .open(let maxBytes):
      DispatchQueue.global(qos: .userInitiated).async { [weak self, weak pending] in
        let response = Self.read(url, maxBytes: maxBytes)
        DispatchQueue.main.async { [weak self, weak pending] in
          guard let self, let pending, self.pending === pending else { return }
          self.finish(response)
        }
      }
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    if picker === controller { finish(nil) }
  }

  func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
    if picker === presentationController.presentedViewController { finish(nil) }
  }

  private func finish(_ response: Any?) {
    guard let pending else { return }
    self.pending = nil
    picker = nil
    Self.removeTemporaryDirectory(for: pending.operation)
    pending.result(response)
  }

  private static func removeTemporaryDirectory(for operation: Operation?) {
    guard case .save(let directory)? = operation else { return }
    temporaryFiles.async {
      try? FileManager.default.removeItem(at: directory)
    }
  }

  private static func read(_ url: URL, maxBytes: Int) -> Any {
    let scoped = url.startAccessingSecurityScopedResource()
    defer { if scoped { url.stopAccessingSecurityScopedResource() } }

    var response: Any = error("IO")
    var coordinationError: NSError?
    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) {
      fileURL in
      do {
        let file = try FileHandle(forReadingFrom: fileURL)
        defer { try? file.close() }
        var data = Data()
        while true {
          // One extra byte distinguishes an exact fit from a larger document.
          let remaining = maxBytes - data.count
          guard let chunk = try file.read(upToCount: min(8191, remaining) + 1),
            !chunk.isEmpty else { break }
          if chunk.count > remaining {
            response = Self.error("TOO_LARGE")
            return
          }
          data.append(chunk)
        }
        response = FlutterStandardTypedData(bytes: data)
      } catch {
        response = Self.error("IO")
      }
    }
    return coordinationError == nil ? response : error("IO")
  }

  private static func error(_ code: String) -> FlutterError {
    FlutterError(code: code, message: nil, details: nil)
  }
}
