import AppKit
import PowerFlowCore
import SwiftUI

// Tokens do handoff («Design tokens»: tipografia, espaçamento, raios).
// As cores estão em PFColor.swift. Uma vista usa estes nomes, nunca números soltos.

/// Os 6 papéis de tipografia (SF Pro). Os números levam `.monospacedDigit()` na vista.
enum PFFont {
    /// 40 / 46 · semibold arredondado: consumo agora, % no detalhe da bateria.
    static let display = Font.system(size: 40, weight: .semibold, design: .rounded)
    /// 15 / 19 · semibold: nós, métricas.
    static let value = Font.system(size: 15, weight: .semibold)
    /// 13 / 17 · semibold: títulos de secção.
    static let title = Font.system(size: 13, weight: .semibold)
    /// 13 / 18 · regular: linhas, menus, definições.
    static let body = Font.system(size: 13)
    /// 12 / 16 · regular: rótulos, legendas, avisos.
    static let secondary = Font.system(size: 12)
    /// 11 / 14 · regular: eixos, notas, rótulos dos nós. O mínimo de texto.
    static let minimum = Font.system(size: 11)

    /// Altura de linha de cada papel (a vista aplica `.lineSpacing(lineHeight - tamanho)` quando precisar).
    enum LineHeight {
        static let display: CGFloat = 46
        static let value: CGFloat = 19
        static let title: CGFloat = 17
        static let body: CGFloat = 18
        static let secondary: CGFloat = 16
        static let minimum: CGFloat = 14
    }
}

/// Um papel de tipografia com a altura de linha do handoff.
///
/// O SwiftUI não tem altura de linha: tem espaço entre linhas. A diferença
/// para a altura natural da fonte reparte-se por cima e por baixo, e entre
/// linhas quando o texto quebra.
struct PFType {
    let size: CGFloat
    let weight: Font.Weight
    let lineHeight: CGFloat
    var design: Font.Design = .default

    static let display = PFType(size: 40, weight: .semibold, lineHeight: PFFont.LineHeight.display, design: .rounded)
    static let value = PFType(size: 15, weight: .semibold, lineHeight: PFFont.LineHeight.value, design: .rounded)
    /// A percentagem no mosaico da bateria.
    static let tile = PFType(size: 26, weight: .semibold, lineHeight: 30, design: .rounded)
    static let title = PFType(size: 13, weight: .semibold, lineHeight: PFFont.LineHeight.title)
    /// Um valor ao lado de um rótulo: repartição e apps.
    static let number = PFType(size: 13, weight: .semibold, lineHeight: PFFont.LineHeight.title, design: .rounded)
    static let body = PFType(size: 13, weight: .regular, lineHeight: PFFont.LineHeight.body)
    static let secondary = PFType(size: 12, weight: .regular, lineHeight: PFFont.LineHeight.secondary)
    static let minimum = PFType(size: 11, weight: .regular, lineHeight: PFFont.LineHeight.minimum)
    /// Uma palavra no lugar de um valor («Em pausa», «Desligado»), na linha de um valor.
    static let valueWord = PFType(size: 13, weight: .medium, lineHeight: PFFont.LineHeight.value)

    var font: Font { .system(size: size, weight: weight, design: design) }

    /// O que falta à altura natural da fonte para chegar à altura de linha.
    var extraLeading: CGFloat {
        lineHeight - NSLayoutManager().defaultLineHeight(for: .systemFont(ofSize: size))
    }
}

extension View {
    func pfType(_ type: PFType) -> some View {
        let extra = type.extraLeading
        return font(type.font)
            .lineSpacing(max(extra, 0))
            .padding(.vertical, extra / 2)
    }

    /// Um grupo do painel: cartão com a largura toda, sem linhas a separar.
    func pfCard(vertical: CGFloat = PFSpace.cardPadding, tint: Color? = nil) -> some View {
        padding(.vertical, vertical)
            .padding(.horizontal, PFSpace.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            // A cor assenta no fundo do painel: sobre o cinzento do cartão ficava baça.
            .pfCardBackground { if let tint { PFColor.bg; tint } }
    }

    /// Um mosaico: enche o espaço que lhe dão, com `decoration` por trás do conteúdo.
    func pfTile<Decoration: View>(@ViewBuilder _ decoration: () -> Decoration = { EmptyView() }) -> some View {
        padding(PFSpace.cardPadding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .pfCardBackground(decoration)
    }

    private func pfCardBackground<Decoration: View>(@ViewBuilder _ decoration: () -> Decoration) -> some View {
        let shape = RoundedRectangle(cornerRadius: PFRadius.card, style: .continuous)
        let decoration = decoration()
        return background {
            ZStack(alignment: .leading) {
                PFColor.node
                decoration
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(PFColor.nodeBorder, lineWidth: 1) }
        }
    }
}

/// O número de destaque: o valor grande e a unidade mais pequena, num só texto.
struct PFHeroText: View {
    let text: String
    var isDimmed = false

    var body: some View {
        let parts = text.split(separator: Character(PFFormat.nbsp), maxSplits: 1)
        let unit = parts.count > 1 ? PFFormat.nbsp + parts[1] : ""
        (Text(parts.first ?? "").foregroundColor(isDimmed ? PFColor.fg2 : PFColor.fg)
            + Text(unit).font(.system(size: 22, weight: .medium, design: .rounded)).foregroundColor(PFColor.fg2))
            .pfType(.display)
            .monospacedDigit()
            .kerning(-0.4)
    }
}

/// Espaçamento, base 4.
enum PFSpace {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 12
    static let l: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24

    /// Margem do popover, dos dois lados dos cartões.
    static let popoverMargin: CGFloat = 12
    /// Entre mosaicos.
    static let tileGap: CGFloat = 10
    /// Margem dentro de um cartão. O gráfico tem 328 pt: 380 − 2 × 12 − 2 × 14.
    static let cardPadding: CGFloat = 14
    /// Altura das linhas clicáveis.
    static let rowPopover: CGFloat = 32
    static let rowSettings: CGFloat = 40
}

/// Raios (`.continuous`).
enum PFRadius {
    static let popover: CGFloat = 12
    static let card: CGFloat = 16
    static let menu: CGFloat = 9
    static let banner: CGFloat = 16
    static let button: CGFloat = 6
    static let segment: CGFloat = 5
}
