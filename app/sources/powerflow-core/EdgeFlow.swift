import Foundation

/// O movimento de uma faixa do rio para o caudal que a atravessa.
public struct EdgeFlow: Equatable, Sendable {
    /// Distância entre partículas, ao longo do caminho.
    public static let particleSpacing: Double = 22
    /// Caudal a partir do qual as partículas já não aceleram.
    private static let fullScale: Double = 70

    /// Falso sem caudal e com Reduzir Movimento: a espessura e as colunas
    /// dizem o mesmo que as partículas, por isso nada essencial se perde.
    public let hasParticles: Bool
    /// Pontos por segundo ao longo do caminho.
    public let particleSpeed: Double

    public init(watts: Double, isLit: Bool = true, reduceMotion: Bool) {
        hasParticles = isLit && !reduceMotion
        particleSpeed = 14 + 46 * sqrt(min(max(watts, 0), Self.fullScale) / Self.fullScale)
    }
}
