// swift-tools-version:5.9
// SPDX-License-Identifier: GPL-2.0-or-later
//
// StockMarketKit: the game engine of PhantomStockMarket.
// Pure Swift + Foundation, no UI, so `swift test` can run it on a macOS runner.
//
//   RandomSource    seeded random numbers (reproducible tests)
//   StockCatalog    the fictional companies
//   PriceSeries     price points per tick and per minute
//   GameState       cash, holdings, quotes, watchlist, history (Codable save game)
//   Simulation      simulated price movement and market news
//   Trading         buying and selling with average-cost accounting
//   SaveGameStore   JSON save file on disk

import PackageDescription

let package = Package(
    name: "StockMarketKit",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(name: "StockMarketKit", targets: ["StockMarketKit"]),
    ],
    targets: [
        .target(name: "StockMarketKit"),
        .testTarget(name: "StockMarketKitTests", dependencies: ["StockMarketKit"]),
    ]
)
