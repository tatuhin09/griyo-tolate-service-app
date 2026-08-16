import Flutter
import UIKit
import GoogleMaps

GMSServices.provideAPIKey("pk.eyJ1IjoidGF0dWhpbjA5IiwiYSI6ImNtc3I1YjNrNjAxNHIzNXM5b3VheHlwOWUifQ.GwHwckOp5PCTmhIiXJVWmA")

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
  }
}
