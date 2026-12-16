import Flutter
import UIKit
import Vision

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private var invoiceOcrChannel: FlutterMethodChannel?

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "InvoiceOcr") else { return }
    invoiceOcrChannel = FlutterMethodChannel(name: "leemon_boss/invoice_ocr", binaryMessenger: registrar.messenger())
    invoiceOcrChannel?.setMethodCallHandler { call, result in
      guard call.method == "recognize" else { result(FlutterMethodNotImplemented); return }
      guard let args = call.arguments as? [String: Any], let path = args["path"] as? String else {
        result(FlutterError(code: "IMAGE", message: "Не указано фото", details: nil)); return
      }
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          let supported = try request.supportedRecognitionLanguages()
          guard supported.contains("ru-RU") else {
            DispatchQueue.main.async { result(FlutterError(code: "LANGUAGE", message: "На этой версии iOS не поддерживается русский OCR. Обновите iOS.", details: nil)) }
            return
          }
          request.recognitionLanguages = ["ru-RU", "en-US"]
          request.usesLanguageCorrection = false
          try VNImageRequestHandler(url: URL(fileURLWithPath: path)).perform([request])
          var words: [[String: Any]] = []
          let regex = try NSRegularExpression(pattern: "\\S+")
          for observation in request.results ?? [] {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let text = candidate.string
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
              guard let range = Range(match.range, in: text), let box = try candidate.boundingBox(for: range) else { continue }
              let r = box.boundingBox
              words.append(["text": String(text[range]), "left": r.minX, "top": 1-r.maxY,
                "right": r.maxX, "bottom": 1-r.minY, "confidence": candidate.confidence])
            }
          }
          DispatchQueue.main.async { result(words) }
        } catch {
          DispatchQueue.main.async { result(FlutterError(code: "OCR", message: "Не удалось распознать фото. Попробуйте переснять.", details: nil)) }
        }
      }
    }
  }
}
