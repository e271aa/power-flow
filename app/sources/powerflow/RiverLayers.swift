import AppKit
import PowerFlowCore
import SwiftUI

/// O rio em camadas do Core Animation.
///
/// A app não desenha fotogramas: a cada leitura muda umas propriedades e o
/// servidor de renderização anima-as. Uma faixa muda de forma em 0,45 s
/// easeOut e acende ou apaga em 0,25 s. Com Reduzir Movimento muda de forma
/// de uma vez, acende num fade de 0,15 s e não tem partículas.
struct RiverLayers: NSViewRepresentable {
    let layout: RiverLayout
    let reduceMotion: Bool

    func makeNSView(context: Context) -> RiverLayerHost { RiverLayerHost() }

    func updateNSView(_ view: RiverLayerHost, context: Context) {
        view.reduceMotion = reduceMotion
        view.river = layout
    }
}

final class RiverLayerHost: NSView {
    var reduceMotion = false {
        didSet { if reduceMotion != oldValue { rebuild() } }
    }
    var river: RiverLayout? {
        didSet { if river != oldValue { sync(animated: true) } }
    }

    private final class Band {
        let root = CALayer()
        /// O leito: o que se vê sem caudal de confiança.
        let bed = CAShapeLayer()
        let fill = CAGradientLayer()
        let mask = CAShapeLayer()
        let dots = CAShapeLayer()
        var ribbon: RiverLayout.Ribbon?
        var speed = 0.0
    }

    private let canvas = CALayer()
    private var bands: [RiverLayout.Ribbon.ID: Band] = [:]
    private var bars: [String: CALayer] = [:]

    private static let phaseKey = "lineDashPhase"

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        // O y conta de cima para baixo, como no SwiftUI.
        canvas.isGeometryFlipped = true
        layer?.addSublayer(canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) não é usado")
    }

    /// São decoração: os cliques passam para o que está por baixo.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// O Core Animation deita fora as animações de uma camada que sai da
    /// janela, por isso refazem-se quando a vista entra numa.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        rebuild()
    }

    override func layout() {
        super.layout()
        if bounds != canvas.frame { rebuild() }
    }

    /// As cores das camadas não seguem a aparência sozinhas.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuild()
    }

    private func rebuild() {
        canvas.sublayers?.forEach { $0.removeFromSuperlayer() }
        bands.removeAll()
        bars.removeAll()
        sync(animated: false)
    }

    // MARK: - Leituras para a verificação e para a sonda

    /// A fase das partículas de cada faixa que as tem, neste instante.
    var particlePhases: [CGFloat] {
        bands.values.filter { $0.dots.animation(forKey: Self.phaseKey) != nil }
            .compactMap { $0.dots.presentation()?.lineDashPhase }
    }

    /// O que está a ser apresentado em cada faixa: opacidade, espessura na
    /// origem e fase das partículas.
    var presented: [RiverLayout.Ribbon.ID: [Double]] {
        bands.mapValues { band in
            let fill = band.fill.presentation() ?? band.fill
            let mask = band.mask.presentation() ?? band.mask
            let dots = band.dots.presentation() ?? band.dots
            return [Double(fill.opacity), Double(mask.path?.boundingBox.height ?? 0), Double(dots.lineDashPhase)]
        }
    }

    // MARK: - Camadas

    private func sync(animated: Bool) {
        guard let river, window != nil, bounds.width > 0, bounds.height > 0 else { return }
        Self.transaction(0) { canvas.frame = bounds }

        for ribbon in river.ribbons {
            if let band = bands[ribbon.id] {
                update(band, to: ribbon, animated: animated)
            } else {
                let band = makeBand(ribbon)
                bands[ribbon.id] = band
                update(band, to: ribbon, animated: false)
                if animated { fadeIn(band.root) }
            }
        }
        let live = Set(river.ribbons.map(\.id))
        for (id, band) in bands where !live.contains(id) {
            bands[id] = nil
            fadeOut(band.root, animated: animated)
        }

        // A bateria pode estar à esquerda ou à direita: são barras diferentes.
        var seen = Set<String>()
        for bar in river.bars {
            let key = "\(bar.node)@\(bar.frame.minX)"
            seen.insert(key)
            let isNew = bars[key] == nil
            let layer = bars[key] ?? CALayer()
            Self.transaction(isNew || !animated || reduceMotion ? 0 : 0.45) {
                layer.frame = bar.frame
                layer.cornerRadius = min(3, bar.frame.height / 2)
            }
            guard isNew else { continue }
            Self.transaction(0) {
                layer.backgroundColor = resolved(bar.node.color)
                layer.zPosition = 1
                canvas.addSublayer(layer)
            }
            bars[key] = layer
            if animated { fadeIn(layer) }
        }
        for (key, layer) in bars where !seen.contains(key) {
            bars[key] = nil
            fadeOut(layer, animated: animated)
        }
    }

    private func makeBand(_ ribbon: RiverLayout.Ribbon) -> Band {
        let band = Band()
        Self.transaction(0) {
            for layer in [band.root, band.bed, band.fill, band.mask, band.dots] { layer.frame = bounds }
            band.bed.fillColor = resolved(PFColor.fill)
            band.fill.colors = [resolved(ribbon.id.from.color), resolved(ribbon.id.to.color)]
            band.fill.startPoint = CGPoint(x: ribbon.start.x / bounds.width, y: 0.5)
            band.fill.endPoint = CGPoint(x: ribbon.end.x / bounds.width, y: 0.5)
            band.fill.mask = band.mask
            band.dots.fillColor = nil
            band.dots.strokeColor = resolved(ribbon.id.from.ink)
            band.dots.lineCap = .round
            band.dots.lineDashPattern = [0, NSNumber(value: EdgeFlow.particleSpacing)]
            [band.bed, band.fill, band.dots].forEach(band.root.addSublayer)
            canvas.addSublayer(band.root)
        }
        return band
    }

    private func update(_ band: Band, to ribbon: RiverLayout.Ribbon, animated: Bool) {
        let previous = band.ribbon
        band.ribbon = ribbon
        let flow = EdgeFlow(watts: ribbon.watts, isLit: ribbon.isLit, reduceMotion: reduceMotion)

        Self.transaction(animated && previous?.isLit != ribbon.isLit ? fadeDuration : 0) {
            band.bed.opacity = ribbon.isLit ? 0 : 1
            band.fill.opacity = ribbon.isLit ? Float(RiverLayout.Ribbon.opacity) : 0
            band.dots.opacity = flow.hasParticles ? Float(RiverLayout.Ribbon.dotOpacity) : 0
        }

        // `path` não tem animação implícita: só anima com uma explícita.
        let shape = ribbon.path()
        let morphs = animated && !reduceMotion
        morph(band.bed, to: shape, animated: morphs)
        morph(band.mask, to: shape, animated: morphs)
        morph(band.dots, to: ribbon.centerline(), animated: morphs)
        Self.transaction(0) { band.dots.lineWidth = ribbon.dotDiameter }

        if flow.hasParticles { startParticles(band, speed: flow.particleSpeed) } else { stopParticles(band) }
    }

    private func morph(_ layer: CAShapeLayer, to path: CGPath, animated: Bool) {
        guard layer.path != path else { return }
        let from = layer.presentation()?.path ?? layer.path
        Self.transaction(0) { layer.path = path }
        guard animated, let from else {
            layer.removeAnimation(forKey: "path")
            return
        }
        let animation = CABasicAnimation(keyPath: "path")
        animation.fromValue = from
        animation.toValue = path
        animation.duration = 0.45
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        animation.preferredFrameRateRange = Self.frameRate
        layer.add(animation, forKey: "path")
    }

    // MARK: - Partículas

    private static let frameRate = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)

    /// Partículas paradas no sítio, para a sonda de movimento medir só as transições.
    static var freezesParticles = false

    private func startParticles(_ band: Band, speed: Double) {
        if Self.freezesParticles {
            band.dots.removeAnimation(forKey: Self.phaseKey)
            return
        }
        // Uma leitura nova mexe na velocidade por pouco. Só se troca a
        // animação quando a diferença se vê, e continua de onde ia.
        guard band.dots.animation(forKey: Self.phaseKey) == nil || abs(band.speed - speed) > 1 else { return }
        let spacing = EdgeFlow.particleSpacing
        let phase = band.dots.presentation()?.lineDashPhase ?? 0
        let move = CABasicAnimation(keyPath: Self.phaseKey)
        move.fromValue = phase
        move.toValue = phase - spacing
        move.duration = spacing / speed
        move.repeatCount = .infinity
        move.timingFunction = CAMediaTimingFunction(name: .linear)
        move.preferredFrameRateRange = Self.frameRate
        band.dots.add(move, forKey: Self.phaseKey)
        band.speed = speed
    }

    private func stopParticles(_ band: Band) {
        band.dots.removeAnimation(forKey: Self.phaseKey)
        band.speed = 0
    }

    // MARK: - Auxiliares

    private var fadeDuration: Double { reduceMotion ? 0.15 : 0.25 }

    private func fadeIn(_ layer: CALayer) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.duration = fadeDuration
        fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
        layer.add(fade, forKey: "fade")
    }

    private func fadeOut(_ layer: CALayer, animated: Bool) {
        guard animated else { layer.removeFromSuperlayer(); return }
        CATransaction.begin()
        CATransaction.setAnimationDuration(fadeDuration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        CATransaction.setCompletionBlock { layer.removeFromSuperlayer() }
        layer.opacity = 0
        CATransaction.commit()
    }

    /// Muda propriedades de camadas com esta duração; 0 muda de uma vez.
    private static func transaction(_ duration: Double, _ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(duration == 0)
        CATransaction.setAnimationDuration(duration)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .easeOut))
        change()
        CATransaction.commit()
    }

    private func resolved(_ color: Color) -> CGColor {
        var cg = NSColor.black.cgColor
        effectiveAppearance.performAsCurrentDrawingAppearance {
            cg = NSColor(color).cgColor
        }
        return cg
    }
}
