import CoreGraphics
import Foundation

public enum FlowEdgeKind: Hashable, Sendable, CaseIterable {
    case adapterToSystem, adapterToBattery, batteryToSystem
}

extension PowerSnapshot {
    /// O caudal de cada aresta, em watts.
    public func watts(on edge: FlowEdgeKind) -> Double {
        switch edge {
        case .adapterToSystem:  return adapterToSystem
        case .adapterToBattery: return adapterToBattery
        case .batteryToSystem:  return batteryToSystem
        }
    }
}

public enum RiverNode: Hashable, Sendable {
    case adapter, battery, system, soc, mainRail, other
}

/// A geometria do rio de energia: de onde vem à esquerda, o sistema a meio,
/// as partes dele à direita e, a carregar, a bateria por baixo do sistema.
/// Pontos, com a origem no canto superior esquerdo.
///
/// A espessura conserva-se: o que entra numa barra é o que sai dela. Com mais
/// watts o rio inteiro engrossa, pela raiz quadrada, para 5 W ainda se verem.
/// Os rótulos têm sítios fixos: não andam de uma leitura para a outra.
public struct RiverLayout: Equatable, Sendable {
    /// Uma margem do rio: um traço vertical onde as faixas encostam.
    public struct Bar: Equatable, Sendable, Identifiable {
        public let node: RiverNode
        public let frame: CGRect
        public var id: RiverNode { node }
    }

    public struct Ribbon: Equatable, Sendable, Identifiable {
        public struct ID: Hashable, Sendable {
            public let from, to: RiverNode
        }

        public let id: ID
        public let watts: Double
        /// O canto de cima de cada ponta.
        public let start, end: CGPoint
        public let thickness: CGFloat
        /// Falso a estabilizar ou sem leitura da origem: só o leito, sem cor.
        public let isLit: Bool
    }

    public struct Label: Equatable, Sendable, Identifiable {
        public let node: RiverNode
        public let watts: Double
        public let frame: CGRect
        public var id: RiverNode { node }
    }

    public static let width: CGFloat = 356
    /// A altura com a bateria no rio: é a da área de desenho, sempre a mesma.
    public static let fullHeight: CGFloat = 200
    private static let shortHeight: CGFloat = 154
    public static let barWidth: CGFloat = 8
    private static let systemX: CGFloat = 160, sliceX: CGFloat = 252
    private static let labelHeight: CGFloat = 35, labelGap: CGFloat = 10
    /// Onde começam as barras, por baixo dos rótulos.
    private static let top = 40.0
    /// A faixa de alturas das partes do sistema.
    private static let sliceTop = 34.0, sliceHeight = 118.0

    static let gap = 4.0
    static let minimum = 3.0
    static let fullScale = 70.0

    public let height: CGFloat
    public let labels: [Label]
    public let bars: [Bar]
    public let ribbons: [Ribbon]

    public init(snapshot: PowerSnapshot, panel: PanelState) {
        let settling = panel.kind == .settling
        func isActive(_ edge: FlowEdgeKind) -> Bool {
            !settling && (snapshot.watts(on: edge) > PanelState.edgeThreshold || snapshot.heldEdges.contains(edge))
        }
        // Na passagem de carregar a ajudar (e ao contrário) a aresta que acaba
        // fica retida 1 s: a bateria só pode estar de um dos lados.
        let charge = snapshot.adapterToBattery, supply = snapshot.batteryToSystem
        let isCharging = isActive(.adapterToBattery) && charge >= supply
        let isSupplying = isActive(.batteryToSystem) && !isCharging

        var feeds: [(node: RiverNode, watts: Double, isLit: Bool)] = []
        if isActive(.adapterToSystem) { feeds.append((.adapter, snapshot.adapterToSystem, true)) }
        if isSupplying { feeds.append((.battery, supply, true)) }
        if feeds.isEmpty {
            feeds = [(panel.origin == .battery ? .battery : .adapter, snapshot.systemTotal ?? 0, false)]
        }

        // Sem leitura do SoC não há repartição: o rio acaba no sistema.
        let slices = snapshot.breakdown
        let system = snapshot.systemTotal ?? 0
        var ends = slices.isEmpty ? [system] : slices.map(\.watts)
        let inside = ends.count
        if isCharging { ends.append(charge) }

        // Espessuras.
        let total = ends.reduce(0) { $0 + max($1, 0) }
        let flow = 40 + 70 * (min(total, Self.fullScale) / Self.fullScale).squareRoot()
        let endHeights = BreakdownLayout.widths(for: ends, total: flow, gap: 0, minimum: Self.minimum)
        let systemHeight = endHeights.prefix(inside).reduce(0, +)
        let chargeHeight = isCharging ? endHeights[inside] : 0
        let feedHeights = BreakdownLayout.widths(for: feeds.map(\.watts), total: systemHeight, gap: 0,
                                                 minimum: Self.minimum)

        var bars: [Bar] = [], ribbons: [Ribbon] = [], labels: [Label] = []
        func bar(_ node: RiverNode, _ x: CGFloat, _ top: Double, _ height: Double) {
            bars.append(Bar(node: node, frame: CGRect(x: x, y: top, width: Self.barWidth, height: height)))
        }
        func ribbon(_ from: RiverNode, _ to: RiverNode, _ watts: Double, _ x0: CGFloat, _ y0: Double,
                    _ x1: CGFloat, _ y1: Double, _ thickness: Double, _ isLit: Bool) {
            ribbons.append(Ribbon(id: .init(from: from, to: to), watts: watts,
                                  start: CGPoint(x: x0 + Self.barWidth, y: y0),
                                  end: CGPoint(x: x1, y: y1), thickness: thickness, isLit: isLit))
        }
        func label(_ node: RiverNode, _ watts: Double, x: CGFloat, y: CGFloat, width: CGFloat) {
            labels.append(Label(node: node, watts: watts,
                                frame: CGRect(x: x, y: y, width: width, height: Self.labelHeight)))
        }

        // Origens. Com duas, a de baixo assenta numa linha fixa e tem o rótulo por baixo.
        var joined = Self.top
        for (index, feed) in feeds.enumerated() {
            let height = feedHeights[index] + (index == 0 ? chargeHeight : 0)
            let y = index == 0 ? Self.top : Double(Self.fullHeight - Self.labelHeight) - 5 - height
            bar(feed.node, 0, y, height)
            ribbon(feed.node, .system, feed.watts, 0, y, Self.systemX, joined, feedHeights[index], feed.isLit)
            label(feed.node, feed.watts + (index == 0 && isCharging ? charge : 0), x: 0,
                  y: index == 0 ? 0 : Self.fullHeight - Self.labelHeight, width: Self.systemX - Self.labelGap)
            joined += feedHeights[index]
        }

        // O sistema, e por baixo dele a bateria a carregar.
        bar(.system, Self.systemX, Self.top, systemHeight)
        label(.system, system, x: Self.systemX, y: 0, width: Self.sliceX - Self.systemX)
        if isCharging {
            let labelY = Self.fullHeight - Self.labelHeight - 2
            let y = min(max(Double(labelY + Self.labelHeight / 2) - chargeHeight / 2, Self.top + systemHeight + 10),
                        Double(Self.fullHeight) - chargeHeight)
            bar(.battery, Self.systemX, y, chargeHeight)
            ribbon(feeds[0].node, .battery, charge, 0, Self.top + feedHeights[0], Self.systemX, y, chargeHeight, true)
            let x = Self.systemX + Self.barWidth + Self.labelGap
            label(.battery, charge, x: x, y: labelY, width: Self.width - x)
        }

        // As partes do sistema, cada uma na sua linha.
        let tops = Self.place(Array(endHeights.prefix(slices.count)))
        var y = Self.top
        for (index, slice) in slices.enumerated() {
            let node = RiverNode(slice.kind), height = endHeights[index]
            bar(node, Self.sliceX, tops[index], height)
            ribbon(.system, node, slice.watts, Self.systemX, y, Self.sliceX, tops[index], height, !settling)
            let x = Self.sliceX + Self.barWidth + Self.labelGap
            label(node, slice.watts, x: x, y: Self.rowCenter(index, of: slices.count) - Self.labelHeight / 2,
                  width: Self.width - x)
            y += height
        }

        height = isCharging || feeds.count > 1 ? Self.fullHeight : Self.shortHeight
        self.bars = bars
        self.ribbons = ribbons
        self.labels = labels
    }

    static func rowCenter(_ index: Int, of count: Int) -> CGFloat {
        sliceTop + sliceHeight * (Double(index) + 0.5) / Double(count)
    }

    /// Cada barra ao centro da sua linha; as que não cabem empurram as vizinhas.
    static func place(_ heights: [Double]) -> [Double] {
        var tops = [Double](repeating: 0, count: heights.count)
        var edge = sliceTop
        for index in heights.indices {
            tops[index] = max(Double(rowCenter(index, of: heights.count)) - heights[index] / 2, edge)
            edge = tops[index] + heights[index] + gap
        }
        edge = sliceTop + sliceHeight
        for index in heights.indices.reversed() {
            tops[index] = min(tops[index], edge - heights[index])
            edge = tops[index] - gap
        }
        return tops
    }
}

extension RiverNode {
    init(_ kind: BreakdownSlice.Kind) {
        switch kind {
        case .soc:      self = .soc
        case .mainRail: self = .mainRail
        case .other:    self = .other
        }
    }
}
