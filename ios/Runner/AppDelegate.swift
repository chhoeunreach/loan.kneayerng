import AVFoundation
import Flutter
import Photos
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

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "GallerySaverPlugin") {
      let channel = FlutterMethodChannel(
        name: "knea_yerng/gallery_saver",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        guard call.method == "saveVideoToGallery" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard
          let args = call.arguments as? [String: Any],
          let path = args["path"] as? String,
          FileManager.default.fileExists(atPath: path)
        else {
          result(false)
          return
        }
        self.saveVideoToPhotos(atPath: path, result: result)
      }
    }

    if let mediaRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "MediaToolsPlugin") {
      let mediaChannel = FlutterMethodChannel(
        name: "knea_yerng/media_tools",
        binaryMessenger: mediaRegistrar.messenger()
      )
      mediaChannel.setMethodCallHandler { call, result in
        guard call.method == "generateVideoThumbnail" else {
          result(FlutterMethodNotImplemented)
          return
        }
        guard
          let args = call.arguments as? [String: Any],
          let videoPath = args["videoPath"] as? String,
          let outputPath = args["outputPath"] as? String,
          FileManager.default.fileExists(atPath: videoPath)
        else {
          result(nil)
          return
        }
        let maxDim = CGFloat((args["maxDimension"] as? Int) ?? 640)
        self.generateVideoThumbnail(videoPath: videoPath, outputPath: outputPath, maxDimension: maxDim, result: result)
      }
    }
  }

  private func generateVideoThumbnail(
    videoPath: String,
    outputPath: String,
    maxDimension: CGFloat,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let asset = AVURLAsset(url: URL(fileURLWithPath: videoPath))
      let generator = AVAssetImageGenerator(asset: asset)
      generator.appliesPreferredTrackTransform = true
      generator.maximumSize = CGSize(width: maxDimension, height: maxDimension)
      do {
        let cgImage = try generator.copyCGImage(at: .zero, actualTime: nil)
        let uiImage = UIImage(cgImage: cgImage)
        guard let jpegData = uiImage.jpegData(compressionQuality: 0.8) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        let outUrl = URL(fileURLWithPath: outputPath)
        try jpegData.write(to: outUrl, options: .atomic)
        DispatchQueue.main.async { result(outputPath) }
      } catch {
        DispatchQueue.main.async { result(nil) }
      }
    }
  }

  private func saveVideoToPhotos(atPath path: String, result: @escaping FlutterResult) {
    let performSave = {
      let url = URL(fileURLWithPath: path)
      PHPhotoLibrary.shared().performChanges({
        PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
      }) { success, _ in
        DispatchQueue.main.async {
          result(success)
        }
      }
    }

    if #available(iOS 14, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
        if status == .authorized || status == .limited {
          performSave()
        } else {
          DispatchQueue.main.async { result(false) }
        }
      }
    } else {
      PHPhotoLibrary.requestAuthorization { status in
        if status == .authorized {
          performSave()
        } else {
          DispatchQueue.main.async { result(false) }
        }
      }
    }
  }
}
