import Flutter
import UIKit
import ThingSmartHomeKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var smartHome: DRBSmartHomeBridge?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    smartHome = DRBSmartHomeBridge(messenger: engineBridge.applicationRegistrar.messenger())
  }
}

// Device operations run only in response to an explicit Flutter channel call.
private final class DRBSmartHomeBridge {
  private let channel: FlutterMethodChannel
  private let initialized: Bool
  private var revision = 0
  private var devices: [String: ThingSmartDevice] = [:]
  private var homes: [Int64: ThingSmartHome] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "dr_bike/smart_home", binaryMessenger: messenger)
    let key = Bundle.main.object(forInfoDictionaryKey: "TuyaAppKey") as? String ?? ""
    let secret = Bundle.main.object(forInfoDictionaryKey: "TuyaAppSecret") as? String ?? ""
    initialized = !key.isEmpty && !secret.isEmpty && !key.contains("$(") && !secret.contains("$(")
    if initialized {
      ThingSmartSDK.sharedInstance().start(withAppKey: key, secretKey: secret)
    }
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      self.handle(call, result: result)
    }
  }

  private func failure(_ error: Error?, result: FlutterResult) {
    let native = error as NSError?
    result(["success": false, "code": native.map { String($0.code) } ?? "tuya_error",
            "message": native?.localizedDescription ?? "Tuya operation failed"])
  }

  private func current(_ expected: String, revision: Int) -> Bool {
    return self.revision == revision && !expected.isEmpty &&
      ThingSmartUser.sharedInstance().isLogin &&
      ThingSmartUser.sharedInstance().uid == expected
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    if call.method == "status" {
      result(["initialized": initialized, "platform": "ios",
              "message": initialized ? "Tuya SDK initialized" : "Tuya iOS credentials are missing"])
      return
    }
    // No iOS pairing activator is started by this bridge.
    if call.method == "stopPairing" { result(true); return }
    if call.method == "logout" {
      revision += 1
      devices.removeAll()
      homes.removeAll()
      let user = ThingSmartUser.sharedInstance()
      guard initialized, user.isLogin else {
        result(true)
        return
      }
      user.loginOut({ result(true) }, failure: { error in
        if !user.isLogin { result(true) } else {
          result(FlutterError(code: "tuya_logout_failed",
                              message: error?.localizedDescription ?? "Unable to clear Tuya session", details: nil))
        }
      })
      return
    }
    guard initialized else {
      result(FlutterError(code: "tuya_not_initialized", message: "Tuya iOS credentials are missing", details: nil))
      return
    }
    if call.method == "loginWithUid" {
      let user = ThingSmartUser.sharedInstance()
      guard let country = args["countryCode"] as? String,
            let uid = args["uid"] as? String, !uid.isEmpty,
            let password = args["password"] as? String, !password.isEmpty,
            !user.isLogin else {
        result(FlutterError(code: "tuya_login_invalid", message: "Clear the previous session and provide UID credentials", details: nil))
        return
      }
      revision += 1
      let captured = revision
      user.loginOrRegister(withCountryCode: country, uid: uid, password: password, createHome: false, success: { _ in
        guard self.revision == captured else {
          result(FlutterError(code: "store_context_changed", message: "Store context changed", details: nil))
          return
        }
        result(["success": true, "uid": user.uid ?? "", "code": "", "message": "Tuya login succeeded"])
      }, failure: { self.failure($0, result: result) })
      return
    }
    let expected = args["platformExpectedSdkUid"] as? String ?? ""
    let captured = revision
    guard current(expected, revision: captured) else {
      result(FlutterError(code: "smart_home_login_required", message: "يلزم ربط الأجهزة بالمحل المحدد.", details: nil))
      return
    }
    guard call.method == "getDeviceStatus" || call.method == "publishDps" else {
      result(FlutterError(code: "ios_smart_home_unsupported", message: "This Smart Home feature is not available on iOS yet", details: nil))
      return
    }
    guard let id = args["tuyaDeviceId"] as? String, !id.isEmpty,
          let homeString = args["tuyaHomeId"] as? String,
          let homeId = Int64(homeString), homeId > 0,
          let home = ThingSmartHome(homeId: homeId) else {
      result(FlutterError(code: "tuya_home_required", message: "A valid device home is required", details: nil))
      return
    }
    homes[homeId] = home
    home.getDetailWithSuccess({ _ in
      guard self.current(expected, revision: captured) else {
        result(FlutterError(code: "store_context_changed", message: "Store context changed", details: nil))
        return
      }
      guard home.deviceList.contains(where: { $0.devId == id }),
            let device = ThingSmartDevice(deviceId: id) else {
        result(FlutterError(code: "tuya_device_access_denied", message: "Device is not in this Tuya home", details: nil))
        return
      }
      self.devices[id] = device
      let snapshot: () -> [String: Any] = {
        var metadata = ["dev_id": id, "tuya_home_id": homeString]
        if let schema = device.deviceModel.schema, !schema.isEmpty {
          metadata["schema"] = schema
        }
        return ["success": true, "code": "", "message": "", "online": device.deviceModel.isOnline,
                "dps": device.deviceModel.dps ?? [:], "device": metadata]
      }
      if call.method == "getDeviceStatus" { result(snapshot()); return }
      guard let dp = args["dpId"] as? String, let dpNumber = Int(dp), dpNumber > 0,
            let value = args["value"], !(value is NSNull),
            JSONSerialization.isValidJSONObject([dp: value]) else {
        result(FlutterError(code: "invalid_dp_value", message: "Invalid device data point", details: nil))
        return
      }
      // A command is never retried automatically.
      device.publishDps([dp: value], success: {
        guard self.current(expected, revision: captured) else {
          result(FlutterError(code: "store_context_changed", message: "Store context changed", details: nil))
          return
        }
        result(snapshot())
      }, failure: { self.failure($0, result: result) })
    }, failure: { self.failure($0, result: result) })
  }
}
