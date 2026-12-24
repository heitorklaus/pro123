import ARKit
import SceneKit
import UIKit

/// Tela nativa de escaneamento do telhado (ARKit).
///
/// Pensada para quem caminha EM CIMA do telhado: a mira no centro mede a
/// superfície logo à frente. A marcação é livre (não precisa achar a quina).
/// A posição do ponto vem, nesta ordem:
/// 1. da profundidade do LiDAR no centro da tela (como o app Medida);
/// 2. do raycast do ARKit (planos estimados ou já reconhecidos);
/// 3. do plano da água atual, a partir do 3º canto;
/// 4. da última distância lida, marcado como aproximado (mira laranja).
/// Cada canto vira um ARAnchor, que o ARKit mantém preso enquanto a pessoa anda.
final class RoofScanViewController: UIViewController, ARSCNViewDelegate, ARSessionDelegate {
    var onFinish: ((String?, String?) -> Void)?

    private let sceneView = ARSCNView()
    private let overlay = RoofOverlayView()
    private let statusLabel = PaddedLabel()

    private var closedFaces: [[UUID]] = []
    private var currentFace: [UUID] = []
    private var anchors: [UUID: ARAnchor] = [:]
    private var planeAnchors: [UUID: ARPlaneAnchor] = [:]
    private enum AimSource { case lidar, surface, facePlane, approx }
    private var aim: (transform: simd_float4x4, source: AimSource)?
    private var approxIds: Set<UUID> = []
    private var lastGoodDistance: Float?
    private var hasLidar = false
    private var didFinish = false

    private static let cornerName = "taos_corner"
    /// Alcance confiável do LiDAR e do raycast.
    private static let maxDistance: Float = 5
    /// O plano da água atual pode ser estendido um pouco além disso.
    private static let maxPlaneDistance: Float = 8
    /// Distância usada no ponto aproximado quando nada foi lido ainda.
    private static let defaultApproxDistance: Float = 3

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
            hasLidar = true
        }
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
            config.frameSemantics.insert(.smoothedSceneDepth)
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
        guard let aim = aim else {
            setStatus("Aguarde a câmera reconhecer o ambiente.")
            return
        }
        let anchor = ARAnchor(name: RoofScanViewController.cornerName, transform: aim.transform)
        sceneView.session.add(anchor: anchor)
        anchors[anchor.identifier] = anchor
        currentFace.append(anchor.identifier)
        if aim.source == .approx {
            approxIds.insert(anchor.identifier)
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        } else {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    @objc private func undoTapped() {
        if let last = currentFace.popLast() {
            if let a = anchors.removeValue(forKey: last) { sceneView.session.remove(anchor: a) }
            approxIds.remove(last)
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
            [
                "points": face.compactMap { id -> [Double]? in
                    guard let a = anchors[id] else { return nil }
                    let p = position(a.transform)
                    return [Double(p.x), Double(p.y), Double(p.z)]
                },
                "approx": face.filter { approxIds.contains($0) }.count,
            ]
        }
        let approxTotal = closedFaces.reduce(0) { $0 + $1.filter { approxIds.contains($0) }.count }
        let payload: [String: Any] = [
            "platform": "arkit",
            "lidar": hasLidar,
            "depth": hasLidar,
            "approxPoints": approxTotal,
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

        aim = centerAim(frame: frame)
        overlay.snapshot = buildSnapshot()
    }

    func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        for a in anchors where a is ARPlaneAnchor {
            planeAnchors.removeValue(forKey: a.identifier)
        }
    }

    // MARK: - Medição

    /// Onde o próximo canto vai cair. Nunca retorna nil com rastreamento normal:
    /// a marcação é livre e o último recurso é o ponto aproximado.
    private func centerAim(frame: ARFrame) -> (transform: simd_float4x4, source: AimSource)? {
        guard let ray = centerRay() else { return nil }
        let maxD = RoofScanViewController.maxDistance

        if let p = lidarPoint(frame: frame), simd_distance(p, ray.origin) <= maxD {
            return good(p, .lidar, ray)
        }
        let center = CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
        for target in [ARRaycastQuery.Target.estimatedPlane, .existingPlaneGeometry] {
            guard let query = sceneView.raycastQuery(from: center, allowing: target, alignment: .any),
                  let r = sceneView.session.raycast(query).first else { continue }
            let p = position(r.worldTransform)
            if simd_distance(p, ray.origin) <= maxD { return good(p, .surface, ray) }
        }
        if let p = facePlaneHit(ray), simd_distance(p, ray.origin) <= RoofScanViewController.maxPlaneDistance {
            return good(p, .facePlane, ray)
        }
        let d = lastGoodDistance ?? RoofScanViewController.defaultApproxDistance
        return (translation(ray.origin + ray.dir * d), .approx)
    }

    private func good(_ p: simd_float3, _ source: AimSource, _ ray: (origin: simd_float3, dir: simd_float3))
        -> (transform: simd_float4x4, source: AimSource) {
        lastGoodDistance = simd_distance(p, ray.origin)
        return (translation(p), source)
    }

    /// Raio que sai da câmera pelo centro da tela (onde está a mira).
    private func centerRay() -> (origin: simd_float3, dir: simd_float3)? {
        let c = CGPoint(x: sceneView.bounds.midX, y: sceneView.bounds.midY)
        let a = sceneView.unprojectPoint(SCNVector3(Float(c.x), Float(c.y), 0))
        let b = sceneView.unprojectPoint(SCNVector3(Float(c.x), Float(c.y), 1))
        let o = simd_float3(a.x, a.y, a.z)
        let d = simd_float3(b.x, b.y, b.z) - o
        guard simd_length(d) > 1e-6 else { return nil }
        return (o, simd_normalize(d))
    }

    /// Ponto 3D lido pelo LiDAR no centro da tela (mediana de uma janela 5x5,
    /// só com confiança média ou alta). nil sem LiDAR ou sem leitura boa.
    private func lidarPoint(frame: ARFrame) -> simd_float3? {
        guard let depth = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let viewSize = sceneView.bounds.size
        guard viewSize.width > 0, viewSize.height > 0 else { return nil }
        // Centro da tela -> coordenada normalizada da imagem da câmera.
        let toImage = frame.displayTransform(for: .portrait, viewportSize: viewSize).inverted()
        let n = CGPoint(x: 0.5, y: 0.5).applying(toImage)
        guard n.x >= 0, n.x <= 1, n.y >= 0, n.y <= 1 else { return nil }

        let map = depth.depthMap
        CVPixelBufferLockBaseAddress(map, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(map, .readOnly) }
        let conf = depth.confidenceMap
        if let conf = conf { CVPixelBufferLockBaseAddress(conf, .readOnly) }
        defer { if let conf = conf { CVPixelBufferUnlockBaseAddress(conf, .readOnly) } }

        let w = CVPixelBufferGetWidth(map), h = CVPixelBufferGetHeight(map)
        guard let base = CVPixelBufferGetBaseAddress(map) else { return nil }
        let rowBytes = CVPixelBufferGetBytesPerRow(map)
        let confBase = conf.flatMap { CVPixelBufferGetBaseAddress($0) }
        let confRow = conf.map { CVPixelBufferGetBytesPerRow($0) } ?? 0

        let cx = Int(n.x * CGFloat(w)), cy = Int(n.y * CGFloat(h))
        var samples: [Float] = []
        for y in (cy - 2)...(cy + 2) where y >= 0 && y < h {
            let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float32.self)
            for x in (cx - 2)...(cx + 2) where x >= 0 && x < w {
                if let cb = confBase {
                    let c = cb.advanced(by: y * confRow).assumingMemoryBound(to: UInt8.self)[x]
                    if c < UInt8(ARConfidenceLevel.medium.rawValue) { continue }
                }
                let d = row[x]
                if d.isFinite, d > 0.1 { samples.append(d) }
            }
        }
        guard samples.count >= 5 else { return nil }
        samples.sort()
        let d = samples[samples.count / 2]

        // Desprojeta com as intrínsecas da imagem da câmera.
        let k = frame.camera.intrinsics
        let res = frame.camera.imageResolution
        let u = Float(n.x * res.width), v = Float(n.y * res.height)
        let xc = (u - k.columns.2.x) / k.columns.0.x * d
        let yc = (v - k.columns.2.y) / k.columns.1.y * d
        // Câmera do ARKit: x à direita, y para cima, olhando para -z.
        let world = frame.camera.transform * simd_float4(xc, -yc, -d, 1)
        return simd_float3(world.x, world.y, world.z)
    }

    /// Cruza a mira com o plano dos cantos já marcados na água atual (3 ou mais).
    private func facePlaneHit(_ ray: (origin: simd_float3, dir: simd_float3)) -> simd_float3? {
        let pts = worldPoints(currentFace)
        guard pts.count >= 3 else { return nil }
        let nd = newellNormal(pts)
        guard simd_length(nd) > 1e-4 else { return nil }
        let n = simd_normalize(simd_float3(nd))
        var c = simd_float3(0, 0, 0)
        for p in pts { c += p }
        c /= Float(pts.count)
        let denom = simd_dot(n, ray.dir)
        guard abs(denom) > 1e-3 else { return nil }
        let t = simd_dot(n, c - ray.origin) / denom
        guard t > 0 else { return nil }
        return ray.origin + ray.dir * t
    }

    private func translation(_ p: simd_float3) -> simd_float4x4 {
        var m = matrix_identity_float4x4
        m.columns.3 = simd_float4(p.x, p.y, p.z, 1)
        return m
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

        let reticleWorld = aim.map { position($0.transform) }
        let isApprox = aim?.source == .approx
        let reticleScreen = reticleWorld.flatMap { project($0) }
        var liveLength: String?
        if let r = reticleWorld, let last = currentWorld.last {
            liveLength = formatMeters(simd_distance(last, r))
        }
        var previewArea: Double?
        if let r = reticleWorld, currentWorld.count >= 2 {
            previewArea = newellArea(currentWorld + [r])
        }

        if aim == nil {
            setStatus("Aguarde a câmera reconhecer o ambiente.")
        } else if currentWorld.isEmpty && closedFaces.isEmpty {
            setStatus(isApprox
                ? "Mira laranja: sem leitura da telha, o ponto fica aproximado. Chegue a até 5 m."
                : "Mire num canto da água e toque em + Marcar canto.")
        } else if currentWorld.isEmpty {
            setStatus("\(closedFaces.count) água(s) prontas. Marque o 1º canto da próxima.")
        } else {
            var s = "Água \(closedFaces.count + 1): \(currentWorld.count) canto(s)"
            if let a = previewArea { s += " • \(formatArea(a))" }
            if isApprox { s += " • mira aproximada" }
            setStatus(s)
        }

        return OverlaySnapshot(
            planeLabels: planes,
            faces: faces,
            current: currentScreen,
            segmentLabels: segLabels,
            reticle: CGPoint(x: overlay.bounds.midX, y: overlay.bounds.midY),
            reticleHasHit: aim != nil && !isApprox,
            reticleApprox: isApprox,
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
    simd_length(newellNormal(p)) / 2
}

/// Normal de Newell (sem normalizar; o tamanho é o dobro da área).
private func newellNormal(_ p: [simd_float3]) -> simd_double3 {
    var n = simd_double3(0, 0, 0)
    for i in p.indices {
        let a = simd_double3(p[i]), b = simd_double3(p[(i + 1) % p.count])
        n.x += (a.y - b.y) * (a.z + b.z)
        n.y += (a.z - b.z) * (a.x + b.x)
        n.z += (a.x - b.x) * (a.y + b.y)
    }
    return n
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
