// SPDX-License-Identifier: GPL-2.0-or-later
//
// All companies are invented for the game. Any resemblance to real companies
// or ticker symbols is unintended.

import Foundation

public enum Sector: String, Codable, CaseIterable, Sendable {
    case technology, energy, health, finance, consumer, industry, space, entertainment

    public var displayName: String {
        switch self {
        case .technology: return "Technologie"
        case .energy: return "Energie"
        case .health: return "Gesundheit"
        case .finance: return "Finanzen"
        case .consumer: return "Konsum"
        case .industry: return "Industrie"
        case .space: return "Raumfahrt"
        case .entertainment: return "Unterhaltung"
        }
    }

    /// SF Symbol for the sector.
    public var symbolName: String {
        switch self {
        case .technology: return "cpu"
        case .energy: return "bolt.fill"
        case .health: return "cross.case.fill"
        case .finance: return "building.columns.fill"
        case .consumer: return "cart.fill"
        case .industry: return "gearshape.2.fill"
        case .space: return "airplane.departure"
        case .entertainment: return "gamecontroller.fill"
        }
    }
}

public enum RiskLevel: String, Sendable {
    case low, medium, high

    public var displayName: String {
        switch self {
        case .low: return "Gering"
        case .medium: return "Mittel"
        case .high: return "Hoch"
        }
    }
}

public struct StockDefinition: Identifiable, Hashable, Sendable {
    public let symbol: String
    public let name: String
    public let sector: Sector
    /// Price on the day a new game starts.
    public let initialPrice: Double
    /// Typical price movement within one hour (standard deviation of the log return).
    public let hourlyVolatility: Double
    /// Long-term trend per hour (log return), usually slightly positive.
    public let hourlyDrift: Double
    /// Average number of company news events per hour.
    public let newsPerHour: Double
    public let summary: String

    public var id: String { symbol }

    public var risk: RiskLevel {
        switch hourlyVolatility {
        case ..<0.022: return .low
        case ..<0.038: return .medium
        default: return .high
        }
    }
}

public enum StockCatalog {
    public static let all: [StockDefinition] = [
        StockDefinition(
            symbol: "NVQX", name: "NovaQuant Systems", sector: .technology,
            initialPrice: 184.20, hourlyVolatility: 0.030, hourlyDrift: 0.0004, newsPerHour: 0.5,
            summary: "Entwickelt Quantenprozessoren für Rechenzentren. Hohe Erwartungen, starke Schwankungen."
        ),
        StockDefinition(
            symbol: "PHXE", name: "Phoenix Energy Grid", sector: .energy,
            initialPrice: 62.75, hourlyVolatility: 0.020, hourlyDrift: 0.0002, newsPerHour: 0.35,
            summary: "Betreibt Solar- und Speicherparks. Solide Erträge, eher ruhiger Kursverlauf."
        ),
        StockDefinition(
            symbol: "ORBX", name: "Orbital Freight Lines", sector: .space,
            initialPrice: 41.10, hourlyVolatility: 0.052, hourlyDrift: 0.0005, newsPerHour: 0.7,
            summary: "Fracht in den Orbit. Jeder Raketenstart kann den Kurs kräftig bewegen."
        ),
        StockDefinition(
            symbol: "HLXB", name: "Helix BioWorks", sector: .health,
            initialPrice: 97.40, hourlyVolatility: 0.041, hourlyDrift: 0.0003, newsPerHour: 0.6,
            summary: "Biotech-Firma mit mehreren Medikamenten in klinischen Studien."
        ),
        StockDefinition(
            symbol: "VLTM", name: "Voltara Motors", sector: .industry,
            initialPrice: 128.90, hourlyVolatility: 0.034, hourlyDrift: 0.0003, newsPerHour: 0.5,
            summary: "Baut elektrische Lastwagen und Ladestationen für Logistikzentren."
        ),
        StockDefinition(
            symbol: "AQPR", name: "AquaPure Holdings", sector: .consumer,
            initialPrice: 54.30, hourlyVolatility: 0.015, hourlyDrift: 0.0002, newsPerHour: 0.25,
            summary: "Wasserfilter und Getränke. Ein defensiver Wert mit geringen Schwankungen."
        ),
        StockDefinition(
            symbol: "NBLG", name: "Nebula Games", sector: .entertainment,
            initialPrice: 33.65, hourlyVolatility: 0.045, hourlyDrift: 0.0004, newsPerHour: 0.6,
            summary: "Spielestudio mit einem großen Online-Hit. Neue Releases sorgen für Kurssprünge."
        ),
        StockDefinition(
            symbol: "IRCR", name: "Ironclad Robotics", sector: .industry,
            initialPrice: 212.50, hourlyVolatility: 0.027, hourlyDrift: 0.0003, newsPerHour: 0.4,
            summary: "Industrieroboter für Fabriken weltweit. Wachstum mit Auftragsschwankungen."
        ),
        StockDefinition(
            symbol: "BRWH", name: "Brewhaus Foods", sector: .consumer,
            initialPrice: 23.80, hourlyVolatility: 0.018, hourlyDrift: 0.0001, newsPerHour: 0.3,
            summary: "Lebensmittel- und Getränkekonzern mit bekannten Marken im Supermarktregal."
        ),
        StockDefinition(
            symbol: "SHDP", name: "ShadowPay Financial", sector: .finance,
            initialPrice: 76.15, hourlyVolatility: 0.031, hourlyDrift: 0.0003, newsPerHour: 0.45,
            summary: "Digitale Zahlungsplattform für Online-Händler. Reagiert stark auf Zinsnachrichten."
        ),
        StockDefinition(
            symbol: "CRYL", name: "Cryo Logistics", sector: .industry,
            initialPrice: 15.25, hourlyVolatility: 0.048, hourlyDrift: 0.0002, newsPerHour: 0.55,
            summary: "Kühllogistik für Medikamente und Lebensmittel. Kleiner Wert, große Ausschläge."
        ),
        StockDefinition(
            symbol: "ZPHB", name: "Zephyr Bank", sector: .finance,
            initialPrice: 48.60, hourlyVolatility: 0.019, hourlyDrift: 0.0002, newsPerHour: 0.3,
            summary: "Traditionsbank mit wachsendem Onlinegeschäft. Zahlt verlässlich, bewegt sich langsam."
        ),
    ]

    private static let bySymbol: [String: StockDefinition] = Dictionary(uniqueKeysWithValues: all.map { ($0.symbol, $0) })

    public static func definition(for symbol: String) -> StockDefinition? {
        bySymbol[symbol]
    }
}
