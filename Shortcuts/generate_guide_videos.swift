#!/usr/bin/env swift
import AppKit
import AVFoundation
import CoreGraphics
import CoreMedia
import Foundation

// Generates clean, cinema-grade dark-canvas walkthrough videos (H.265/HEVC) featuring
// a single large centered iPhone closeup + crisp one-line step caption at the top.

enum VideoTopic: String {
    case autoReceive = "GuideAutoReceive"
    case zeroJumpCopy = "GuideZeroJumpCopy"

    var templateButtonTitle: String {
        switch self {
        case .autoReceive: "添加通知收码模板"
        case .zeroJumpCopy: "添加免跳转复制模板"
        }
    }

    var shortcutTitle: String {
        switch self {
        case .autoReceive: "验证码自动识别"
        case .zeroJumpCopy: "验证码复制"
        }
    }

    var shortcutSubtitle: String {
        switch self {
        case .autoReceive: "收到通知 → 自动识别验证码"
        case .zeroJumpCopy: "收到剪贴板请求 → 后台写入剪贴板"
        }
    }

    var stepCaptions: [String] {
        switch self {
        case .autoReceive:
            return [
                "① 点按添加，在分享菜单选「快捷指令」",
                "② 轻点「添加快捷指令」保存模板",
                "③ 打开「资料库 → 自动化」开启开关",
                "④ 回到页面点「测试」验证通过",
            ]
        case .zeroJumpCopy:
            return [
                "① 点按添加，在分享菜单选「快捷指令」",
                "② 轻点「添加快捷指令」保存模板",
                "③ 打开「资料库 → 自动化」开启开关",
                "④ 点按灵动岛「复制」，原地不跳转",
            ]
        }
    }
}

// MARK: - Math & Easing

func clamp01(_ x: Double) -> Double { max(0, min(1, x)) }
func easeOutCubic(_ x: Double) -> Double { let t = clamp01(x); return 1 - pow(1 - t, 3) }
func easeInOutCubic(_ x: Double) -> Double {
    let t = clamp01(x)
    return t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
}
func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat { a + (b - a) * CGFloat(t) }
func seg(_ localTime: Double, _ start: Double, _ end: Double) -> Double {
    guard end > start else { return localTime >= end ? 1 : 0 }
    return clamp01((localTime - start) / (end - start))
}

// MARK: - Dark Apple Studio Palette (harmonizes cleanly in both Light & Dark Mode)

struct Palette {
    static let canvasTop = NSColor(srgbRed: 0.085, green: 0.105, blue: 0.145, alpha: 1)
    static let canvasBottom = NSColor(srgbRed: 0.055, green: 0.065, blue: 0.090, alpha: 1)
    static let phoneOuter = NSColor(srgbRed: 0.16, green: 0.17, blue: 0.21, alpha: 1)
    static let phoneBezel = NSColor(srgbRed: 0.30, green: 0.32, blue: 0.38, alpha: 1)
    static let screenBg = NSColor(srgbRed: 0.03, green: 0.035, blue: 0.045, alpha: 1)
    static let cardBg = NSColor(srgbRed: 0.11, green: 0.115, blue: 0.135, alpha: 1)
    static let cardElevated = NSColor(srgbRed: 0.155, green: 0.165, blue: 0.195, alpha: 1)
    static let ink = NSColor(srgbRed: 0.96, green: 0.97, blue: 0.99, alpha: 1)
    static let secondary = NSColor(srgbRed: 0.58, green: 0.61, blue: 0.68, alpha: 1)
    static let accent = NSColor(srgbRed: 0.16, green: 0.56, blue: 1.00, alpha: 1)
    static let accentSoft = NSColor(srgbRed: 0.16, green: 0.56, blue: 1.00, alpha: 0.20)
    static let success = NSColor(srgbRed: 0.20, green: 0.80, blue: 0.42, alpha: 1)
    static let successSoft = NSColor(srgbRed: 0.20, green: 0.80, blue: 0.42, alpha: 0.18)
    static let red = NSColor(srgbRed: 1.0, green: 0.30, blue: 0.26, alpha: 1)
    static let hairline = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.09)
    static let islandDark = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: 1)
}

func fillRoundedRect(_ rect: CGRect, radius: CGFloat, color: NSColor) {
    color.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}

func strokeRoundedRect(_ rect: CGRect, radius: CGFloat, color: NSColor, lineWidth: CGFloat) {
    color.setStroke()
    let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
    path.lineWidth = lineWidth
    path.stroke()
}

func drawText(
    _ string: String,
    in rect: CGRect,
    size: CGFloat,
    weight: NSFont.Weight = .regular,
    color: NSColor = Palette.ink,
    alignment: NSTextAlignment = .left,
    monospacedDigits: Bool = false
) {
    let baseFont = monospacedDigits
        ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        : NSFont.systemFont(ofSize: size, weight: weight)
    let para = NSMutableParagraphStyle()
    para.alignment = alignment
    para.lineBreakMode = .byTruncatingTail
    let attrs: [NSAttributedString.Key: Any] = [
        .font: baseFont,
        .foregroundColor: color,
        .paragraphStyle: para,
    ]
    NSAttributedString(string: string, attributes: attrs).draw(in: rect)
}

func drawSymbol(
    _ name: String,
    center: CGPoint,
    pointSize: CGFloat,
    weight: NSFont.Weight = .semibold,
    color: NSColor,
    secondaryColor: NSColor? = nil
) {
    let colors = secondaryColor.map { [color, $0] } ?? [color]
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        .applying(.init(paletteColors: colors))
    guard let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config) else {
        return
    }
    let size = img.size
    let rect = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    img.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
}

func drawCodeDropIcon(in rect: CGRect) {
    let backRect = CGRect(x: rect.minX + rect.width * 0.08, y: rect.minY + rect.height * 0.08, width: rect.width * 0.78, height: rect.height * 0.56)
    fillRoundedRect(backRect, radius: rect.width * 0.16, color: NSColor(srgbRed: 0.22, green: 0.85, blue: 0.84, alpha: 1))
    let frontRect = CGRect(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.28, width: rect.width * 0.80, height: rect.height * 0.58)
    fillRoundedRect(frontRect, radius: rect.width * 0.16, color: Palette.accent)

    let dotR = rect.width * 0.065
    let cy = frontRect.midY
    for i in -1...1 {
        let cx = frontRect.midX + CGFloat(i) * (dotR * 3.1)
        NSColor.white.setFill()
        NSBezierPath(ovalIn: CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)).fill()
    }
}

func drawShortcutsIcon(in rect: CGRect) {
    let path = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.26, yRadius: rect.height * 0.26)
    let grad = NSGradient(
        starting: NSColor(srgbRed: 0.24, green: 0.26, blue: 0.62, alpha: 1),
        ending: NSColor(srgbRed: 0.14, green: 0.16, blue: 0.38, alpha: 1)
    )
    grad?.draw(in: path, angle: -45)
    drawSymbol("square.2.layers.3d.top.filled", center: CGPoint(x: rect.midX, y: rect.midY), pointSize: rect.width * 0.46, weight: .semibold, color: NSColor(srgbRed: 1.0, green: 0.48, blue: 0.58, alpha: 1))
}

func drawFingerTap(at point: CGPoint, tapProgress: Double, alpha: Double = 1.0) {
    guard alpha > 0.01 else { return }
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.saveGState()
    ctx.setAlpha(CGFloat(alpha))

    if tapProgress > 0 && tapProgress < 1 {
        let rippleR = lerp(12, 42, easeOutCubic(tapProgress))
        Palette.accent.withAlphaComponent(CGFloat((1 - tapProgress) * 0.6)).setStroke()
        let ring = NSBezierPath(ovalIn: CGRect(x: point.x - rippleR, y: point.y - rippleR, width: rippleR * 2, height: rippleR * 2))
        ring.lineWidth = 3.5
        ring.stroke()
    }

    let scale: CGFloat = (tapProgress > 0 && tapProgress < 0.45) ? 0.86 : 1.0
    let outerR: CGFloat = 18 * scale
    NSColor.white.withAlphaComponent(0.95).setFill()
    let outer = NSBezierPath(ovalIn: CGRect(x: point.x - outerR, y: point.y - outerR, width: outerR * 2, height: outerR * 2))
    outer.fill()
    Palette.accent.setStroke()
    outer.lineWidth = 3.5
    outer.stroke()

    let innerR: CGFloat = 6.5 * scale
    Palette.accent.setFill()
    NSBezierPath(ovalIn: CGRect(x: point.x - innerR, y: point.y - innerR, width: innerR * 2, height: innerR * 2)).fill()

    ctx.restoreGState()
}

// MARK: - Frame Composition (960 x 640, single focused centered iPhone closeup)

func renderFrame(topic: VideoTopic, time: Double, width: Int, height: Int) -> CGImage {
    let size = CGSize(width: width, height: height)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
    let cgCtx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: colorSpace, bitmapInfo: bitmapInfo)!
    cgCtx.translateBy(x: 0, y: size.height)
    cgCtx.scaleBy(x: 1, y: -1)

    let nsCtx = NSGraphicsContext(cgContext: cgCtx, flipped: true)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = nsCtx

    // Studio dark radial-tinted backdrop
    let bgGrad = NSGradient(starting: Palette.canvasTop, ending: Palette.canvasBottom)
    bgGrad?.draw(in: CGRect(origin: .zero, size: size), angle: 90)

    // Subtle top glow behind phone
    NSColor(srgbRed: 0.16, green: 0.56, blue: 1.0, alpha: 0.10).setFill()
    NSBezierPath(ovalIn: CGRect(x: size.width / 2 - 260, y: 50, width: 520, height: 340)).fill()

    let stepDuration = 3.0
    let stepIndex = min(3, max(0, Int(time / stepDuration)))
    let localT = time - Double(stepIndex) * stepDuration

    // Clean single-line caption pill at the top
    let enter = easeOutCubic(seg(localT, 0.0, 0.28))
    let captionText = topic.stepCaptions[stepIndex]
    let pillW: CGFloat = 560
    let pillRect = CGRect(x: (size.width - pillW) / 2, y: 26 + lerp(6, 0, enter), width: pillW, height: 48)
    cgCtx.saveGState()
    cgCtx.setAlpha(CGFloat(enter))
    fillRoundedRect(pillRect, radius: 24, color: NSColor.white.withAlphaComponent(0.08))
    strokeRoundedRect(pillRect, radius: 24, color: NSColor.white.withAlphaComponent(0.14), lineWidth: 1)
    drawText(captionText, in: CGRect(x: pillRect.minX + 16, y: pillRect.minY + 11, width: pillRect.width - 32, height: 28), size: 22, weight: .bold, color: Palette.ink, alignment: .center)
    cgCtx.restoreGState()

    // Large, crystal-clear centered iPhone closeup (extends slightly past bottom like Apple hero mockups)
    let phoneW: CGFloat = 460
    let phoneH: CGFloat = 600
    let phoneRect = CGRect(x: (size.width - phoneW) / 2, y: 94, width: phoneW, height: phoneH)
    drawPhoneCloseup(topic: topic, phoneRect: phoneRect, stepIndex: stepIndex, localT: localT)

    NSGraphicsContext.restoreGraphicsState()
    return cgCtx.makeImage()!
}

func drawPhoneCloseup(topic: VideoTopic, phoneRect: CGRect, stepIndex: Int, localT: Double) {
    let ctx = NSGraphicsContext.current!.cgContext

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 18), blur: 40, color: NSColor.black.withAlphaComponent(0.45).cgColor)
    fillRoundedRect(phoneRect, radius: 56, color: Palette.phoneOuter)
    ctx.restoreGState()
    strokeRoundedRect(phoneRect.insetBy(dx: 2, dy: 2), radius: 54, color: Palette.phoneBezel, lineWidth: 2.5)

    let screen = phoneRect.insetBy(dx: 13, dy: 13)
    ctx.saveGState()
    NSBezierPath(roundedRect: screen, xRadius: 44, yRadius: 44).addClip()
    fillRoundedRect(screen, radius: 44, color: Palette.screenBg)

    switch stepIndex {
    case 0:
        drawStep1ShareSheet(topic: topic, screen: screen, t: localT)
    case 1:
        drawStep2ImportConfirm(topic: topic, screen: screen, t: localT)
    case 2:
        drawStep3LibraryToAutomation(topic: topic, screen: screen, t: localT)
    default:
        drawStep4Verify(topic: topic, screen: screen, t: localT)
    }

    // Status bar + Dynamic Island always crisp on top (except step 4 expanded island)
    if stepIndex < 3 {
        drawText("9:41", in: CGRect(x: screen.minX + 28, y: screen.minY + 18, width: 64, height: 22), size: 17, weight: .semibold, color: Palette.ink, monospacedDigits: true)
        fillRoundedRect(CGRect(x: screen.midX - 58, y: screen.minY + 14, width: 116, height: 32), radius: 16, color: Palette.islandDark)
    }

    ctx.restoreGState()
}

// MARK: - Step 1: Tap Add -> Share Sheet -> Highlight & Tap Shortcuts

func drawStep1ShareSheet(topic: VideoTopic, screen: CGRect, t: Double) {
    // App background with Add Template button
    drawCodeDropIcon(in: CGRect(x: screen.minX + 28, y: screen.minY + 76, width: 52, height: 52))
    drawText(topic.shortcutTitle, in: CGRect(x: screen.minX + 94, y: screen.minY + 78, width: 310, height: 30), size: 22, weight: .bold)
    drawText("先添加模板，再打开自动化开关", in: CGRect(x: screen.minX + 94, y: screen.minY + 109, width: 310, height: 22), size: 15, color: Palette.secondary)

    let addBtn = CGRect(x: screen.minX + 28, y: screen.minY + 168, width: screen.width - 56, height: 60)
    fillRoundedRect(addBtn, radius: 30, color: Palette.accent)
    drawText("+  \(topic.templateButtonTitle)", in: CGRect(x: addBtn.minX, y: addBtn.minY + 17, width: addBtn.width, height: 26), size: 19, weight: .bold, color: .white, alignment: .center)

    // Share sheet slides up
    let sheetP = easeOutCubic(seg(t, 0.78, 1.25))
    if sheetP > 0.001 {
        NSColor.black.withAlphaComponent(CGFloat(0.45 * sheetP)).setFill()
        NSBezierPath(rect: screen).fill()

        let sheetH: CGFloat = 335
        let sheetY = lerp(screen.maxY, screen.minY + 215, sheetP)
        let sheet = CGRect(x: screen.minX, y: sheetY, width: screen.width, height: sheetH + 40)
        fillRoundedRect(sheet, radius: 34, color: Palette.cardBg)

        // File header
        let hdr = CGRect(x: sheet.minX + 22, y: sheet.minY + 22, width: sheet.width - 44, height: 70)
        fillRoundedRect(hdr, radius: 18, color: Palette.cardElevated)
        drawCodeDropIcon(in: CGRect(x: hdr.minX + 14, y: hdr.minY + 13, width: 44, height: 44))
        drawText("\(topic.shortcutTitle).shortcut", in: CGRect(x: hdr.minX + 70, y: hdr.minY + 14, width: hdr.width - 84, height: 24), size: 17, weight: .bold)
        drawText("快捷指令自动化模板", in: CGRect(x: hdr.minX + 70, y: hdr.minY + 40, width: 220, height: 18), size: 13.5, color: Palette.secondary)

        // App row: Shortcuts highlighted!
        let appY = sheet.minY + 118
        let scBox = CGRect(x: sheet.minX + 28, y: appY, width: 78, height: 78)
        let hl = easeOutCubic(seg(t, 1.35, 1.70))
        if hl > 0.01 {
            strokeRoundedRect(scBox.insetBy(dx: -7, dy: -7), radius: 24, color: Palette.accent.withAlphaComponent(CGFloat(hl)), lineWidth: 3.5)
        }
        drawShortcutsIcon(in: scBox)
        drawText("快捷指令", in: CGRect(x: scBox.minX - 10, y: scBox.maxY + 10, width: 98, height: 22), size: 15.5, weight: .bold, color: Palette.accent, alignment: .center)

        for i in 1...3 {
            let bx = sheet.minX + 28 + CGFloat(i) * 98
            fillRoundedRect(CGRect(x: bx, y: appY, width: 78, height: 78), radius: 20, color: Palette.cardElevated)
            fillRoundedRect(CGRect(x: bx + 12, y: appY + 92, width: 54, height: 11), radius: 5.5, color: Palette.cardElevated)
        }
    }

    let p1 = CGPoint(x: addBtn.midX, y: addBtn.midY)
    let p2 = CGPoint(x: screen.minX + 67, y: screen.minY + 215 + 118 + 39)
    if t < 1.15 {
        let m = easeOutCubic(seg(t, 0.06, 0.42))
        let pos = CGPoint(x: lerp(screen.maxX - 40, p1.x, m), y: lerp(screen.minY + 320, p1.y, m))
        drawFingerTap(at: pos, tapProgress: seg(t, 0.46, 0.90))
    } else {
        let m = easeInOutCubic(seg(t, 1.18, 1.75))
        let pos = CGPoint(x: lerp(p1.x, p2.x, m), y: lerp(p1.y, p2.y, m))
        drawFingerTap(at: pos, tapProgress: seg(t, 1.85, 2.40))
    }
}

// MARK: - Step 2: Shortcuts Import Sheet -> Tap "添加快捷指令"

func drawStep2ImportConfirm(topic: VideoTopic, screen: CGRect, t: Double) {
    let pop = easeOutCubic(seg(t, 0.0, 0.30))
    let card = CGRect(x: screen.minX + 18, y: lerp(screen.minY + 110, screen.minY + 74, pop), width: screen.width - 36, height: 425)
    fillRoundedRect(card, radius: 34, color: Palette.cardBg)
    strokeRoundedRect(card, radius: 34, color: Palette.hairline, lineWidth: 1)

    fillRoundedRect(CGRect(x: card.midX - 24, y: card.minY + 12, width: 48, height: 5), radius: 2.5, color: Palette.hairline)

    drawCodeDropIcon(in: CGRect(x: card.midX - 42, y: card.minY + 46, width: 84, height: 84))
    drawText(topic.shortcutTitle, in: CGRect(x: card.minX + 20, y: card.minY + 148, width: card.width - 40, height: 34), size: 26, weight: .bold, alignment: .center)
    drawText(topic.shortcutSubtitle, in: CGRect(x: card.minX + 20, y: card.minY + 188, width: card.width - 40, height: 26), size: 16, color: Palette.secondary, alignment: .center)

    let infoPill = CGRect(x: card.minX + 24, y: card.minY + 236, width: card.width - 48, height: 74)
    fillRoundedRect(infoPill, radius: 18, color: Palette.cardElevated)
    drawShortcutsIcon(in: CGRect(x: infoPill.minX + 16, y: infoPill.minY + 15, width: 44, height: 44))
    drawText("已内置自动化触发器", in: CGRect(x: infoPill.minX + 74, y: infoPill.minY + 16, width: infoPill.width - 88, height: 22), size: 16, weight: .semibold)
    drawText("保存后到「自动化」打开开关即可", in: CGRect(x: infoPill.minX + 74, y: infoPill.minY + 41, width: infoPill.width - 88, height: 18), size: 13.5, color: Palette.secondary)

    let confirmed = t > 1.68
    let btn = CGRect(x: card.minX + 24, y: card.minY + 334, width: card.width - 48, height: 60)
    fillRoundedRect(btn, radius: 30, color: confirmed ? Palette.success : Palette.accent)
    drawText(confirmed ? "✓  已添加到快捷指令" : "添加快捷指令", in: CGRect(x: btn.minX, y: btn.minY + 17, width: btn.width, height: 26), size: 19, weight: .bold, color: .white, alignment: .center)

    let m = easeOutCubic(seg(t, 0.35, 1.05))
    let finger = CGPoint(x: lerp(screen.maxX - 40, btn.midX, m), y: lerp(screen.minY + 260, btn.midY, m))
    drawFingerTap(at: finger, tapProgress: seg(t, 1.15, 1.72), alpha: 1.0 - seg(t, 2.0, 2.35))
}

// MARK: - Step 3: Authentic Dark iOS 27 Shortcuts (资料库 -> 自动化 -> 个人 -> 直接拨开关)

func drawStep3LibraryToAutomation(topic: VideoTopic, screen: CGRect, t: Double) {
    let pushP = easeInOutCubic(seg(t, 0.96, 1.32))

    // Screen A: 资料库
    if pushP < 0.99 {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.translateBy(x: -screen.width * 0.30 * CGFloat(pushP), y: 0)
        ctx.setAlpha(CGFloat(1.0 - pushP * 0.55))

        let editPill = CGRect(x: screen.maxX - 134, y: screen.minY + 62, width: 64, height: 34)
        fillRoundedRect(editPill, radius: 17, color: Palette.cardBg)
        drawText("编辑", in: CGRect(x: editPill.minX, y: editPill.minY + 7, width: editPill.width, height: 20), size: 15, weight: .medium, alignment: .center)
        let folderBtn = CGRect(x: screen.maxX - 60, y: screen.minY + 62, width: 38, height: 34)
        fillRoundedRect(folderBtn, radius: 17, color: Palette.cardBg)
        drawSymbol("folder.badge.plus", center: CGPoint(x: folderBtn.midX, y: folderBtn.midY), pointSize: 15, weight: .medium, color: Palette.ink)

        drawText("资料库", in: CGRect(x: screen.minX + 24, y: screen.minY + 108, width: 200, height: 40), size: 32, weight: .bold)

        let libCard = CGRect(x: screen.minX + 20, y: screen.minY + 162, width: screen.width - 40, height: 310)
        fillRoundedRect(libCard, radius: 24, color: Palette.cardBg)

        let items: [(symbol: String, title: String, count: String)] = [
            ("square.stack", "所有快捷指令", "37"),
            ("square.and.arrow.up", "共享表单", "5"),
            ("applewatch", "Apple Watch", "20"),
            ("square.grid.2x2", "快捷指令中心", ""),
            ("clock.arrow.trianglehead.2.counterclockwise.rotate.90", "自动化", "6"),
        ]

        let hl = easeOutCubic(seg(t, 0.56, 0.92))
        for (idx, item) in items.enumerated() {
            let ry = libCard.minY + CGFloat(idx) * 62
            let isAuto = idx == 4
            if isAuto && hl > 0.01 {
                let rowHL = CGRect(x: libCard.minX + 6, y: ry + 4, width: libCard.width - 12, height: 54)
                fillRoundedRect(rowHL, radius: 16, color: Palette.accentSoft)
                strokeRoundedRect(rowHL, radius: 16, color: Palette.accent.withAlphaComponent(CGFloat(hl)), lineWidth: 2)
            }
            drawSymbol(item.symbol, center: CGPoint(x: libCard.minX + 34, y: ry + 31), pointSize: 20, weight: .medium, color: Palette.accent)
            drawText(item.title, in: CGRect(x: libCard.minX + 64, y: ry + 19, width: 200, height: 26), size: 19, weight: isAuto ? .bold : .regular, color: isAuto ? Palette.accent : Palette.ink)
            if !item.count.isEmpty {
                drawText(item.count, in: CGRect(x: libCard.maxX - 78, y: ry + 20, width: 38, height: 24), size: 17, color: Palette.secondary, alignment: .right, monospacedDigits: true)
            }
            drawSymbol("chevron.right", center: CGPoint(x: libCard.maxX - 24, y: ry + 31), pointSize: 13, weight: .semibold, color: Palette.secondary.withAlphaComponent(0.6))

            if idx < items.count - 1 {
                fillRoundedRect(CGRect(x: libCard.minX + 64, y: ry + 61.5, width: libCard.width - 64, height: 1), radius: 0, color: Palette.hairline)
            }
        }

        let target = CGPoint(x: libCard.midX + 20, y: libCard.minY + 4 * 62 + 31)
        let m = easeOutCubic(seg(t, 0.12, 0.52))
        let finger = CGPoint(x: lerp(screen.midX, target.x, m), y: lerp(screen.minY + 520, target.y, m))
        drawFingerTap(at: finger, tapProgress: seg(t, 0.56, 0.94), alpha: 1.0 - pushP)

        ctx.restoreGState()
    }

    // Screen B: 自动化 -> 个人 (exact match to user's dark-mode iOS 27 screenshot!)
    if pushP > 0.01 {
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.saveGState()
        ctx.translateBy(x: screen.width * CGFloat(1.0 - pushP), y: 0)

        fillRoundedRect(screen, radius: 0, color: Palette.screenBg)

        let backBtn = CGRect(x: screen.minX + 20, y: screen.minY + 62, width: 38, height: 38)
        fillRoundedRect(backBtn, radius: 19, color: Palette.cardBg)
        drawSymbol("chevron.left", center: CGPoint(x: backBtn.midX - 1, y: backBtn.midY), pointSize: 16, weight: .semibold, color: Palette.ink)

        drawText("自动化", in: CGRect(x: screen.minX + 24, y: screen.minY + 112, width: 200, height: 40), size: 32, weight: .bold)
        drawText("个人", in: CGRect(x: screen.minX + 28, y: screen.minY + 162, width: 100, height: 24), size: 18, weight: .bold, color: Palette.ink)

        let rows: [(title: String, subtitle: String, toggleAt: Double)] = topic == .autoReceive
            ? [
                ("我收到 CodeDrop 的通知时", "验证码自动识别", 1.56),
                ("我收到信息的通知时", "验证码自动识别", 2.12),
            ]
            : [
                ("我收到 CodeDrop 的通知时", "验证码复制", 1.70),
            ]

        let rowH: CGFloat = 118
        let card = CGRect(x: screen.minX + 20, y: screen.minY + 196, width: screen.width - 40, height: CGFloat(rows.count) * rowH + 16)
        fillRoundedRect(card, radius: 26, color: Palette.cardBg)

        var centers: [CGPoint] = []
        for (idx, row) in rows.enumerated() {
            let ry = card.minY + 8 + CGFloat(idx) * rowH
            let toggleP = easeOutCubic(seg(t, row.toggleAt, row.toggleAt + 0.25))
            let isOn = toggleP > 0.5

            // Red bell -> Blue shortcut icon
            drawSymbol("bell.fill", center: CGPoint(x: card.minX + 34, y: ry + 26), pointSize: 20, weight: .semibold, color: Palette.red)
            drawSymbol("arrow.right", center: CGPoint(x: card.minX + 60, y: ry + 26), pointSize: 14, weight: .semibold, color: Palette.secondary)
            let blueBadge = CGRect(x: card.minX + 76, y: ry + 12, width: 28, height: 28)
            fillRoundedRect(blueBadge, radius: 7.5, color: Palette.accent)
            drawSymbol("square.2.layers.3d.top.filled", center: CGPoint(x: blueBadge.midX, y: blueBadge.midY), pointSize: 14, weight: .semibold, color: .white)

            drawText(row.title, in: CGRect(x: card.minX + 22, y: ry + 50, width: 260, height: 24), size: 17.5, weight: .semibold)
            drawText(row.subtitle, in: CGRect(x: card.minX + 22, y: ry + 78, width: 220, height: 20), size: 14.5, color: Palette.secondary)

            // Large iOS Toggle Switch
            let sw = CGRect(x: card.maxX - 84, y: ry + 42, width: 62, height: 36)
            centers.append(CGPoint(x: sw.midX, y: sw.midY))
            fillRoundedRect(sw, radius: 18, color: isOn ? Palette.success : NSColor.white.withAlphaComponent(0.18))
            let knobX = lerp(sw.minX + 3, sw.maxX - 33, toggleP)
            fillRoundedRect(CGRect(x: knobX, y: sw.minY + 3, width: 30, height: 30), radius: 15, color: .white)

            if idx < rows.count - 1 {
                fillRoundedRect(CGRect(x: card.minX + 22, y: ry + rowH - 0.5, width: card.width - 44, height: 1), radius: 0, color: Palette.hairline)
            }
        }

        if topic == .autoReceive, centers.count == 2 {
            let p1 = centers[0]
            let p2 = centers[1]
            if t < 1.88 {
                let m = easeOutCubic(seg(t, 1.28, 1.52))
                drawFingerTap(at: CGPoint(x: lerp(screen.midX, p1.x, m), y: lerp(screen.minY + 460, p1.y, m)), tapProgress: seg(t, 1.52, 1.82), alpha: pushP)
            } else {
                let m = easeInOutCubic(seg(t, 1.88, 2.08))
                drawFingerTap(at: CGPoint(x: lerp(p1.x, p2.x, m), y: lerp(p1.y, p2.y, m)), tapProgress: seg(t, 2.08, 2.40), alpha: 1.0 - seg(t, 2.48, 2.75))
            }
        } else if let p1 = centers.first {
            let m = easeOutCubic(seg(t, 1.32, 1.64))
            drawFingerTap(at: CGPoint(x: lerp(screen.midX, p1.x, m), y: lerp(screen.minY + 420, p1.y, m)), tapProgress: seg(t, 1.65, 2.02), alpha: pushP * (1.0 - seg(t, 2.25, 2.60)))
        }

        ctx.restoreGState()
    }
}

// MARK: - Step 4: Live Verification Result

func drawStep4Verify(topic: VideoTopic, screen: CGRect, t: Double) {
    if topic == .autoReceive {
        let islandP = easeOutCubic(seg(t, 1.10, 1.55))
        let islandW = lerp(116, screen.width - 36, islandP)
        let islandH = lerp(32, 124, islandP)
        let island = CGRect(x: screen.midX - islandW / 2, y: screen.minY + 14, width: islandW, height: islandH)
        fillRoundedRect(island, radius: lerp(16, 36, islandP), color: Palette.islandDark)
        strokeRoundedRect(island, radius: lerp(16, 36, islandP), color: NSColor.white.withAlphaComponent(0.14), lineWidth: 1)

        if islandP > 0.65 {
            let a = CGFloat((islandP - 0.65) / 0.35)
            NSGraphicsContext.current!.cgContext.saveGState()
            NSGraphicsContext.current!.cgContext.setAlpha(a)
            drawCodeDropIcon(in: CGRect(x: island.minX + 20, y: island.minY + 16, width: 28, height: 28))
            drawText("CodeDrop 测试", in: CGRect(x: island.minX + 22, y: island.minY + 54, width: 180, height: 20), size: 15, weight: .medium, color: Palette.secondary)
            drawText("482 916", in: CGRect(x: island.minX + 22, y: island.minY + 76, width: 190, height: 36), size: 30, weight: .bold, color: .white, monospacedDigits: true)
            let copyBtn = CGRect(x: island.maxX - 102, y: island.minY + 66, width: 82, height: 40)
            fillRoundedRect(copyBtn, radius: 20, color: Palette.accent)
            drawText("复制", in: CGRect(x: copyBtn.minX, y: copyBtn.minY + 10, width: copyBtn.width, height: 22), size: 16, weight: .bold, color: .white, alignment: .center)
            NSGraphicsContext.current!.cgContext.restoreGState()
        }

        let card = CGRect(x: screen.minX + 20, y: screen.minY + 178, width: screen.width - 40, height: 174)
        fillRoundedRect(card, radius: 26, color: Palette.cardBg)
        drawText("测试识别验证码", in: CGRect(x: card.minX + 22, y: card.minY + 24, width: 220, height: 26), size: 19, weight: .bold)
        drawText("弹出模拟通知并检验识别", in: CGRect(x: card.minX + 22, y: card.minY + 52, width: 240, height: 20), size: 14.5, color: Palette.secondary)

        let testBtn = CGRect(x: card.maxX - 96, y: card.minY + 26, width: 74, height: 38)
        fillRoundedRect(testBtn, radius: 19, color: Palette.accentSoft)
        drawText("测试", in: CGRect(x: testBtn.minX, y: testBtn.minY + 9, width: testBtn.width, height: 22), size: 16, weight: .bold, color: Palette.accent, alignment: .center)

        if t > 1.65 {
            let ok = CGRect(x: card.minX + 20, y: card.minY + 98, width: card.width - 40, height: 54)
            fillRoundedRect(ok, radius: 16, color: Palette.successSoft)
            drawText("✓  测试通过：已识别 482916", in: CGRect(x: ok.minX + 16, y: ok.minY + 16, width: ok.width - 32, height: 24), size: 16.5, weight: .bold, color: Palette.success)
        }

        let unlocked = t > 1.80
        let nextBtn = CGRect(x: screen.minX + 20, y: card.maxY + 22, width: screen.width - 40, height: 58)
        fillRoundedRect(nextBtn, radius: 29, color: unlocked ? Palette.accent : Palette.cardElevated)
        drawText(unlocked ? "下一步  →" : "完成上方测试后继续", in: CGRect(x: nextBtn.minX, y: nextBtn.minY + 17, width: nextBtn.width, height: 24), size: 18, weight: .bold, color: unlocked ? .white : Palette.secondary, alignment: .center)

        let m = easeOutCubic(seg(t, 0.10, 0.48))
        drawFingerTap(at: CGPoint(x: lerp(screen.midX, testBtn.midX, m), y: lerp(screen.minY + 380, testBtn.midY, m)), tapProgress: seg(t, 0.52, 0.98), alpha: 1.0 - seg(t, 1.25, 1.60))
    } else {
        let island = CGRect(x: screen.minX + 18, y: screen.minY + 14, width: screen.width - 36, height: 126)
        fillRoundedRect(island, radius: 36, color: Palette.islandDark)
        strokeRoundedRect(island, radius: 36, color: NSColor.white.withAlphaComponent(0.14), lineWidth: 1)
        drawCodeDropIcon(in: CGRect(x: island.minX + 20, y: island.minY + 16, width: 28, height: 28))
        drawText("CodeDrop 测试", in: CGRect(x: island.minX + 22, y: island.minY + 54, width: 180, height: 20), size: 15, weight: .medium, color: Palette.secondary)

        let copied = t > 1.30
        if copied {
            drawText("已原地复制验证码", in: CGRect(x: island.minX + 22, y: island.minY + 80, width: 220, height: 28), size: 22, weight: .bold, color: Palette.success)
            drawSymbol("checkmark.circle.fill", center: CGPoint(x: island.maxX - 44, y: island.minY + 84), pointSize: 32, weight: .semibold, color: .white, secondaryColor: Palette.success)
        } else {
            drawText("482 916", in: CGRect(x: island.minX + 22, y: island.minY + 76, width: 190, height: 36), size: 30, weight: .bold, color: .white, monospacedDigits: true)
            let copyBtn = CGRect(x: island.maxX - 102, y: island.minY + 66, width: 82, height: 40)
            fillRoundedRect(copyBtn, radius: 20, color: Palette.accent)
            drawText("复制", in: CGRect(x: copyBtn.minX, y: copyBtn.minY + 10, width: copyBtn.width, height: 22), size: 16, weight: .bold, color: .white, alignment: .center)
        }

        // Underlying page stays completely still (zero app switch!)
        let form = CGRect(x: screen.minX + 20, y: screen.minY + 180, width: screen.width - 40, height: 226)
        fillRoundedRect(form, radius: 26, color: Palette.cardBg)
        drawText("留在当前页面 · 零跳转", in: CGRect(x: form.minX + 22, y: form.minY + 24, width: form.width - 44, height: 26), size: 18, weight: .bold)

        let field = CGRect(x: form.minX + 22, y: form.minY + 68, width: form.width - 44, height: 58)
        fillRoundedRect(field, radius: 16, color: Palette.cardElevated)
        strokeRoundedRect(field, radius: 16, color: copied ? Palette.success : Palette.accent, lineWidth: 2)
        drawText(copied ? "482916" : "等待粘贴验证码…", in: CGRect(x: field.minX + 18, y: field.minY + 16, width: field.width - 36, height: 28), size: 22, weight: .bold, color: copied ? Palette.ink : Palette.secondary, monospacedDigits: true)

        if copied {
            let badge = CGRect(x: form.minX + 22, y: form.minY + 148, width: form.width - 44, height: 52)
            fillRoundedRect(badge, radius: 16, color: Palette.successSoft)
            drawText("✓  全程未唤醒 App，直接粘贴完成", in: CGRect(x: badge.minX, y: badge.minY + 15, width: badge.width, height: 22), size: 16, weight: .bold, color: Palette.success, alignment: .center)
        }

        let target = CGPoint(x: island.maxX - 61, y: island.minY + 86)
        let m = easeOutCubic(seg(t, 0.22, 0.80))
        drawFingerTap(at: CGPoint(x: lerp(screen.midX, target.x, m), y: lerp(screen.minY + 340, target.y, m)), tapProgress: seg(t, 0.86, 1.36), alpha: 1.0 - seg(t, 1.65, 2.0))
    }
}

// MARK: - Ultra-Compact H.265 (HEVC) Writer

func generateVideo(topic: VideoTopic, outputURL: URL) throws {
    let width = 960
    let height = 640
    let fps: Int32 = 24
    let durationSeconds = 12.0
    let totalFrames = Int(durationSeconds * Double(fps))

    if FileManager.default.fileExists(atPath: outputURL.path) {
        try FileManager.default.removeItem(at: outputURL)
    }

    let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
    let settings: [String: Any] = [
        AVVideoCodecKey: AVVideoCodecType.hevc,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [
            AVVideoQualityKey: 0.62,
            AVVideoMaxKeyFrameIntervalKey: 72,
            AVVideoAllowFrameReorderingKey: true,
        ],
    ]
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    input.expectsMediaDataInRealTime = false

    let attrs: [String: Any] = [
        kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
    ]
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
    writer.add(input)
    writer.startWriting()
    writer.startSession(atSourceTime: .zero)

    for frameIndex in 0..<totalFrames {
        while !input.isReadyForMoreMediaData {
            Thread.sleep(forTimeInterval: 0.002)
        }
        let t = Double(frameIndex) / Double(fps)
        let cgImage = renderFrame(topic: topic, time: t, width: width, height: height)

        var pixelBuffer: CVPixelBuffer?
        let status = CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pixelBuffer)
        guard status == kCVReturnSuccess, let pb = pixelBuffer else {
            throw NSError(domain: "GuideVideo", code: Int(status))
        }
        CVPixelBufferLockBaseAddress(pb, [])
        let data = CVPixelBufferGetBaseAddress(pb)!
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pb)
        let rgb = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let ctx = CGContext(data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: rgb, bitmapInfo: bitmapInfo)!
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        CVPixelBufferUnlockBaseAddress(pb, [])

        let pts = CMTime(value: CMTimeValue(frameIndex), timescale: fps)
        adaptor.append(pb, withPresentationTime: pts)
    }

    input.markAsFinished()
    let sem = DispatchSemaphore(value: 0)
    writer.finishWriting { sem.signal() }
    sem.wait()
    if let error = writer.error { throw error }
    print("Generated \(outputURL.lastPathComponent)")
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let outDir = root.appendingPathComponent("CodeDrop")
for topic in [VideoTopic.autoReceive, VideoTopic.zeroJumpCopy] {
    try generateVideo(topic: topic, outputURL: outDir.appendingPathComponent("\(topic.rawValue).mp4"))
}
