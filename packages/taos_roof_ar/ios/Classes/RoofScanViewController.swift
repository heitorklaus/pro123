import ARKit
import SceneKit
import UIKit

/// Tela nativa de escaneamento do telhado (ARKit).
///
/// Pensada para quem caminha EM CIMA do telhado: a mira no centro mede a
/// superfície logo à frente. O raycast "estimatedPlane" vem primeiro porque
/// mede a água inclinada (com LiDAR usa a malha de profundidade). Cada canto
/// vira um ARAnchor, que o ARKit mantém preso no lugar enquanto a pessoa anda.
final class RoofScanViewController: UIViewController, ARSCNViewDelegate, ARSessionDelegate {
    var onFinish: ((String?, String?) -> Void)?

    private let sceneView = ARSCNView()
    private let overlay = RoofOverlayView()
    private let statusLabel = PaddedLabel()

    private var closedFaces: [[UUID]] = []
    private var currentFace: [UUID] = []
    private var anchors: [UUID: ARAnchor] = [:]
    private var planeAnchors: [UUID: ARPlaneAnchor] = [:]
    private var lastHit: simd_float4x4?
    private var hasLidar = false
    private var didFinish = false

    private static let cornerName = "taos_corner"
    private static let maxDistance: Float = 8

    // MARK: - Ciclo de vida

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black

        sceneView.frame = view.bounds
        sceneView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        sceneView.delegate = self
        sceneView.session.delegate = self
        sceneView.automaticallyUpdatesLighting = true
        view.addSubview(sceneView)

        overlay.frame = view.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        overlay.isUserInteractionEnabled = false
        overlay.backgroundColor = .clear
        view.addSubview(overlay)

        buildControls()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        UIApplication.shared.isIdleTimerDisabled = true
        let config = ARWorldTrackingConfiguration()
        config.planeDetection = [.horizontal, .vertical]
        if #available(iOS 13.4, *), ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
            config.sceneReconstruction = .mesh
            hasLidar = true
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            config.frameSemantics.insert(.sceneDepth)
        }
        sceneView.session.run(config)
        setStatus(hasLidar ? "LiDAR ativo. Mova o celular devagar…" : "Mova o celular devagar para reconhecer o telhado…")
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        UIApplication.shared.isIdleTimerDisabled = false
        sceneView.session.pause()
    }

    override var prefersStatusBarHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .portrait }

    // MARK: - Interface

    private func makeButton(_ title: String, color: UIColor, action: Selector) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.setTitleColor(.white, for: .normal)
        b.titleLabel?.font = .boldSystemFont(ofSize: 15)
        b.backgroundColor = color
        b.layer.cornerRadius = 22
        b.addTarget(self, action: action, for: .touchUpInside)
        b.translatesAutoresizingMaskIntoConstraints = false
        return b
    }

    private func buildControls() {
        let close = makeButton("✕", color: UIColor.black.withAlphaComponent(0.6), action: #selector(cancelTapped))
        statusLabel.textColor = .white
        statusLabel.font = .systemFont(ofSize: 14, weight: .medium)
        statusLabel.numberOfLines = 2
        statusLabel.backgroundColor = UIColor.black.withAlphaComponent(0.6)
        statusLabel.layer.cornerRadius = 14
        statusLabel.clipsToBounds = true
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        let add = makeButton("+ Marcar canto", color: UIColor(red: 0.15, green: 0.39, blue: 0.92, alpha: 1), action: #selector(addTapped))
        let undo = makeButton("Desfazer", color: UIColor(red: 0.2, green: 0.25, blue: 0.33, alpha: 0.85), action: #selector(undoTapped))
        let closeFace = makeButton("Fechar água", color: UIColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 0.9), action: #selector(closeFaceTapped))
        let done = makeButton("Concluir", color: UIColor(red: 0.06, green: 0.73, blue: 0.51, alpha: 1), action: #selector(doneTapped))

        let row = UIStackView(arrangedSubviews: [undo, closeFace, done])
        row.axis = .horizontal
        row.spacing = 8
        row.distribution = .fillEqually
        row.translatesAutoresizingMaskIntoConstraints = false

        [close, statusLabel, add, row].forEach { view.addSubview($0) }
        let g = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            close.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 12),
            close.topAnchor.constraint(equalTo: g.topAnchor, constant: 8),
            close.widthAnchor.constraint(equalToConstant: 44),
            close.heightAnchor.constraint(equalToConstant: 44),

            statusLabel.leadingAnchor.constraint(equalTo: close.trailingAnchor, constant: 10),
            statusLabel.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -12),
            statusLabel.centerYAnchor.constraint(equalTo: close.centerYAnchor),

            row.leadingAnchor.constraint(equalTo: g.leadingAnchor, constant: 12),
            row.trailingAnchor.constraint(equalTo: g.trailingAnchor, constant: -12),
            row.bottomAnchor.constraint(equalTo: g.bottomAnchor, constant: -12),
            row.heightAnchor.constraint(equalToConstant: 48),

            add.leadingAnchor.constraint(equalTo: row.leadingAnchor),
            add.trailingAnchor.constraint(equalTo: row.trailingAnchor),
            add.bottomAnchor.constraint(equalTo: row.topAnchor, constant: -8),
            add.heightAnchor.constraint(equalToConstant: 58),
        ])
    }

    private func setStatus(_ text: String) {
        if statusLabel.text != text { statusLabel.text = text }
    }

    // MARK: - Ações

    @objc private func cancelTapped() {
        finish(json: nil, error: nil)
    }

    @objc private func addTapped() {
        guard let hit = lastHit else {
            setStatus("A mira não achou a superfície. Aponte para o telhado a menos de 5 m.")
            return
        }
        let anchor = ARAnchor(name: RoofScanViewController.cornerName, transform: hit)
        sceneView.session.add(anchor: anchor)
        anchors[anchor.identifier] = anchor
        currentFace.append(anchor.identifier)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    @objc private func undoTapped() {
        if let last = currentFace.popLast() {
            if let a = anchors.removeValue(forKey: last) { sceneView.session.remove(anchor: a) }
        } else if let face = closedFaces.popLast() {
            currentFace = face
        }
    }

    @objc private func closeFaceTapped() {
        guard currentFace.count >= 3 else {
            setStatus("Marque pelo menos 3 cantos para fechar a água.")
            return
        }
        closedFaces.append(currentFace)
        currentFace = []
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    @objc private func doneTapped() {
        if currentFace.count >= 3 { closeFaceTapped() }
        guard !closedFaces.isEmpty else {
            setStatus("Nenhuma água fechada ainda.")
            return
        }
        let faces: [[String: Any]] = closedFaces.map { face in
            ["points": face.compactMap { id -> [Double]? in
                guard let a = anchors[id] else { return nil }
                let p = position(a.transform)
                return [Double(p.x), Double(p.y), Double(p.z)]
            }]
        }
        let payload: [String: Any] = [
            "platform": "arkit",
            "lidar": hasLidar,
            "depth": hasLidar,
            "faces": faces,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let json = String(data: data, encoding: .utf8) else {
            finish(json: nil, error: "Falha ao montar o resultado do escaneamento.")
            return
        }
        finish(json: json, error: nil)
    }

    private func finish(json: String?, error: String?) {
        guard !didFinish else { return }
        didFinish = true
        sceneView.session.pause()
        dismiss(animated: true) { [onFinish] in
            onFinish?(json, error)
        }
    }

    // MARK: - ARSessionDelegate

    func session(_ session: ARSession, didFailWithError error: Error) {
        let ns = error as NSError
        if ns.domain == ARError.errorDomain, ns.code == ARError.Code.cameraUnauthorized.rawValue {
            finish(json: nil, error: "Sem permissão de câmera. Libere em Ajustes > TAOS > Câmera.")
        } else {
            finish(json: nil, error: "Falha na realidade aumentada: \(error.localizedDescription)")
        }
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        for a in frame.anchors {
            if a.name == RoofScanViewController.cornerName, anchors[a.identifier] != nil {
                anchors[a.identifier] = a
            } else if let plane = a as? ARPlaneAnchor {
                planeAnchors[plane.identifier] = plane
            }
        }

        switch frame.camera.trackingState {
        case .normal:
            break
        case .notAvailable:
            setStatus("Rastreamento indisponível.")
            overlay.snapshot = nil
            return
        case .limited(let reason):
            switch reason {
            case .excessiveMotion: setStatus("Movimento rápido demais. Ande mais devagar.")
            case .insufficientFeatures: setStatus("Aponte para uma área com mais textura (telhas, bordas).")
            case .relocalizing: setStatus("Reencontrando a posição…")
            default: setStatus("Mova o celular devagar para reconhecer o telhado…")
            }
            overlay.snapshot = nil
            return
        @unknown default:
            break
        }

        let cameraPos = position(frame.camera.transform)
        lastHit = centerHit(cameraPos: cameraPos)
        overlay.snapshot = buildSnapshot()
    }

    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        for a in anchors where a is ARPlaneAnchor {
            planeAnchors.removeValue(forKey: a.identifier)
        }
    }

    // MARK: - Medição

    private func centerHit(cameraPos: simd_float3) -> simd_float4x4? {
        let center = CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
        // Água inclinada primeiro (estimatedPlane); depois planos já reconhecidos.
        for target in [ARRaycastQuery.Target.estimatedPlane, .existingPlaneGeometry] {
            guard let query = sceneView.raycastQuery(from: center, allowing: target, alignment: .any) else { continue }
            if let r = sceneView.session.raycast(query).first {
                if simd_distance(position(r.worldTransform), cameraPos) <= RoofScanViewController.maxDistance {
                    return r.worldTransform
                }
            }
        }
        return nil
    }

    private func position(_ t: simd_float4x4) -> simd_float3 {
        simd_float3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
    }

    private func project(_ p: simd_float3) -> CGPoint? {
        let v = sceneView.projectPoint(SCNVector3(p.x, p.y, p.z))
        guard v.z > 0, v.z < 1 else { return nil }
        return CGPoint(x: CGFloat(v.x), y: CGFloat(v.y))
    }

    private func worldPoints(_ ids: [UUID]) -> [simd_float3] {
        ids.compactMap { anchors[$0].map { position($0.transform) } }
    }

    private func buildSnapshot() -> OverlaySnapshot {
        var planes: [OverlayLabel] = []
        for plane in planeAnchors.values {
            let verts = plane.geometry.boundaryVertices
            guard verts.count >= 3 else { continue }
            let area = shoelaceXZ(verts)
            guard area > 0.5 else { continue }
            var cx: Float = 0, cz: Float = 0
            for v in verts { cx += v.x; cz += v.z }
            let localCenter = simd_float4(cx / Float(verts.count), 0, cz / Float(verts.count), 1)
            let w = plane.transform * localCenter
            if let p = project(simd_float3(w.x, w.y, w.z)) {
                planes.append(OverlayLabel(point: p, text: formatArea(area)))
            }
        }

        var faces: [OverlayFace] = []
        for (i, face) in closedFaces.enumerated() {
            let world = worldPoints(face)
            let screen = world.compactMap { project($0) }
            guard screen.count == world.count, screen.count >= 3 else { continue }
            faces.append(OverlayFace(points: screen, label: "Água \(i + 1)  \(formatArea(newellArea(world)))"))
        }

        let currentWorld = worldPoints(currentFace)
        let currentScreen = currentWorld.compactMap { project($0) }
        var segLabels: [OverlayLabel] = []
        if currentScreen.count == currentWorld.count {
            for i in currentWorld.indices.dropFirst() {
                let a = currentScreen[i - 1], b = currentScreen[i]
                segLabels.append(OverlayLabel(point: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2),
                                              text: formatMeters(simd_distance(currentWorld[i - 1], currentWorld[i]))))
            }
        }

        let reticleWorld = lastHit.map { position($0) }
        let reticleScreen = reticleWorld.flatMap { project($0) }
        var liveLength: String?
        if let r = reticleWorld, let last = currentWorld.last {
            liveLength = formatMeters(simd_distance(last, r))
        }
        var previewArea: Double?
        if let r = reticleWorld, currentWorld.count >= 2 {
            previewArea = newellArea(currentWorld + [r])
        }

        if lastHit == nil {
            setStatus("Aponte a mira para a água do telhado (até 5 m).")
        } else if currentWorld.isEmpty && closedFaces.isEmpty {
            setStatus("Mire num canto da água e toque em + Marcar canto.")
        } else if currentWorld.isEmpty {
            setStatus("\(closedFaces.count) água(s) prontas. Marque o 1º canto da próxima.")
        } else {
            var s = "Água \(closedFaces.count + 1): \(currentWorld.count) canto(s)"
            if let a = previewArea { s += " • \(formatArea(a))" }
            setStatus(s)
        }

        return OverlaySnapshot(
            planeLabels: planes,
            faces: faces,
            current: currentScreen,
            segmentLabels: segLabels,
            reticle: CGPoint(x: overlay.bounds.midX, y: overlay.bounds.midY),
            reticleHasHit: lastHit != nil,
            reticleScreenPoint: reticleScreen,
            liveLength: liveLength,
            previewArea: previewArea.map { formatArea($0) }
        )
    }

    // MARK: - ARSCNViewDelegate (superfícies pintadas em azul)

    func renderer(_ renderer: SCNSceneRenderer, nodeFor anchor: ARAnchor) -> SCNNode? {
        if let plane = anchor as? ARPlaneAnchor,
           let device = renderer.device,
           let geometry = ARSCNPlaneGeometry(device: device) {
            geometry.update(from: plane.geometry)
            let material = SCNMaterial()
            material.diffuse.contents = UIColor(red: 0.15, green: 0.39, blue: 0.92, alpha: 0.3)
            material.isDoubleSided = true
            material.lightingModel = .constant
            geometry.materials = [material]
            return SCNNode(geometry: geometry)
        }
        if anchor.name == RoofScanViewController.cornerName {
            let sphere = SCNSphere(radius: 0.025)
            let material = SCNMaterial()
            material.diffuse.contents = UIColor.white
            material.lightingModel = .constant
            sphere.materials = [material]
            return SCNNode(geometry: sphere)
        }
        return nil
    }

    func renderer(_ renderer: SCNSceneRenderer, didUpdate node: SCNNode, for anchor: ARAnchor) {
        if let plane = anchor as? ARPlaneAnchor, let geometry = node.geometry as? ARSCNPlaneGeometry {
            geometry.update(from: plane.geometry)
        }
    }
}

// MARK: - Cálculos

private func shoelaceXZ(_ v: [simd_float3]) -> Double {
    var sum: Double = 0
    for i in v.indices {
        let a = v[i], b = v[(i + 1) % v.count]
        sum += Double(a.x) * Double(b.z) - Double(b.x) * Double(a.z)
    }
    return abs(sum) / 2
}

/// Área real (inclinada) de um polígono 3D pelo método de Newell.
private func newellArea(_ p: [simd_float3]) -> Double {
    var n = simd_double3(0, 0, 0)
    for i in p.indices {
        let a = simd_double3(p[i]), b = simd_double3(p[(i + 1) % p.count])
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    }
    return simd_length(n) / 2
}

private let ptBR = Locale(identifier: "pt_BR")
private func formatMeters(_ v: Float) -> String { String(format: "%.2f m", locale: ptBR, Double(v)) }
private func formatArea(_ v: Double) -> String { String(format: "%.2f m²", locale: ptBR, v) }

/// UILabel com margem interna.
final class PaddedLabel: UILabel {
    var insets = UIEdgeInsets(top: 10, left: 14, bottom: 10, right: 14)
    override func drawText(in rect: CGRect) { super.drawText(in: rect.inset(by: insets)) }
    override var intrinsicContentSize: CGSize {
        let s = super.intrinsicContentSize
        return CGSize(width: s.width + insets.left + insets.right, height: s.height + insets.top + insets.bottom)
    }
}
