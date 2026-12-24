import UIKit

struct OverlayLabel {
    let point: CGPoint
    let text: String
}

struct OverlayFace {
    let points: [CGPoint]
    let label: String
}

struct OverlaySnapshot {
    let planeLabels: [OverlayLabel]
    let faces: [OverlayFace]
    let current: [CGPoint]
    let segmentLabels: [OverlayLabel]
    let reticle: CGPoint
    let reticleHasHit: Bool
    /// Ponto sem leitura de superfície: vai na distância aproximada (laranja).
    let reticleApprox: Bool
    let reticleScreenPoint: CGPoint?
    let liveLength: String?
    let previewArea: String?
}

/// Camada 2D por cima da câmera: águas, cantos, medidas e mira.
final class RoofOverlayView: UIView {
    var snapshot: OverlaySnapshot? {
        didSet { setNeedsDisplay() }
    }

    private let orange = UIColor(red: 0.96, green: 0.62, blue: 0.04, alpha: 1)
    private let green = UIColor(red: 0.06, green: 0.73, blue: 0.51, alpha: 1)
    private let blue = UIColor(red: 0.15, green: 0.39, blue: 0.92, alpha: 1)

    override func draw(_ rect: CGRect) {
        guard let s = snapshot else { return }

        for p in s.planeLabels { drawLabel(p.text, at: p.point) }

        for f in s.faces {
            let path = polygon(f.points, close: true)
            orange.withAlphaComponent(0.4).setFill()
            path.fill()
            orange.setStroke()
            path.lineWidth = 3
            path.stroke()
            drawLabel(f.label, at: centroid(f.points))
        }

        if s.current.count >= 2, let r = s.reticleScreenPoint {
            let preview = polygon(s.current + [r], close: true)
            green.withAlphaComponent(0.27).setFill()
            preview.fill()
        }
        if s.current.count >= 2 {
            let path = polygon(s.current, close: false)
            UIColor.white.setStroke()
            path.lineWidth = 3
            path.stroke()
        }
        if let last = s.current.last, let r = s.reticleScreenPoint {
            let live = UIBezierPath()
            live.move(to: last)
            live.addLine(to: r)
            live.lineWidth = 2.5
            live.setLineDash([12, 8], count: 2, phase: 0)
            green.setStroke()
            live.stroke()
            if let len = s.liveLength {
                drawLabel(len, at: CGPoint(x: (last.x + r.x) / 2, y: (last.y + r.y) / 2 - 18))
            }
        }
        for p in s.current {
            let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14))
            UIColor.white.setFill()
            dot.fill()
            blue.setStroke()
            dot.lineWidth = 3
            dot.stroke()
        }
        for l in s.segmentLabels { drawLabel(l.text, at: l.point) }

        // Mira
        let c = s.reticle
        let color = s.reticleApprox ? orange : (s.reticleHasHit ? green : UIColor.systemRed)
        color.setStroke()
        let ring = UIBezierPath(ovalIn: CGRect(x: c.x - 18, y: c.y - 18, width: 36, height: 36))
        ring.lineWidth = 2.5
        ring.stroke()
        let cross = UIBezierPath()
        cross.move(to: CGPoint(x: c.x - 26, y: c.y)); cross.addLine(to: CGPoint(x: c.x - 8, y: c.y))
        cross.move(to: CGPoint(x: c.x + 8, y: c.y)); cross.addLine(to: CGPoint(x: c.x + 26, y: c.y))
        cross.move(to: CGPoint(x: c.x, y: c.y - 26)); cross.addLine(to: CGPoint(x: c.x, y: c.y - 8))
        cross.move(to: CGPoint(x: c.x, y: c.y + 8)); cross.addLine(to: CGPoint(x: c.x, y: c.y + 26))
        cross.lineWidth = 2.5
        cross.stroke()
        if let a = s.previewArea { drawLabel(a, at: CGPoint(x: c.x, y: c.y + 48)) }
    }

    private func polygon(_ pts: [CGPoint], close: Bool) -> UIBezierPath {
        let path = UIBezierPath()
        guard let first = pts.first else { return path }
        path.move(to: first)
        for p in pts.dropFirst() { path.addLine(to: p) }
        if close { path.close() }
        return path
    }

    private func centroid(_ pts: [CGPoint]) -> CGPoint {
        guard !pts.isEmpty else { return .zero }
        let sx = pts.reduce(0) { $0 + $1.x }
        let sy = pts.reduce(0) { $0 + $1.y }
        return CGPoint(x: sx / CGFloat(pts.count), y: sy / CGFloat(pts.count))
    }

    private func drawLabel(_ text: String, at p: CGPoint) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.boldSystemFont(ofSize: 13),
            .foregroundColor: UIColor.white,
        ]
        let size = (text as NSString).size(withAttributes: attrs)
        let box = CGRect(x: p.x - size.width / 2 - 6, y: p.y - size.height / 2 - 4,
                         width: size.width + 12, height: size.height + 8)
        UIColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 0.8).setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 8).fill()
        (text as NSString).draw(at: CGPoint(x: box.minX + 6, y: box.minY + 4), withAttributes: attrs)
    }
}
