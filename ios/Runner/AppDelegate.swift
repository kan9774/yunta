import CoreMotion
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let pedometer = CMPedometer()
  private var pedometerChannel: FlutterMethodChannel?
  private var shareChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Único canal nativo de la app: CMPedometer (CoreMotion). Sin HealthKit, sin red.
    let channel = FlutterMethodChannel(
      name: "com.yunta.yunta/pedometer",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    pedometerChannel = channel

    let share = FlutterMethodChannel(
      name: "com.yunta.yunta/share",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    share.setMethodCallHandler { [weak self] call, result in
      guard call.method == "shareText",
            let arguments = call.arguments as? [String: Any],
            let text = arguments["text"] as? String,
            !text.isEmpty else {
        result(FlutterMethodNotImplemented)
        return
      }
      DispatchQueue.main.async {
        guard let controller = self?.topViewController() else {
          result(false)
          return
        }
        let activity = UIActivityViewController(
          activityItems: [text],
          applicationActivities: nil
        )
        if let popover = activity.popoverPresentationController {
          popover.sourceView = controller.view
          popover.sourceRect = CGRect(
            x: controller.view.bounds.midX,
            y: controller.view.bounds.midY,
            width: 0,
            height: 0
          )
          popover.permittedArrowDirections = []
        }
        controller.present(activity, animated: true) {
          result(true)
        }
      }
    }
    shareChannel = share
  }

  private func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap {
      $0 as? UIWindowScene
    }
    let window = scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
      ?? scenes.first?.windows.first
      ?? self.window
    var top = window?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getAuthorizationStatus":
      result(describe(CMPedometer.authorizationStatus()))
    case "queryDailySteps":
      let arguments = call.arguments as? [String: Any]
      let requestedDays = arguments?["days"] as? Int ?? 7
      let days = min(max(requestedDays, 1), 7)
      queryDailySteps(days: days, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func describe(_ status: CMAuthorizationStatus) -> String {
    switch status {
    case .authorized:
      return "authorized"
    case .denied:
      return "denied"
    case .restricted:
      return "restricted"
    case .notDetermined:
      return "notDetermined"
    @unknown default:
      return "unknown"
    }
  }

  /// Devuelve los pasos por día (de más antiguo a hoy) usando solo CMPedometer.
  /// La primera consulta es la que hace aparecer el permiso de "Movimiento y fitness".
  private func queryDailySteps(days: Int, result: @escaping FlutterResult) {
    guard CMPedometer.isStepCountingAvailable() else {
      result(
        FlutterError(
          code: "unavailable",
          message: "Este dispositivo no tiene contador de pasos disponible.",
          details: nil
        )
      )
      return
    }

    let calendar = Calendar.current
    let now = Date()
    let startOfToday = calendar.startOfDay(for: now)
    guard let firstDay = calendar.date(byAdding: .day, value: -(days - 1), to: startOfToday) else {
      result(
        FlutterError(
          code: "query_failed",
          message: "No se pudo calcular el rango de fechas.",
          details: nil
        )
      )
      return
    }

    var dayStarts: [Date] = []
    for offset in 0..<days {
      if let day = calendar.date(byAdding: .day, value: offset, to: firstDay) {
        dayStarts.append(day)
      }
    }

    var stepsByDay = Array(repeating: 0, count: dayStarts.count)
    var firstError: Error?
    let lock = NSLock()
    let group = DispatchGroup()

    for (index, dayStart) in dayStarts.enumerated() {
      let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now
      let dayEnd = min(nextDay, now)
      guard dayEnd > dayStart else { continue }

      group.enter()
      pedometer.queryPedometerData(from: dayStart, to: dayEnd) { data, error in
        lock.lock()
        if let error = error {
          if firstError == nil {
            firstError = error
          }
        } else {
          stepsByDay[index] = data?.numberOfSteps.intValue ?? 0
        }
        lock.unlock()
        group.leave()
      }
    }

    group.notify(queue: .main) {
      if let error = firstError {
        let status = CMPedometer.authorizationStatus()
        let code: String
        let message: String
        if status == .denied || status == .restricted || status == .notDetermined {
          code = "permission_denied"
          message = "Sin permiso para leer pasos con CoreMotion."
        } else {
          code = "query_failed"
          message = "CMPedometer no devolvió los pasos."
        }
        result(FlutterError(code: code, message: message, details: error.localizedDescription))
        return
      }

      let formatter = DateFormatter()
      formatter.calendar = calendar
      formatter.locale = Locale(identifier: "en_US_POSIX")
      formatter.dateFormat = "yyyy-MM-dd"

      var entries: [[String: Any]] = []
      for (index, dayStart) in dayStarts.enumerated() {
        entries.append([
          "date": formatter.string(from: dayStart),
          "steps": stepsByDay[index],
        ])
      }
      result(entries)
    }
  }
}
