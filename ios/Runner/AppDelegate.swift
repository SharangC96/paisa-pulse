import Flutter
import UIKit

/// In-app bridge for iOS Shortcuts automation URLs (`paisapulse://ingest?body=...`).
final class DeepLinkBridge: NSObject, FlutterStreamHandler {
  static let shared = DeepLinkBridge()
  static let methodChannelName = "com.sharang.paisapulse/deeplink"
  static let eventChannelName = "com.sharang.paisapulse/deeplink_stream"

  var initialLink: String?
  private var eventSink: FlutterEventSink?

  func handle(url: URL) {
    guard url.scheme?.lowercased() == "paisapulse" else { return }
    let value = url.absoluteString
    if let sink = eventSink {
      sink(value)
    } else {
      initialLink = value
    }
  }

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    self.eventSink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    self.eventSink = nil
    return nil
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if let url = launchOptions?[.url] as? URL {
      DeepLinkBridge.shared.handle(url: url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    DeepLinkBridge.shared.handle(url: url)
    return true
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let messenger = engineBridge.applicationRegistrar.messenger()
    let methodChannel = FlutterMethodChannel(
      name: DeepLinkBridge.methodChannelName,
      binaryMessenger: messenger
    )
    methodChannel.setMethodCallHandler { call, result in
      if call.method == "getInitialLink" {
        let link = DeepLinkBridge.shared.initialLink
        DeepLinkBridge.shared.initialLink = nil
        result(link)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    let eventChannel = FlutterEventChannel(
      name: DeepLinkBridge.eventChannelName,
      binaryMessenger: messenger
    )
    eventChannel.setStreamHandler(DeepLinkBridge.shared)
  }
}
