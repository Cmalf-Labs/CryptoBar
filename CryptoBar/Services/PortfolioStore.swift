/*
 * File: PortfolioStore.swift
 *
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Copyright (C) 2025 Cmalf-Labs
 *
 * This file is part of CryptoBar.
 *
 * CryptoBar is free software: you can redistribute it and/or modify it
 * under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * CryptoBar is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.
 * See the GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import Foundation
import Combine

/// Satu kepemilikan portfolio lite: koin + jumlah + harga beli
/// rata-rata opsional (beserta mata uang saat dicatat).
struct Holding: Codable, Identifiable, Equatable {
    let coinID: String        // cg_id
    let symbol: String
    var amount: Double
    var avgBuyPrice: Double?  // nil = tanpa P/L
    var avgBuyCurrency: String? // kode fiat kecil, mis. "usd"
    var realizedPL: Double?     // kumulatif hasil Sell, nil = belum pernah
    var realizedCurrency: String?
    var id: String { coinID }
}

/// Penyimpanan portfolio lokal: UserDefaults JSON, tanpa akun/API key.
@MainActor
final class PortfolioStore: ObservableObject {
    @Published private(set) var holdings: [Holding] = []
    private let key = "portfolioHoldingsV1"

    init() { load() }

    func holding(for coinID: String) -> Holding? {
        holdings.first { $0.coinID.lowercased() == coinID.lowercased() }
    }

    /// Tambah atau perbarui (koin yang sama tidak dobel).
    func upsert(_ holding: Holding) {
        if let i = holdings.firstIndex(where: { $0.coinID.lowercased() == holding.coinID.lowercased() }) {
            holdings[i] = holding
        } else {
            holdings.append(holding)
        }
        save()
    }

    func remove(_ holding: Holding) {
        holdings.removeAll { $0.coinID.lowercased() == holding.coinID.lowercased() }
        save()
    }

    private func load() {
        guard let raw = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([Holding].self, from: raw) else { return }
        holdings = decoded
    }

    private func save() {
        if let raw = try? JSONEncoder().encode(holdings) {
            UserDefaults.standard.set(raw, forKey: key)
        }
    }
}
