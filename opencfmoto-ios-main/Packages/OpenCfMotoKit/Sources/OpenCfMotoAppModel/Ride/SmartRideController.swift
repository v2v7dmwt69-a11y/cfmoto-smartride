// SPDX-License-Identifier: AGPL-3.0-or-later
// SmartRide: optional, CarPlay-inspired landscape interface rendered by the existing dash pipeline.

import Foundation
import OpenCfMotoCore

/// Thread-safe controller because the projection provider is called from the render/link queue.
final class SmartRideController: @unchecked Sendable {
    enum Page: Int, CaseIterable { case home, navigation, music, bike
        var title: String {
            switch self { case .home: return "SMART RIDE"; case .navigation: return "NAVEGAÇÃO"
            case .music: return "MÚSICA"; case .bike: return "MOTA" }
        }
    }

    private let lock = NSLock()
    private var page: Page = .home
    private var nowPlaying: DashNowPlaying?
    private var canvas = DashSize(width: 800, height: 384)

    func update(canvas: DashSize, nowPlaying: DashNowPlaying?) {
        lock.lock(); defer { lock.unlock() }
        self.canvas = canvas
        self.nowPlaying = nowPlaying
    }

    /// Returns a music command when ENTER is pressed on the music page.
    func handle(_ input: DashInput) -> MusicCommand? {
        guard case let .key(key) = input else { return nil }
        lock.lock(); defer { lock.unlock() }
        switch key {
        case .left: page = Page(rawValue: max(0, page.rawValue - 1)) ?? .home
        case .right: page = Page(rawValue: min(Page.allCases.count - 1, page.rawValue + 1)) ?? .bike
        case .home: page = .home
        case .back: page = .home
        case .up: page = .home
        case .down: page = .bike
        case .enter:
            if page == .music { return .playPause }
        case .assistant: page = .navigation
        }
        return nil
    }

    func displayList(now: TimeInterval) -> DashDisplayList {
        lock.lock(); defer { lock.unlock() }
        let w = max(320, canvas.width), h = max(180, canvas.height)
        let bg = DashColor(rgb: 0x080D16)
        let panel = DashColor(rgb: 0x151F2E)
        let muted = DashColor(rgb: 0x9AA9BC)
        let white = DashColor(rgb: 0xF5F8FC)
        var commands: [DashDrawCommand] = []
        var hits: [DashHitRegion] = []
        func text(_ value: String, _ rect: DashRect, _ size: Double, _ color: DashColor, _ weight: DashFontWeight = .medium, _ align: DashTextAlignment = .left) {
            commands.append(.text(value, rect, DashTextStyle(font: DashFont(size: size, weight: weight), color: color, alignment: align)))
        }
        commands.append(.fill(.rect(DashRect(x: 0, y: 0, width: w, height: h)), bg, .nonZero))
        text(page.title, DashRect(x: 30, y: 18, width: w - 60, height: 30), 18, muted, .bold)
        let cards = [
            ("NAVEGAÇÃO", "MAPA", DashColor(rgb: 0x2785F5)),
            ("MÚSICA", nowPlaying?.title ?? "Apple Music", DashColor(rgb: 0xD94B83)),
            ("MOTA", "DADOS DA VIAGEM", DashColor(rgb: 0x16A58A))
        ]
        let gap = 18.0, left = 30.0, top = 72.0
        let cardW = (w - left * 2 - gap * 2) / 3
        for (i, card) in cards.enumerated() {
            let r = DashRect(x: left + Double(i) * (cardW + gap), y: top, width: cardW, height: h - top - 42)
            commands.append(.fill(.roundedRect(r, topLeft: 18, topRight: 18, bottomRight: 18, bottomLeft: 18), panel, .nonZero))
            let dot = DashRect(x: r.x + 18, y: r.y + 18, width: 12, height: 12)
            commands.append(.fill(.roundedRect(dot, topLeft: 6, topRight: 6, bottomRight: 6, bottomLeft: 6), card.2, .nonZero))
            text(card.0, DashRect(x: r.x + 18, y: r.y + 48, width: r.width - 36, height: 28), 18, white, .bold)
            text(card.1, DashRect(x: r.x + 18, y: r.y + 82, width: r.width - 36, height: 42), 13, muted)
            hits.append(DashHitRegion(id: "smartride.\(i)", rect: r))
        }
        if page == .music, let playing = nowPlaying {
            text(playing.artist, DashRect(x: 30, y: h - 34, width: w - 60, height: 22), 13, muted)
        } else {
            text("← → MUDAR SECÇÃO     ENTER CONFIRMAR     HOME INÍCIO",
                 DashRect(x: 30, y: h - 30, width: w - 60, height: 20), 11, muted)
        }
        return DashDisplayList(size: canvas, background: bg, commands: commands, hitRegions: hits)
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
