import PowerFlowCore
import SwiftUI

/// O detalhe da bateria, no nível 2 do painel.
struct BatteryDetailView: View {
    let copy: BatteryCopy
    let back: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelSubHeader(title: L10n.string("r_batt"), subtitle: copy.subtitle, back: back)

            VStack(alignment: .leading, spacing: PFSpace.s) {
                VStack(alignment: .leading, spacing: 1) {
                    PFHeroText(text: copy.percent)
                    Text(copy.state)
                        .pfType(.body)
                        .foregroundStyle(PFColor.fg2)
                }
                .accessibilityElement(children: .combine)

                GeometryReader { proxy in
                    Capsule().fill(PFColor.fill)
                    Capsule().fill(PFColor.amber)
                        .frame(width: max(proxy.size.width * copy.level, proxy.size.height))
                }
                .frame(height: 10)
                .accessibilityHidden(true)
            }
            .padding(EdgeInsets(top: PFSpace.xs, leading: PFSpace.l, bottom: PFSpace.l, trailing: PFSpace.l))

            VStack(spacing: 0) {
                ForEach(copy.metrics) { metric in
                    if metric.id != copy.metrics.first?.id {
                        Rectangle().fill(PFColor.sep).frame(height: 1)
                    }
                    row(metric)
                }
            }
            .pfCard(vertical: PFSpace.xs)
            .padding([.horizontal, .bottom], PFSpace.popoverMargin)

            if let why = copy.why {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.string("b_why"))
                        .font(.system(size: 12, weight: .semibold))
                    Text(why)
                        .pfType(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(PFColor.fg)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 10)
                .padding(.horizontal, PFSpace.m)
                .background {
                    RoundedRectangle(cornerRadius: PFRadius.banner, style: .continuous).fill(PFColor.fill)
                }
                .accessibilityElement(children: .combine)
                .padding(EdgeInsets(top: 0, leading: PFSpace.popoverMargin, bottom: PFSpace.popoverMargin,
                                    trailing: PFSpace.popoverMargin))
            }
        }
    }

    private func row(_ metric: BatteryCopy.Metric) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PFSpace.s) {
            Text(metric.label)
                .pfType(.body)
                .foregroundStyle(PFColor.fg2)
                .fixedSize()
            Spacer(minLength: 0)
            if let detail = metric.detail {
                Text(detail)
                    .pfType(.minimum)
                    .monospacedDigit()
                    .foregroundStyle(PFColor.fg2)
            }
            Text(metric.value)
                .pfType(.number)
                .monospacedDigit()
                .foregroundStyle(PFColor.fg)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }
}
