/*
 * File: FearGreedService.swift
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

// MARK: - Model (Fear & Greed Index dari Alternative.me)

/// Satu hari data indeks. `value` 0–100, `classification` label resmi
/// dari API (Extreme Fear … Extreme Greed).
struct FearGreedDay: Codable, Identifiable {
    let value: Int
    let classification: String
    let date: Date
    var id: Date { date }
    /// Nilai dijepit 0–100 untuk keperluan tampilan gauge.
    var clampedValue: Int { min(max(value, 0), 100) }
}

private struct FearGreedResponse: Decodable {
    struct Entry: Decodable {
        let value: String
        let valueClassification: String
        let timestamp: String
        let timeUntilUpdate: String?
        enum CodingKeys: String, CodingKey {
            case value
            case valueClassification = "value_classification"
            case timestamp
            case timeUntilUpdate = "time_until_update"
        }
    }
    let data: [Entry]
}

private struct FearGreedCache: Codable {
    let days: [FearGreedDay]      // terbaru dulu (sesuai urutan API)
    let fetchedAt: Date
}

// MARK: - Service

/// Mengambil Fear & Greed Index (gratis, tanpa API key).
/// Satu request limit=31 cukup untuk hari ini, kemarin, minggu lalu,
/// bulan lalu, dan grafik 30 hari. Indeks update sekali sehari, jadi
/// refresh mengikuti `time_until_update` dari API, bukan interval harga.
/// Respons terakhir di-cache; bila API tidak terjangkau, cache dipakai
/// dan ditandai tanggalnya supaya tidak menyesatkan.
@MainActor
final class FearGreedService: ObservableObject {
    @Published private(set) var days: [FearGreedDay] = []   // terbaru dulu
    @Published private(set) var fetchedAt: Date? = nil
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String? = nil
    /// True bila data yang tampil berasal dari cache karena fetch gagal.
    @Published private(set) var isStale = false

    private var refreshTask: Task<Void, Never>? = nil
    private let cacheKey = "fearGreedCacheV1"

    var today: FearGreedDay? { days.first }
    var yesterday: FearGreedDay? { days.count > 1 ? days[1] : nil }
    var lastWeek: FearGreedDay? { days.count > 7 ? days[7] : nil }
    var lastMonth: FearGreedDay? {
        guard !days.isEmpty else { return nil }
        return days.count > 30 ? days[30] : days.last
    }
    /// 30 hari terakhir urut kronologis untuk grafik.
    var chartDays: [FearGreedDay] { Array(days.prefix(30).reversed()) }

    init() {
        loadCache()
        // Cache bukan hari ini = basi sejak awal, tandai apa adanya.
        if let fetchedAt, !Calendar.current.isDateInToday(fetchedAt), !days.isEmpty {
            isStale = true
        }
    }

    /// Muat bila belum ada data segar hari ini; aman dipanggil berulang
    /// (mis. tiap tab Sentiment dibuka).
    func loadIfNeeded() {
        if let fetchedAt, Calendar.current.isDateInToday(fetchedAt), !days.isEmpty {
            isStale = false
            scheduleRefreshIfNeeded()
            return
        }
        Task { await refresh() }
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let url = URL(string: "https://api.alternative.me/fng/?limit=31")!
            var req = URLRequest(url: url)
            req.timeoutInterval = 15
            let (data, response) = try await URLSession.shared.data(for: req)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            let decoded = try JSONDecoder().decode(FearGreedResponse.self, from: data)
            let parsed: [FearGreedDay] = decoded.data.compactMap { e in
                guard let v = Int(e.value), let ts = TimeInterval(e.timestamp) else { return nil }
                return FearGreedDay(value: v, classification: e.valueClassification,
                                    date: Date(timeIntervalSince1970: ts))
            }
            guard !parsed.isEmpty else { throw URLError(.cannotParseResponse) }
            days = parsed.sorted { $0.date > $1.date }
            fetchedAt = Date()
            isStale = false
            errorMessage = nil
            saveCache()
            if let secs = decoded.data.first?.timeUntilUpdate.flatMap({ TimeInterval($0) }) {
                scheduleRefresh(after: secs + 300)
            } else {
                scheduleRefreshIfNeeded()
            }
        } catch {
            if days.isEmpty {
                errorMessage = "Could not load the Fear & Greed Index."
            } else {
                isStale = true
            }
        }
    }

    // MARK: - Jadwal refresh mengikuti update harian indeks

    private func scheduleRefreshIfNeeded() {
        guard refreshTask == nil else { return }
        // Tanpa petunjuk dari API, cek lagi 6 jam kemudian.
        scheduleRefresh(after: 6 * 3600)
    }

    private func scheduleRefresh(after seconds: TimeInterval) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(seconds, 60)))
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    // MARK: - Cache persisten

    private func loadCache() {
        guard let raw = UserDefaults.standard.data(forKey: cacheKey),
              let cache = try? JSONDecoder().decode(FearGreedCache.self, from: raw) else { return }
        days = cache.days.sorted { $0.date > $1.date }
        fetchedAt = cache.fetchedAt
    }

    private func saveCache() {
        guard let fetchedAt else { return }
        let cache = FearGreedCache(days: days, fetchedAt: fetchedAt)
        if let raw = try? JSONEncoder().encode(cache) {
            UserDefaults.standard.set(raw, forKey: cacheKey)
        }
    }
}
