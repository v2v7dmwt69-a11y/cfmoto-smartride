// SPDX-License-Identifier: AGPL-3.0-or-later
// SmartRide: CarPlay-inspired landscape interface rendered by the existing dash pipeline.

import Foundation
import OpenCfMotoCore

/// Thread-safe controller because the projection provider is called from the render/link queue.
final class SmartRideController: @unchecked Sendable {
    enum Page: Int, CaseIterable {
        case navigation, music, bike
        var title: String {
            switch self {
            case .navigation: return "NAVEGAÇÃO"
            case .music: return "MÚSICA"
            case .bike: return "MOTA"
            }
        }
        var symbol: String {
            switch self {
            case .navigation: return "MAPA"
            case .music: return "MÚSICA"
            case .bike: return "MOTA"
            }
        }
    }

    private let lock = NSLock()
    private var page: Page = .navigation
    private var selectedPage: Page = .navigation
    private var nowPlaying: DashNowPlaying?
    private var gpsSpeedText: String?
    private var canvas = DashSize(width: 800, height: 384)

    func update(canvas: DashSize, nowPlaying: DashNowPlaying?, speedText: String? = nil) {
        lock.lock(); defer { lock.unlock() }
        self.canvas = canvas
        self.nowPlaying = nowPlaying
        self.gpsSpeedText = speedText?.isEmpty == false ? speedText : nil
    }

    /// Rotary events are the normal iOS focus-navigation path. A tap on Select is a
    /// discrete AVRCP event; iOS does not expose the physical button's press duration.
    func handle(_ input: DashInput) -> MusicCommand? {
        lock.lock(); defer { lock.unlock() }
        switch input {
        case let .knob(delta):
            moveSelection(by: delta)
        case let .key(key):
            switch key {
            case .left, .up:
                moveSelection(by: -1)
            case .right, .down:
                moveSelection(by: 1)
            case .home, .back:
                page = .navigation
                selectedPage = .navigation
            case .assistant:
                page = .navigation
                selectedPage = .navigation
            case .enter:
                page = selectedPage
                if page == .music { return .playPause }
            }
        case .savedPlace:
            page = .navigation
            selectedPage = .navigation
        case let .touch(touch):
            // Dash touch coordinates are canvas pixels. Activate tabs on UP so a drag
            // across the rail never changes the selected page accidentally.
            guard touch.action == .up else { break }
            let sideX = canvas.width * 0.60
            guard Double(touch.x) >= sideX, touch.y >= 42 else { break }
            let tabGap = 7.0
            let tabH = min(42.0, max(32.0, (canvas.height * 0.22 - tabGap * 2) / 3))
            for (index, tab) in Page.allCases.enumerated() {
                let top = 42.0 + Double(index) * (tabH + tabGap)
                if Double(touch.y) >= top && Double(touch.y) <= top + tabH {
                    selectedPage = tab
                    page = tab
                    break
                }
            }
        }
        return nil
    }

    private func moveSelection(by delta: Int) {
        guard delta != 0 else { return }
        let count = Page.allCases.count
        let current = selectedPage.rawValue
        let next = (current + delta % count + count) % count
        selectedPage = Page(rawValue: next) ?? .navigation
    }

    /// Reuses the real map display list produced by DashUIController, then lays out the
    /// SmartRide instrument/sidebar over its right-hand 40 percent.
    func displayList(now: TimeInterval, map: DashDisplayList? = nil) -> DashDisplayList {
        lock.lock(); defer { lock.unlock() }
        let w = max(320, canvas.width), h = max(180, canvas.height)
        let bg = DashColor(rgb: 0x080D16)
        let panel = DashColor(rgb: 0x101722)
        let selected = DashColor(rgb: 0x20344A)
        let muted = DashColor(rgb: 0x9AA9BC)
        let white = DashColor(rgb: 0xF5F8FC)
        let accent = DashColor(rgb: 0x18A7F8)
        let sideX = w * 0.60
        let sideW = w - sideX
        var commands = map?.commands ?? []
        var hits = map?.hitRegions ?? []

        func text(_ value: String, _ rect: DashRect, _ size: Double, _ color: DashColor,
                  _ weight: DashFontWeight = .medium, _ align: DashTextAlignment = .left) {
            commands.append(.text(value, rect,
                DashTextStyle(font: DashFont(size: size, weight: weight), color: color, alignment: align)))
        }
        func fill(_ rect: DashRect, _ color: DashColor, radius: Double = 0) {
            if radius > 0 {
                commands.append(.fill(.roundedRect(rect, topLeft: radius, topRight: radius,
                                                   bottomRight: radius, bottomLeft: radius), color, .nonZero))
            } else {
                commands.append(.fill(.rect(rect), color, .nonZero))
            }
        }

        // Opaque right rail: the original map remains visible in the left 60%.
        fill(DashRect(x: sideX, y: 0, width: sideW, height: h), panel)
        fill(DashRect(x: sideX, y: 0, width: 4, height: h), accent)
        text("CFMOTO  •  SMART RIDE", DashRect(x: sideX + 18, y: 12, width: sideW - 36, height: 20), 11, muted, .bold)

        let tabs = Page.allCases
        let tabTop = 42.0
        let tabGap = 7.0
        let tabH = min(42.0, max(32.0, (h * 0.22 - tabGap * 2) / 3))
        for (index, tab) in tabs.enumerated() {
            let y = tabTop + Double(index) * (tabH + tabGap)
            let rect = DashRect(x: sideX + 14, y: y, width: sideW - 28, height: tabH)
            if selectedPage == tab { fill(rect, selected, radius: 9) }
            if selectedPage == tab {
                fill(DashRect(x: rect.x, y: rect.y + 7, width: 3, height: tabH - 14), accent, radius: 2)
            }
            text(tab.symbol, DashRect(x: rect.x + 14, y: rect.y + 5, width: rect.width - 26, height: tabH - 10),
                 14, selectedPage == tab ? white : muted, .bold)
            hits.append(DashHitRegion(id: "smartride.tab.\(index)", rect: rect))
        }

        let dividerY = h * 0.49
        fill(DashRect(x: sideX + 14, y: dividerY, width: sideW - 28, height: 1), DashColor(rgb: 0x2A3544))

        // Bike telemetry is deliberately not fabricated. These fields remain visible,
        // but show unavailable until the protocol supplies verified motorcycle values.
        let metricTop = dividerY + 12
        let metricGap = 8.0
        let metricW = (sideW - 36) / 2
        let speedRect = DashRect(x: sideX + 14, y: metricTop, width: metricW, height: max(58, h * 0.22))
        let rpmRect = DashRect(x: speedRect.x + metricW + metricGap, y: metricTop, width: metricW, height: speedRect.height)
        fill(speedRect, DashColor(rgb: 0x172231), radius: 9)
        fill(rpmRect, DashColor(rgb: 0x172231), radius: 9)
        text("VELOCIDADE", DashRect(x: speedRect.x + 8, y: speedRect.y + 7, width: metricW - 16, height: 14), 9, muted, .bold)
        text("RPM", DashRect(x: rpmRect.x + 8, y: rpmRect.y + 7, width: metricW - 16, height: 14), 9, muted, .bold)
        text(gpsSpeedText ?? "—", DashRect(x: speedRect.x + 8, y: speedRect.y + 22, width: metricW - 16, height: 29), gpsSpeedText == nil ? 23 : 15, white, .bold)
        text("—", DashRect(x: rpmRect.x + 8, y: rpmRect.y + 22, width: metricW - 16, height: 29), 23, white, .bold)
        text(gpsSpeedText == nil ? "AGUARDANDO GPS" : "VELOCIDADE GPS", DashRect(x: sideX + 16, y: metricTop + speedRect.height + 5, width: sideW - 32, height: 13), 9, muted)

        if page == .music {
            let title = nowPlaying?.title ?? "Sem reprodução"
            let artist = nowPlaying?.artist ?? "Inicia música no iPhone"
            text(title, DashRect(x: sideX + 16, y: h - 48, width: sideW - 32, height: 18), 12, white, .bold)
            text(artist, DashRect(x: sideX + 16, y: h - 27, width: sideW - 32, height: 15), 10, muted)
        } else if page == .navigation {
            let hint = "MAPA  •  60% DO ECRÃ"
            text(hint, DashRect(x: 18, y: h - 22, width: sideX - 36, height: 14), 10, muted)
        } else {
            text("Dados da mota indisponíveis", DashRect(x: sideX + 16, y: h - 28, width: sideW - 32, height: 16), 10, muted)
        }

        text("◀ ▶ SELECIONAR   •   ENTER ABRIR", DashRect(x: sideX + 14, y: h - 13, width: sideW - 28, height: 10), 8, muted)
        return DashDisplayList(size: canvas, background: map?.background ?? bg, commands: commands, hitRegions: hits)
    }

    func holdDisplayList(now: TimeInterval) -> DashDisplayList {
        let list = displayList(now: now)
        return DashDisplayList(size: list.size, background: DashColor(rgb: 0x080D16),
            commands: [.fill(.rect(DashRect(x: 0, y: 0, width: list.size.width, height: list.size.height)), DashColor(rgb: 0x080D16), .nonZero),
                       .text("SMART RIDE PAUSADO", DashRect(x: 0, y: list.size.height / 2 - 20, width: list.size.width, height: 40),
                             DashTextStyle(font: DashFont(size: 24, weight: .bold), color: .white, alignment: .center))])
    }
}

/// Lock-protected mode switch read by the projection queue.
final class SmartRideProjectionRouter: @unchecked Sendable {
    private let lock = NSLock()
    private var smartRide = false
    func setSmartRide(_ active: Bool) { lock.lock(); smartRide = active; lock.unlock() }
    func isSmartRide() -> Bool { lock.lock(); defer { lock.unlock() }; return smartRide }
}
