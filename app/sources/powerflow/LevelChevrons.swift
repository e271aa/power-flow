import AppKit
import PowerFlowCore
import SwiftUI

/// Para onde vai a carga: duas setas para baixo quando a bateria fornece, para
/// cima quando carrega. Parada não mostra nada.
///
/// O sentido lê-se na forma; a cor e o piscar só acrescentam. O VoiceOver ouve
/// o sentido no rótulo da bateria.
struct LevelChevrons: View {
    let activity: PanelState.BatteryActivity
    /// Falso: setas paradas, para o valor apontado no histórico.
    var pulses = true

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.forceReduceMotion) private var forceReduceMotion
    @Environment(\.isStaticRender) private var isStaticRender

    static let size = CGSize(width: 9, height: 12)
    fileprivate static let stroke: CGFloat = 2

    var body: some View {
        if activity != .idle {
            let isFalling = activity == .supplying
            ZStack {
                if !pulses || isStaticRender || systemReduceMotion || forceReduceMotion {
                    ForEach(0..<2, id: \.self) { index in
                        Path(Self.path(index, isFalling: isFalling))
                            .stroke(Self.color(isFalling: isFalling),
                                    style: StrokeStyle(lineWidth: Self.stroke, lineCap: .round, lineJoin: .round))
                    }
                } else {
                    PulsingChevrons(isFalling: isFalling)
                }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .accessibilityHidden(true)
        }
    }

    fileprivate static func color(isFalling: Bool) -> Color {
        isFalling ? PFColor.amberInk : PFColor.greenInk
    }

    /// Uma das duas setas, a contar de cima, com o y a crescer para baixo.
    fileprivate static func path(_ index: Int, isFalling: Bool) -> CGPath {
        let top = 1 + CGFloat(index) * 6.5, bottom = top + 3.5
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 1, y: isFalling ? top : bottom))
        path.addLine(to: CGPoint(x: 4.5, y: isFalling ? bottom : top))
        path.addLine(to: CGPoint(x: 8, y: isFalling ? top : bottom))
        return path
    }
}

/// As setas a piscar devagar, uma a seguir à outra no sentido da carga. Anima-as
/// o servidor de renderização, como às partículas do rio.
private struct PulsingChevrons: NSViewRepresentable {
    let isFalling: Bool

    func makeNSView(context: Context) -> ChevronHost { ChevronHost() }
    func updateNSView(_ view: ChevronHost, context: Context) { view.isFalling = isFalling }
}

private final class ChevronHost: NSView {
    var isFalling = true {
        didSet { if isFalling != oldValue { rebuild() } }
    }

    override var isFlipped: Bool { true }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) não é usado")
    }

    /// Os cliques são do mosaico que está por baixo.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// O Core Animation deita fora as animações de uma camada que sai da janela.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        rebuild()
    }

    /// As cores das camadas não seguem a aparência sozinhas.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuild()
    }

    private func rebuild() {
        layer?.sublayers?.forEach { $0.removeFromSuperlayer() }
        guard window != nil else { return }
        var ink: CGColor?
        effectiveAppearance.performAsCurrentDrawingAppearance {
            ink = NSColor(LevelChevrons.color(isFalling: isFalling)).cgColor
        }
        for index in 0..<2 {
            let chevron = CAShapeLayer()
            chevron.frame = CGRect(origin: .zero, size: LevelChevrons.size)
            chevron.path = LevelChevrons.path(index, isFalling: isFalling)
            chevron.fillColor = nil
            chevron.strokeColor = ink
            chevron.lineWidth = LevelChevrons.stroke
            chevron.lineCap = .round
            chevron.lineJoin = .round

            let pulse = CAKeyframeAnimation(keyPath: "opacity")
            pulse.values = [1, 0.35, 1]
            pulse.duration = 1.8
            pulse.timingFunctions = [.init(name: .easeInEaseOut), .init(name: .easeInEaseOut)]
            pulse.repeatCount = .infinity
            // A primeira no sentido da carga vai 0,3 s à frente.
            pulse.timeOffset = (index == 0) == isFalling ? 0.3 : 0
            pulse.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
            if !RiverLayerHost.freezesParticles { chevron.add(pulse, forKey: "pulse") }
            layer?.addSublayer(chevron)
        }
    }
}
