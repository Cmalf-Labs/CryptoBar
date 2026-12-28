/*
 * File: Theme.swift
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

// Warna adaptif per appearance (v1.2, perbaikan light mode).
//
// Panel memakai NSVisualEffectView .hudWindow yang di light mode sangat
// tembus wallpaper: teks dan palet hijau/merah jadi pucat dan
// keterbacaannya berubah mengikuti wallpaper. Perbaikannya bukan
// menghilangkan kaca, tapi melapisi permukaan yang lebih padat khusus
// light mode. Dark mode sengaja tidak disentuh (permukaan transparan,
// warna persis seperti v1.1.1).
enum CBTheme {
    // Lapisan permukaan panel: putih padat di light, bening di dark.
    static func panelSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? .clear : Color.white.opacity(0.88)
    }

    // Permukaan kartu di dalam panel (Settings, dsb).
    static func cardSurface(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.clear : Color.white.opacity(0.55)
    }

    // Hijau naik / merah turun: di light mode lebih gelap dan jenuh
    // supaya kontras teks persen tetap >= 4.5:1 di atas permukaan panel.
    static func profit(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.133, green: 0.773, blue: 0.369)
                        : Color(red: 0.086, green: 0.396, blue: 0.204)
    }

    static func loss(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0.937, green: 0.266, blue: 0.266)
                        : Color(red: 0.725, green: 0.110, blue: 0.110)
    }

    // Warna segmen gauge Fear & Greed: cerah di kedua mode,
    // Versi light sebelumnya terlalu gelap sehingga
    // terlihat butek/keruh di atas permukaan putih.
    static func sentimentZone(_ value: Int, _ scheme: ColorScheme) -> Color {
        switch value {
        case ..<25:  return Color(red: 0.957, green: 0.318, blue: 0.118)  // merah-oranye
        case ..<45:  return Color(red: 0.984, green: 0.549, blue: 0.000)  // oranye
        case ..<56:  return Color(red: 0.984, green: 0.753, blue: 0.176)  // kuning
        case ..<75:  return Color(red: 0.604, green: 0.804, blue: 0.196)  // hijau muda
        default:     return Color(red: 0.263, green: 0.627, blue: 0.278)  // hijau
        }
    }

    // Warna teks sentimen: di light mode lebih gelap dari segmennya
    // supaya label dan angka perbandingan tetap kontras di atas putih.
    static func sentimentText(_ value: Int, _ scheme: ColorScheme) -> Color {
        if scheme == .dark { return sentimentZone(value, scheme) }
        switch value {
        case ..<25:  return Color(red: 0.800, green: 0.200, blue: 0.051)
        case ..<45:  return Color(red: 0.780, green: 0.325, blue: 0.043)
        case ..<56:  return Color(red: 0.631, green: 0.455, blue: 0.008)
        case ..<75:  return Color(red: 0.306, green: 0.514, blue: 0.047)
        default:     return Color(red: 0.086, green: 0.396, blue: 0.204)
        }
    }
}

// Modifier latar panel: terapkan di root view panel utama dan aux.
private struct PanelSurfaceModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    func body(content: Content) -> some View {
        content
            .background(CBTheme.panelSurface(colorScheme))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

extension View {
    func panelSurface() -> some View { modifier(PanelSurfaceModifier()) }
}
