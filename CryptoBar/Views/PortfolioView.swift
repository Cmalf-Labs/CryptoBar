/*
 * File: PortfolioView.swift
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

import SwiftUI

// Portfolio lite: kepemilikan manual + harga beli rata-rata (P/L).
// Harga live dari aliran CoinGecko yang sama dengan daftar harga.
struct PortfolioView: View {
    @EnvironmentObject var vm: CryptoViewModel
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var store = PortfolioStore()

    // Form tambah/edit
    @State private var showForm = false
    @State private var formQuery = ""
    @State private var formCoin: PriceItem? = nil
    @State private var formAmount = ""
    @State private var formAvgBuy = ""
    @State private var formError: String? = nil
    @State private var deleteCandidate: Holding? = nil

    // Form Buy/Sell
    @State private var tradeHolding: Holding? = nil
    @State private var tradeIsBuy = true
    @State private var tradeAmount = ""
    @State private var tradePrice = ""
    @State private var tradeOldAvg = ""
    @State private var tradeError: String? = nil

    // Baris terhitung: kepemilikan + harga live
    private struct Row: Identifiable {
        let holding: Holding
        let item: PriceItem?
        var id: String { holding.id }
        var price: Double? { item?.value }
        var positionValue: Double? { price.map { $0 * holding.amount } }
    }

    private var rows: [Row] {
        store.holdings.filter { $0.amount > 0 }
            .map { h in Row(holding: h, item: vm.allItems.first { $0.id.lowercased() == h.coinID.lowercased() }) }
            .sorted { ($0.positionValue ?? 0) > ($1.positionValue ?? 0) }
    }

    private var totalValue: Double { rows.compactMap(\.positionValue).reduce(0, +) }

    // P/L hanya dari koin yang punya harga beli semata-uang tampilan.
    private var plRows: [Row] {
        rows.filter {
            $0.holding.avgBuyPrice != nil &&
            ($0.holding.avgBuyCurrency ?? vm.vs).lowercased() == vm.vs.lowercased() &&
            $0.price != nil
        }
    }
    private var totalPL: Double {
        plRows.reduce(0) { $0 + (($1.price ?? 0) - ($1.holding.avgBuyPrice ?? 0)) * $1.holding.amount }
    }
    private var totalCost: Double {
        plRows.reduce(0) { $0 + ($1.holding.avgBuyPrice ?? 0) * $1.holding.amount }
    }
    private var hasExcludedFromPL: Bool {
        rows.contains { $0.holding.avgBuyPrice == nil ||
            ($0.holding.avgBuyCurrency ?? vm.vs).lowercased() != vm.vs.lowercased() }
    }

    private var totalRealized: Double {
        store.holdings
            .filter { ($0.realizedCurrency ?? vm.vs).lowercased() == vm.vs.lowercased() }
            .compactMap(\.realizedPL).reduce(0, +)
    }

    // Perubahan 24 jam tertimbang nilai posisi.
    private var dayChangeValue: Double {
        rows.reduce(0) { sum, row in
            guard let v = row.positionValue, let pct = row.item?.changeDay else { return sum }
            return sum + v - v / (1 + pct / 100)
        }
    }
    private var dayChangePct: Double {
        let base = totalValue - dayChangeValue
        return base > 0 ? dayChangeValue / base * 100 : 0
    }

    var body: some View {
        VStack(spacing: 12) {
            summaryHeader
            if showForm { formCard }
            if tradeHolding != nil { tradeCard }
            if store.holdings.isEmpty && !showForm {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(rows) { row in holdingRow(row) }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 12)
        .alert("Remove holding?", isPresented: Binding(
            get: { deleteCandidate != nil },
            set: { if !$0 { deleteCandidate = nil } }
        )) {
            Button("Cancel", role: .cancel) { deleteCandidate = nil }
            Button("Remove", role: .destructive) {
                if let h = deleteCandidate { store.remove(h) }
                deleteCandidate = nil
            }
        } message: {
            Text(deleteCandidate.map { "Remove \($0.symbol.uppercased()) from your portfolio?" } ?? "")
        }
    }

    // MARK: - Ringkasan

    private var summaryHeader: some View {
        VStack(spacing: 4) {
            Text("Total value").font(.caption).foregroundStyle(.secondary)
            Text(vm.formatCurrency(totalValue, vs: vm.vs, forceDecimals: true))
                .font(.system(size: 32, weight: .bold, design: .rounded))
            if !plRows.isEmpty {
                let up = totalPL >= 0
                Text("P/L \(up ? "+" : "−")\(vm.formatCurrency(abs(totalPL), vs: vm.vs, forceDecimals: true)) (\(String(format: "%+.2f%%", totalCost > 0 ? totalPL / totalCost * 100 : 0)))")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(up ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme))
                if hasExcludedFromPL {
                    Text("P/L excludes holdings without a buy price in \(vm.vs.uppercased())")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            if totalRealized != 0 {
                let up = totalRealized >= 0
                Text("Realized \(up ? "+" : "−")\(vm.formatCurrency(abs(totalRealized), vs: vm.vs, forceDecimals: true))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(up ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme))
            }
            if totalValue > 0 {
                let up = dayChangeValue >= 0
                Text("24h \(up ? "+" : "−")\(vm.formatCurrency(abs(dayChangeValue), vs: vm.vs, forceDecimals: true)) (\(String(format: "%+.2f%%", dayChangePct)))")
                    .font(.caption)
                    .foregroundStyle(up ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme))
            }
            Button {
                resetForm()
                showForm.toggle()
            } label: {
                Label(showForm ? "Close" : "Add coin", systemImage: showForm ? "xmark" : "plus")
                    .font(.callout.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(Color.secondary.opacity(colorScheme == .dark ? 0.10 : 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "briefcase").font(.largeTitle).foregroundStyle(.secondary)
            Text("No holdings yet. Add your first coin to start tracking value and P/L.")
                .font(.callout).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
        }
        .padding(.top, 32)
    }

    // MARK: - Baris kepemilikan

    private func holdingRow(_ row: Row) -> some View {
        let h = row.holding
        let pl: Double? = {
            guard let price = row.price, let avg = h.avgBuyPrice,
                  (h.avgBuyCurrency ?? vm.vs).lowercased() == vm.vs.lowercased() else { return nil }
            return (price - avg) * h.amount
        }()
        let plPct: Double? = {
            guard let pl, let avg = h.avgBuyPrice, avg > 0 else { return nil }
            return pl / (avg * h.amount) * 100
        }()
        let up = (pl ?? 0) >= 0
        let tint: Color = pl == nil ? Color.secondary.opacity(0.08)
            : (up ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme)).opacity(0.22)
        return HStack(spacing: 10) {
            AsyncImage(url: row.item?.logoURL) { img in img.resizable().scaledToFill() }
            placeholder: { Color.gray.opacity(0.3) }
                .frame(width: 26, height: 26)
                .clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(h.coinID.capitalized).fontWeight(.semibold)
                Text("\(Self.amountText(h.amount)) \(h.symbol.uppercased())")
                    .font(.caption2).foregroundStyle(.secondary)
                if let avg = h.avgBuyPrice {
                    Text("Avg buy \(vm.formatCurrency(avg, vs: h.avgBuyCurrency ?? vm.vs, forceDecimals: true))")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(row.positionValue.map { vm.formatCurrency($0, vs: vm.vs, forceDecimals: true) } ?? "—")
                    .font(.system(.body, design: .monospaced).weight(.semibold))
                if let v = row.positionValue, totalValue > 0 {
                    Text(String(format: "%.1f%% of portfolio", v / totalValue * 100))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let pl, let plPct {
                    Text("\(pl >= 0 ? "+" : "−")\(vm.formatCurrency(abs(pl), vs: vm.vs, forceDecimals: true)) (\(String(format: "%+.2f%%", plPct)))")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(up ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme))
                } else if h.avgBuyPrice != nil {
                    Text("P/L in \((h.avgBuyCurrency ?? "").uppercased())")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                if let realized = h.realizedPL, realized != 0,
                   (h.realizedCurrency ?? vm.vs).lowercased() == vm.vs.lowercased() {
                    Text("Realized \(realized >= 0 ? "+" : "−")\(vm.formatCurrency(abs(realized), vs: vm.vs, forceDecimals: true))")
                        .font(.caption2)
                        .foregroundStyle(realized >= 0 ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme))
                }
            }
            VStack(spacing: 6) {
                Button { startTrade(h, buy: true) } label: { Text("Buy") }
                    .buttonStyle(.plain).foregroundStyle(CBTheme.profit(colorScheme))
                    .help("Buy more")
                Button { startTrade(h, buy: false) } label: { Text("Sell") }
                    .buttonStyle(.plain).foregroundStyle(CBTheme.loss(colorScheme))
                    .help("Sell some")
                Button { startEdit(h) } label: { Image(systemName: "pencil") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Edit holding")
                Button { deleteCandidate = h } label: { Image(systemName: "trash") }
                    .buttonStyle(.plain).foregroundStyle(.red)
                    .help("Remove holding")
            }
            .font(.caption)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .background(LinearGradient(colors: [tint, tint.opacity(0.4)],
                                   startPoint: .leading, endPoint: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Form tambah/edit

    private var formMatches: [PriceItem] {
        let q = formQuery.lowercased().trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return Array(vm.allItems.filter {
            $0.symbol.lowercased().contains(q) || $0.id.lowercased().contains(q)
        }.prefix(6))
    }

    private var formCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(formCoin == nil ? "Add coin" : "Edit \(formCoin!.symbol.uppercased())")
                .font(.headline)
            if formCoin == nil {
                TextField("Search coin (rank 1–1200)…", text: $formQuery)
                    .textFieldStyle(.roundedBorder)
                ForEach(formMatches, id: \.id) { item in
                    Button {
                        formCoin = item
                        if let existing = store.holding(for: item.id) { startEdit(existing) }
                    } label: {
                        HStack {
                            Text(item.id.capitalized).fontWeight(.medium)
                            Text(item.symbol.uppercased()).foregroundStyle(.secondary)
                            Spacer()
                            Text(vm.formatCurrency(item.value, vs: vm.vs)).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Amount").font(.caption).foregroundStyle(.secondary)
                        TextField("0.0", text: $formAmount).textFieldStyle(.roundedBorder)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Avg buy price (\(vm.vs.uppercased()), optional)")
                            .font(.caption).foregroundStyle(.secondary)
                        TextField("—", text: $formAvgBuy).textFieldStyle(.roundedBorder)
                    }
                }
                HStack {
                    Button("Cancel") { resetForm(); showForm = false }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Save") { saveForm() }
                        .buttonStyle(.borderedProminent)
                }
            }
            if let formError {
                Text(formError).font(.caption).foregroundStyle(.red)
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(colorScheme == .dark ? 0.10 : 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
    }

    private func resetForm() {
        formQuery = ""; formCoin = nil; formAmount = ""; formAvgBuy = ""; formError = nil
    }

    private func startEdit(_ h: Holding) {
        formCoin = vm.allItems.first { $0.id.lowercased() == h.coinID.lowercased() }
            ?? PriceItem(id: h.coinID, symbol: h.symbol, value: 0, changeDay: nil, logoURL: nil, cbNumId: nil)
        formAmount = Self.amountText(h.amount)
        formAvgBuy = h.avgBuyPrice.map { Self.amountText($0) } ?? ""
        formError = nil
        showForm = true
    }

    private func saveForm() {
        guard let coin = formCoin else { return }
        let amountText = formAmount.replacingOccurrences(of: ",", with: ".")
        guard let amount = Double(amountText), amount > 0 else {
            formError = "Amount must be a number greater than 0."
            return
        }
        var avg: Double? = nil
        let avgText = formAvgBuy.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: ",", with: ".")
        if !avgText.isEmpty {
            guard let v = Double(avgText), v >= 0 else {
                formError = "Average buy price must be a number, or left empty."
                return
            }
            avg = v
        }
        let existing = store.holding(for: coin.id)
        store.upsert(Holding(coinID: coin.id, symbol: coin.symbol, amount: amount,
                             avgBuyPrice: avg,
                             avgBuyCurrency: avg == nil ? nil : vm.vs.lowercased(),
                             realizedPL: existing?.realizedPL,
                             realizedCurrency: existing?.realizedCurrency))
        resetForm()
        showForm = false
    }


    // MARK: - Buy / Sell lite

    private var tradeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let h = tradeHolding {
                Text("\(tradeIsBuy ? "Buy" : "Sell") \(h.symbol.uppercased())")
                    .font(.headline)
                Text("You hold \(Self.amountText(h.amount)) \(h.symbol.uppercased())\(h.avgBuyPrice.map { " · avg buy \(vm.formatCurrency($0, vs: h.avgBuyCurrency ?? vm.vs, forceDecimals: true))" } ?? "")")
                    .font(.caption).foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Amount").font(.caption).foregroundStyle(.secondary)
                        TextField("0.0", text: $tradeAmount).textFieldStyle(.roundedBorder)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Price (\(vm.vs.uppercased()))").font(.caption).foregroundStyle(.secondary)
                        TextField("0.0", text: $tradePrice).textFieldStyle(.roundedBorder)
                    }
                }
                if tradeIsBuy && h.avgBuyPrice == nil {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Current avg buy price (optional, for P/L)")
                            .font(.caption).foregroundStyle(.secondary)
                        TextField("—", text: $tradeOldAvg).textFieldStyle(.roundedBorder)
                    }
                }
                if !tradeIsBuy && h.avgBuyPrice == nil {
                    Text("No avg buy price recorded, so this sale adds no realized P/L.")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                HStack {
                    Button("Cancel") { tradeHolding = nil }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button(tradeIsBuy ? "Buy" : "Sell") { executeTrade() }
                        .buttonStyle(.borderedProminent)
                        .tint(tradeIsBuy ? CBTheme.profit(colorScheme) : CBTheme.loss(colorScheme))
                }
                if let tradeError {
                    Text(tradeError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .padding(12)
        .background(Color.secondary.opacity(colorScheme == .dark ? 0.10 : 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 12)
    }

    private func startTrade(_ h: Holding, buy: Bool) {
        tradeHolding = h
        tradeIsBuy = buy
        tradeAmount = ""
        tradeOldAvg = ""
        tradeError = nil
        showForm = false
        if let item = vm.allItems.first(where: { $0.id.lowercased() == h.coinID.lowercased() }) {
            tradePrice = Self.amountText(item.value)
        } else {
            tradePrice = ""
        }
    }

    private func executeTrade() {
        guard var h = tradeHolding else { return }
        let qtyText = tradeAmount.replacingOccurrences(of: ",", with: ".")
        let priceText = tradePrice.replacingOccurrences(of: ",", with: ".")
        guard let qty = Double(qtyText), qty > 0 else {
            tradeError = "Amount must be a number greater than 0."
            return
        }
        guard let price = Double(priceText), price >= 0 else {
            tradeError = "Price must be a number."
            return
        }
        if tradeIsBuy {
            // Rata-rata tertimbang; modal lama tak diketahui = tetap kosong
            // kecuali pengguna mengisi rata-rata lamanya.
            var oldAvg = h.avgBuyPrice
            if oldAvg == nil {
                let t = tradeOldAvg.trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: ",", with: ".")
                if !t.isEmpty {
                    guard let v = Double(t), v >= 0 else {
                        tradeError = "Current avg buy price must be a number, or left empty."
                        return
                    }
                    oldAvg = v
                }
            }
            if let oldAvg, (h.avgBuyCurrency ?? vm.vs).lowercased() == vm.vs.lowercased() || h.avgBuyPrice == nil {
                h.avgBuyPrice = (oldAvg * h.amount + price * qty) / (h.amount + qty)
                h.avgBuyCurrency = vm.vs.lowercased()
            }
            h.amount += qty
        } else {
            guard qty <= h.amount else {
                tradeError = "You only hold \(Self.amountText(h.amount)) \(h.symbol.uppercased())."
                return
            }
            if let avg = h.avgBuyPrice,
               (h.avgBuyCurrency ?? vm.vs).lowercased() == vm.vs.lowercased() {
                h.realizedPL = (h.realizedPL ?? 0) + (price - avg) * qty
                h.realizedCurrency = vm.vs.lowercased()
            }
            h.amount -= qty
            // Jual habis: baris disembunyikan, realized tetap tercatat.
        }
        store.upsert(h)
        tradeHolding = nil
    }

    /// Jumlah ringkas: maks 8 desimal, tanpa nol ekor.
    static func amountText(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.maximumFractionDigits = 8
        f.minimumFractionDigits = 0
        f.usesGroupingSeparator = false
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }
}
