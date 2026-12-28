/*
 * File: SentimentView.swift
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
import Charts

// Tab Sentiment: Fear & Greed Index (Alternative.me).
// Gauge besar + perbandingan kemarin/minggu lalu/bulan lalu +
// grafik mini 30 hari. Data dari FearGreedService (cache-aware).
struct SentimentView: View {
    @ObservedObject var service: FearGreedService
    @Environment(\.colorScheme) private var colorScheme
    @State private var needleValue: Double = 0

    var body: some View {
        Group {
            if let today = service.today {
                content(today: today)
            } else if service.isLoading {
                ProgressView("Loading sentiment…")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
            } else {
                VStack(spacing: 10) {
                    Text(service.errorMessage ?? "No sentiment data yet.")
                        .font(.callout).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Retry") { Task { await service.refresh() } }
                        .buttonStyle(.plain).foregroundStyle(.blue)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            }
        }
        .onAppear { service.loadIfNeeded() }
    }

    @ViewBuilder
    private func content(today: FearGreedDay) -> some View {
        VStack(spacing: 14) {
            gauge(today: today)
            comparisonRow
            chart30d
            Text("The index measures market sentiment from volatility, momentum, social media, surveys, Bitcoin dominance, and search trends. Not financial advice.")
                .font(.caption2).foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
            HStack(spacing: 4) {
                if service.isStale, let d = service.fetchedAt {
                    Text("Offline — last updated \(Self.dateFormatter.string(from: d)) ·")
                }
                Text("Data: Alternative.me")
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .onAppear {
            needleValue = 0
            withAnimation(.easeOut(duration: 0.9)) { needleValue = Double(today.value) }
        }
        .onChange(of: today.value) { v in
            withAnimation(.easeOut(duration: 0.6)) { needleValue = Double(v) }
        }
    }

    // MARK: - Gauge

    private func gauge(today: FearGreedDay) -> some View {
        VStack(spacing: 6) {
            ZStack {
                // Lima segmen zona terpisah dengan celah, ujung membulat:
                // 0-24, 25-44, 45-55, 56-74, 75-100
                ForEach(Array([(0, 25), (25, 45), (45, 56), (56, 75), (75, 100)].enumerated()), id: \.offset) { _, seg in
                    GaugeArc(start: Double(seg.0) + 1.2, end: Double(seg.1) - 1.2)
                        .stroke(CBTheme.sentimentZone(seg.0, colorScheme),
                                style: StrokeStyle(lineWidth: 26, lineCap: .round))
                }
                // Jarum segitiga + hub berwarna zona
                Needle(value: needleValue)
                    .fill(Color.primary)
                Circle()
                    .fill(CBTheme.sentimentZone(today.value, colorScheme))
                    .frame(width: 20, height: 20)
                    .offset(y: 48)
            }
            .frame(width: 280, height: 150)
            VStack(spacing: 2) {
                Text("\(today.value)")
                    .font(.system(size: 32, weight: .bold, design: .rounded))
                Text(today.classification)
                    .font(.headline)
                    .foregroundStyle(CBTheme.sentimentText(today.value, colorScheme))
            }
            HStack {
                Text("0 · Extreme Fear").font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("Extreme Greed · 100").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(width: 300)
        }
    }

    // MARK: - Perbandingan

    private var comparisonRow: some View {
        HStack(spacing: 8) {
            comparisonCell(title: "Yesterday", day: service.yesterday)
            comparisonCell(title: "Last week", day: service.lastWeek)
            comparisonCell(title: "Last month", day: service.lastMonth)
        }
    }

    private func comparisonCell(title: String, day: FearGreedDay?) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            if let day {
                Text("\(day.value)")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(CBTheme.sentimentText(day.value, colorScheme))
                Text(day.classification)
                    .font(.caption2)
                    .foregroundStyle(CBTheme.sentimentText(day.value, colorScheme))
                    .lineLimit(1)
            } else {
                Text("—").font(.title3.weight(.bold)).foregroundStyle(.secondary)
                Text(" ").font(.caption2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(Color.secondary.opacity(colorScheme == .dark ? 0.10 : 0.12))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Grafik 30 hari

    private var chart30d: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Last 30 days").font(.callout).fontWeight(.semibold)
            Chart {
                ForEach([25, 50, 75], id: \.self) { level in
                    RuleMark(y: .value("Level", level))
                        .foregroundStyle(.secondary.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 0.5, dash: [4, 4]))
                }
                ForEach(service.chartDays) { day in
                    AreaMark(x: .value("Date", day.date), y: .value("Index", day.value))
                        .foregroundStyle(CBTheme.sentimentZone(service.today?.value ?? 50, colorScheme).opacity(0.18))
                    LineMark(x: .value("Date", day.date), y: .value("Index", day.value))
                        .foregroundStyle(CBTheme.sentimentZone(service.today?.value ?? 50, colorScheme))
                        .lineStyle(StrokeStyle(lineWidth: 2))
                }
                if let today = service.today {
                    PointMark(x: .value("Date", today.date), y: .value("Index", today.value))
                        .foregroundStyle(CBTheme.sentimentZone(today.value, colorScheme))
                        .symbolSize(50)
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4))
            }
            .chartYScale(domain: 0...100)
            .chartYAxis {
                AxisMarks(values: [0, 25, 50, 75, 100])
            }
            .frame(height: 85)
        }
        .padding(12)
        .background(Color.secondary.opacity(colorScheme == .dark ? 0.08 : 0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()
}

// Busur gauge: nilai 0 di kiri, 100 di kanan, lewat atas.
// Digambar sebagai rangkaian titik yang dihitung sendiri
// (x = cx + r*cos, y = cy - r*sin) supaya arah busur tidak
// bergantung pada semantik clockwise addArc yang membingungkan.
private struct GaugeArc: Shape {
    let start: Double
    let end: Double
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY + 48)
        let radius: CGFloat = 112
        var p = Path()
        let steps = 40
        for i in 0...steps {
            let v = start + (end - start) * Double(i) / Double(steps)
            let a = (180 - v * 1.8) * Double.pi / 180
            let pt = CGPoint(x: center.x + radius * CGFloat(cos(a)),
                             y: center.y - radius * CGFloat(sin(a)))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

// Jarum segitiga dari pusat gauge ke arah nilai.
private struct Needle: Shape {
    var value: Double
    var animatableData: Double {
        get { value }
        set { value = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY + 48)
        let angle = (180 - value * 1.8) * Double.pi / 180
        let dir = CGPoint(x: CGFloat(cos(angle)), y: -CGFloat(sin(angle)))
        let perp = CGPoint(x: -dir.y, y: dir.x)
        let tip = CGPoint(x: center.x + 78 * dir.x, y: center.y + 78 * dir.y)
        let base1 = CGPoint(x: center.x + 10 * perp.x, y: center.y + 10 * perp.y)
        let base2 = CGPoint(x: center.x - 10 * perp.x, y: center.y - 10 * perp.y)
        var p = Path()
        p.move(to: tip)
        p.addLine(to: base1)
        p.addLine(to: base2)
        p.closeSubpath()
        return p
    }
}
