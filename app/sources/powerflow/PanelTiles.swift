import AppKit
import PowerFlowCore
import SwiftUI

/// Os dois mosaicos por baixo do rio: a bateria e as apps que mais gastam.
/// Cada um é um botão inteiro que abre o seu nível 2.
struct PanelTiles: View {
    let battery: BatteryCopy?
    let panel: PanelCopy
    let apps: AppsInput
    let open: (PanelRoute) -> Void

    static let height: CGFloat = 128

    var body: some View {
        HStack(spacing: PFSpace.tileGap) {
            // Mac sem bateria: as apps ficam com a largura toda.
            if let battery {
                Button { open(.battery) } label: { BatteryTile(copy: battery, flow: panel.battery, activity: panel.batteryActivity) }
                    .accessibilityLabel([panel.voBattery, battery.rowSummary].compactMap { $0 }.joined(separator: ". "))
            }
            let copy = AppsCopy(report: apps.report, systemAverage: apps.systemAverage)
            Button { open(.apps) } label: { AppsTile(copy: copy) }
                .accessibilityLabel(([copy.title] + (copy.isWaiting ? [copy.waiting]
                    : copy.rows.prefix(AppsTile.rowCount).map(\.accessibilityLabel))).joined(separator: ". "))
        }
        .buttonStyle(PFTileButtonStyle())
        .frame(height: Self.height)
    }
}

/// A carga é o próprio mosaico: o fundo enche-se até à percentagem.
private struct BatteryTile: View {
    let copy: BatteryCopy
    let flow: PanelCopy.NodeValue
    let activity: PanelState.BatteryActivity

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TileTitle(L10n.string("r_batt"))
            Spacer(minLength: 0)
            HStack(spacing: 7) {
                Text(copy.percent)
                    .pfType(.tile)
                LevelChevrons(activity: activity)
            }
            Text(flow.text)
                .pfType(flow.isWord ? .secondary : .number)
                .padding(.top, 1)
            Text(copy.rowSummary)
                .pfType(.minimum)
                .padding(.top, PFSpace.xs)
        }
        // Tudo em `fg`: o secundário não tinha contraste que chegasse sobre o âmbar.
        .foregroundStyle(PFColor.fg)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .pfTile {
            GeometryReader { proxy in
                PFColor.bg.overlay(PFColor.amber.opacity(0.34))
                    .frame(width: proxy.size.width * copy.level)
            }
        }
    }
}

private struct AppsTile: View {
    let copy: AppsCopy

    static let rowCount = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TileTitle(L10n.string("bd_byapp"))
            Spacer(minLength: 0)
            if copy.isWaiting {
                Text(copy.waiting)
                    .pfType(.secondary)
                    .foregroundStyle(PFColor.fg2)
            } else if copy.rows.isEmpty {
                // Nenhuma app chega a 0,1 W: o consumo é todo do sistema.
                value(copy.otherName, copy.otherValue)
            }
            VStack(spacing: 7) {
                ForEach(copy.isWaiting ? [] : Array(copy.rows.prefix(Self.rowCount))) { row in
                    HStack(spacing: 7) {
                        Image(nsImage: AppIcons.icon(key: row.key, bundleIdentifier: row.bundleIdentifier, pid: row.pid))
                            .resizable()
                            .interpolation(.high)
                            .frame(width: 18, height: 18)
                            .opacity(row.isRunning ? 1 : 0.5)
                        VStack(spacing: 2) {
                            value(row.name, row.value)
                            GeometryReader { proxy in
                                Capsule().fill(PFColor.fill)
                                Capsule().fill(PFColor.blue).frame(width: proxy.size.width * row.fraction)
                            }
                            .frame(height: 3)
                        }
                    }
                    .frame(height: 20)
                }
            }
            Spacer(minLength: 0)
        }
        .pfTile()
    }

    private func value(_ name: String, _ watts: String) -> some View {
        HStack(spacing: PFSpace.xs) {
            Text(name)
                .foregroundStyle(PFColor.fg)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            Text(watts)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(PFColor.fg)
                .fixedSize()
        }
        .font(PFFont.minimum)
        .lineLimit(1)
    }
}

private struct TileTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(spacing: 0) {
            Text(text).pfType(.title).foregroundStyle(PFColor.fg)
            Spacer(minLength: PFSpace.xs)
            PFDisclosure()
        }
    }
}

private struct PFTileButtonStyle: ButtonStyle {
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: PFRadius.card, style: .continuous)
        configuration.label
            .overlay {
                shape.fill(PFColor.fill)
                    .opacity(isHovering || configuration.isPressed ? 1 : 0)
                    .allowsHitTesting(false)
            }
            // O anel de foco segue esta forma.
            .contentShape(shape)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .onHover { isHovering = $0 }
    }
}
