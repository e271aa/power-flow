import PowerFlowCore
import SwiftUI

/// Verdadeiro quando a interface é renderizada para uma imagem parada
/// (`--snapshot`). Aí não há camadas animadas, e as partículas desenham-se
/// congeladas para a imagem mostrar o mesmo que o ecrã.
private struct StaticRenderKey: EnvironmentKey {
    static let defaultValue = false
}

/// Liga Reduzir Movimento sem mexer na definição do sistema (`--reduce-motion`).
private struct ForceReduceMotionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var isStaticRender: Bool {
        get { self[StaticRenderKey.self] }
        set { self[StaticRenderKey.self] = newValue }
    }

    var forceReduceMotion: Bool {
        get { self[ForceReduceMotionKey.self] }
        set { self[ForceReduceMotionKey.self] = newValue }
    }
}

extension RiverNode {
    /// Traço e preenchimento. Nunca é texto.
    var color: Color {
        switch self {
        case .adapter:      return PFColor.green
        case .battery:      return PFColor.amber
        case .system, .soc: return PFColor.blue
        case .mainRail:     return PFColor.blue2
        case .other:        return PFColor.rest
        }
    }

    /// As partículas: com a cor da faixa confundiam-se com ela.
    var ink: Color {
        switch self {
        case .adapter: return PFColor.greenInk
        case .battery: return PFColor.amberInk
        default:       return PFColor.blueInk
        }
    }
}

extension RiverLayout.Ribbon {
    static let opacity = 0.42

    /// Uma faixa: duas margens em S, com a mesma espessura nas duas pontas.
    func path() -> CGPath {
        let path = CGMutablePath()
        let middle = (start.x + end.x) / 2
        path.move(to: start)
        path.addCurve(to: end, control1: CGPoint(x: middle, y: start.y), control2: CGPoint(x: middle, y: end.y))
        path.addLine(to: CGPoint(x: end.x, y: end.y + thickness))
        path.addCurve(to: CGPoint(x: start.x, y: start.y + thickness),
                      control1: CGPoint(x: middle, y: end.y + thickness),
                      control2: CGPoint(x: middle, y: start.y + thickness))
        path.closeSubpath()
        return path
    }

    static let dotOpacity = 0.7
    var dotDiameter: CGFloat { min(3, thickness * 0.7) }

    /// O meio da faixa, por onde corre uma só fila de partículas.
    func centerline() -> CGPath {
        let path = CGMutablePath()
        let middle = (start.x + end.x) / 2, half = thickness / 2
        path.move(to: CGPoint(x: start.x, y: start.y + half))
        path.addCurve(to: CGPoint(x: end.x, y: end.y + half),
                      control1: CGPoint(x: middle, y: start.y + half),
                      control2: CGPoint(x: middle, y: end.y + half))
        return path
    }
}

/// O rio de energia: de onde vem, o sistema, e para onde vai.
///
/// O sentido lê-se parado, da esquerda para a direita; a quantidade, pela
/// espessura. As partículas só acrescentam movimento.
struct RiverView: View {
    let snapshot: PowerSnapshot
    let panel: PanelState
    let copy: PanelCopy

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.forceReduceMotion) private var forceReduceMotion
    @Environment(\.isStaticRender) private var isStaticRender

    private var reduceMotion: Bool { systemReduceMotion || forceReduceMotion }

    var body: some View {
        let layout = RiverLayout(snapshot: snapshot, panel: panel)

        ZStack(alignment: .topLeading) {
            // Ao vivo são camadas do Core Animation, que animam as faixas sem a
            // app desenhar fotogramas. A área não muda de tamanho com o rio:
            // mudar refazia as camadas a meio da animação da altura.
            Group {
                if isStaticRender {
                    Canvas { context, _ in draw(layout, in: &context) }
                } else {
                    RiverLayers(layout: layout, reduceMotion: reduceMotion)
                }
            }
            .frame(width: RiverLayout.width, height: RiverLayout.fullHeight)
            .accessibilityHidden(true)

            ForEach(layout.labels) { label in
                text(label)
                    .frame(width: label.frame.width, height: label.frame.height, alignment: .leading)
                    .offset(x: label.frame.minX, y: label.frame.minY)
            }
        }
        .frame(width: RiverLayout.width, height: layout.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : PFMotion.layout, value: layout.height)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(copy.voDiagram)
    }

    @ViewBuilder
    private func text(_ label: RiverLayout.Label) -> some View {
        let content = VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text(name(of: label.node))
                    .pfType(.secondary)
                    .foregroundStyle(PFColor.fg2)
                if label.node == .battery { LevelChevrons(activity: copy.batteryActivity) }
            }
            Text(value(of: label))
                .pfType(.value)
                .monospacedDigit()
                .foregroundStyle(copy.isDimmed ? PFColor.fg2 : PFColor.fg)
                .animation(PFMotion.settleInk, value: copy.isDimmed)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)

        switch label.node {
        case .other: content.help(L10n.string("bd_rest_note"))
        // O texto já não diz o sentido; este rótulo diz.
        case .battery: content.accessibilityLabel(copy.voBattery ?? copy.batteryLabel)
        default: content
        }
    }

    private func name(of node: RiverNode) -> String {
        switch node {
        case .adapter:  return L10n.string("n_adapter")
        case .battery:  return copy.batteryLabel
        case .system:   return L10n.string("n_system")
        case .soc:      return L10n.string("bd_soc")
        case .mainRail: return L10n.string("bd_main")
        case .other:    return L10n.string("bd_rest")
        }
    }

    private func value(of label: RiverLayout.Label) -> String {
        switch label.node {
        case .adapter: return copy.adapter.text
        case .battery: return copy.battery.text
        default:       return PFFormat().watts(label.watts)
        }
    }

    // MARK: - Imagem parada

    private func draw(_ layout: RiverLayout, in context: inout GraphicsContext) {
        for ribbon in layout.ribbons {
            let path = Path(ribbon.path())
            guard ribbon.isLit else {
                context.fill(path, with: .color(PFColor.fill))
                continue
            }
            var band = context
            band.opacity = RiverLayout.Ribbon.opacity
            band.fill(path, with: .linearGradient(
                Gradient(colors: [ribbon.id.from.color, ribbon.id.to.color]),
                startPoint: ribbon.start, endPoint: CGPoint(x: ribbon.end.x, y: ribbon.start.y)))
            if EdgeFlow(watts: ribbon.watts, reduceMotion: reduceMotion).hasParticles {
                context.stroke(Path(ribbon.centerline()),
                               with: .color(ribbon.id.from.ink.opacity(RiverLayout.Ribbon.dotOpacity)),
                               style: StrokeStyle(lineWidth: ribbon.dotDiameter, lineCap: .round,
                                                  dash: [0, EdgeFlow.particleSpacing]))
            }
        }
        for bar in layout.bars {
            context.fill(Path(roundedRect: bar.frame, cornerRadius: min(3, bar.frame.height / 2)),
                         with: .color(bar.node.color))
        }
    }
}
