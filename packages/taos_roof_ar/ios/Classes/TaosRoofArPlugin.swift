import ARKit
import Flutter
import UIKit

/// Ponte Flutter <-> ARKit.
/// - checkSupport: diz se o iPhone tem ARKit e LiDAR.
/// - startScan: abre a tela nativa de escaneamento e devolve o JSON das águas marcadas.
public class TaosRoofArPlugin: NSObject, FlutterPlugin {
    private var busy = false

    public static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(name: "taos_roof_ar", binaryMessenger: registrar.messenger())
        let instance = TaosRoofArPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
    }

    static var hasLidar: Bool {
        if #available(iOS 13.4, *) {
            return ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        }
        return false
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "checkSupport":
            let supported = ARWorldTrackingConfiguration.isSupported
            result([
                "supported": supported,
                "lidar": TaosRoofArPlugin.hasLidar,
                "platform": "arkit",
                "reason": supported ? "" : "Este aparelho não tem suporte a realidade aumentada.",
            ])
        case "startScan":
            guard ARWorldTrackingConfiguration.isSupported else {
                result(FlutterError(code: "unsupported", message: "Este aparelho não tem suporte a realidade aumentada.", details: nil))
                return
            }
            guard !busy else {
                result(FlutterError(code: "busy", message: "Já existe um escaneamento aberto.", details: nil))
                return
            }
            guard let top = TaosRoofArPlugin.topViewController() else {
                result(FlutterError(code: "no_view", message: "Tela não disponível.", details: nil))
                return
            }
            busy = true
            let vc = RoofScanViewController()
            vc.modalPresentationStyle = .fullScreen
            vc.onFinish = { [weak self] json, error in
                self?.busy = false
                if let error = error {
                    result(FlutterError(code: "scan_error", message: error, details: nil))
                } else {
                    result(json)
                }
            }
            top.present(vc, animated: true)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    static func topViewController() -> UIViewController? {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
        let window = windows.first { $0.isKeyWindow } ?? windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}
