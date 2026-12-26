import AppKit
import MiniTrayCore

/// Draws tray segments into one monochrome template image, so macOS tints it like its own icons.
enum TrayRenderer {
    private static let spacing: CGFloat = 8
    private static let labelFont = NSFont.monospacedDigitSystemFont(ofSize: 8, weight: .bold)
    private static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .semibold)
    private static let inlineFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
    private static let symbolConfig = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
        .applying(NSImage.SymbolConfiguration(paletteColors: [.black]))
    private static let barWidth: CGFloat = 2
    private static let barGap: CGFloat = 1.5
    private static let meterWidth: CGFloat = 6
    private static let graphHeight: CGFloat = 16

    /// Rendered once into a bitmap: the menu bar redraws the item (and its copy on every display)
    /// many times, and a drawing-handler image would lay the text out again each time.
    static func image(for segments: [TraySegment], scale backingScale: CGFloat? = nil) -> NSImage {
        let height = NSStatusBar.system.thickness
        let widths = segments.map(width)
        let total = widths.reduce(0, +) + spacing * CGFloat(max(segments.count - 1, 0))
        let size = NSSize(width: ceil(max(total, 1)), height: height)
        let scale = max(backingScale ?? NSScreen.screens.map(\.backingScaleFactor).max() ?? 2, 1)
        let image = NSImage(size: size)
        image.isTemplate = true
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * scale)), pixelsHigh: Int(ceil(size.height * scale)),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return image }
        // The point size must be set before the context is made, or drawing comes out at 1/scale.
        bitmap.size = size
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return image }

        // Always draw the monochrome template mask in a fixed light appearance so SF Symbols and
        // text produce consistent solid alpha regardless of the current system theme.
        let maskAppearance = NSAppearance(named: .aqua) ?? NSAppearance.currentDrawing()
        maskAppearance.performAsCurrentDrawingAppearance {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            var x: CGFloat = 0
            for (segment, width) in zip(segments, widths) {
                draw(segment, in: NSRect(x: x, y: 0, width: width, height: height))
                x += width + spacing
            }
            NSGraphicsContext.restoreGraphicsState()
        }

        image.addRepresentation(bitmap)
        return image
    }

    // MARK: Measuring

    private static func width(_ segment: TraySegment) -> CGFloat {
        switch segment.style {
        case .stacked:
            return textWidth(segment)
        case .inline:
            return textWidth(segment)
        case .graph:
            let graph = graphWidth(segment)
            return segment.lines.isEmpty ? graph : textWidth(segment) + 3 + graph
        case .icon:
            return symbol(segment)?.size.width ?? 16
        }
    }

    /// Reserved lines are a small fixed set, so their widths are measured once (main thread only).
    private static var reservedWidths: [String: CGFloat] = [:]

    private static func textWidth(_ segment: TraySegment) -> CGFloat {
        let actual = segment.lines.enumerated().map { measure($0.element, font(segment, line: $0.offset)) }
        let reserved = segment.reservedLines.enumerated().map { line -> CGFloat in
            let font = font(segment, line: line.offset)
            let key = "\(font.pointSize)|\(line.element)"
            if let cached = reservedWidths[key] { return cached }
            let width = measure(line.element, font)
            reservedWidths[key] = width
            return width
        }
        return ceil((actual + reserved).max() ?? 0)
    }

    private static func measure(_ text: String, _ font: NSFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    private static func graphWidth(_ segment: TraySegment) -> CGFloat {
        let count = CGFloat(segment.graphValues.count)
        if segment.metric == .cpu {
            return max(count, 1) * barWidth + max(count - 1, 0) * barGap
        }
        return max(count, 1) * meterWidth + max(count - 1, 0) * 2
    }

    private static func font(_ segment: TraySegment, line: Int) -> NSFont {
        if segment.style == .inline { return inlineFont }
        // Labelled metrics put a small label above the value; network shows two values.
        return line == 0 && segment.metric != .network ? labelFont : valueFont
    }

    private static func symbol(_ segment: TraySegment) -> NSImage? {
        guard let name = segment.symbolName else { return nil }
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)
    }

    // MARK: Drawing

    private static func draw(_ segment: TraySegment, in rect: NSRect) {
        switch segment.style {
        case .stacked:
            drawStacked(segment, in: rect)
        case .inline:
            drawText(segment.lines.first ?? "", font: inlineFont, in: rect, centerY: rect.midY, alignRight: false)
        case .graph:
            var graphRect = rect
            if !segment.lines.isEmpty {
                let text = textWidth(segment)
                drawStacked(segment, in: NSRect(x: rect.minX, y: rect.minY, width: text, height: rect.height))
                graphRect = NSRect(x: rect.minX + text + 3, y: rect.minY, width: rect.width - text - 3, height: rect.height)
            }
            drawGraph(segment, in: graphRect)
        case .icon:
            guard let image = symbol(segment) else { return }
            let origin = NSPoint(x: rect.minX, y: rect.midY - image.size.height / 2)
            image.draw(in: NSRect(origin: origin, size: image.size))
        }
    }

    private static func drawStacked(_ segment: TraySegment, in rect: NSRect) {
        let alignRight = segment.metric == .network
        for (index, line) in segment.lines.prefix(2).enumerated() {
            let centerY = index == 0 ? rect.midY + 5 : rect.midY - 4.5
            drawText(line, font: font(segment, line: index), in: rect, centerY: centerY, alignRight: alignRight)
        }
    }

    private static func drawText(_ text: String, font: NSFont, in rect: NSRect, centerY: CGFloat, alignRight: Bool) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.black]
        let size = (text as NSString).size(withAttributes: attributes)
        let x = alignRight ? rect.maxX - size.width : rect.minX + (rect.width - size.width) / 2
        (text as NSString).draw(at: NSPoint(x: x, y: centerY - size.height / 2), withAttributes: attributes)
    }

    private static func drawGraph(_ segment: TraySegment, in rect: NSRect) {
        let bottom = rect.midY - graphHeight / 2
        if segment.metric == .cpu {
            for (index, value) in segment.graphValues.enumerated() {
                let x = rect.minX + CGFloat(index) * (barWidth + barGap)
                let h = max(1, CGFloat(min(max(value, 0), 1)) * graphHeight)
                NSColor.black.setFill()
                NSBezierPath(roundedRect: NSRect(x: x, y: bottom, width: barWidth, height: h), xRadius: 1, yRadius: 1).fill()
            }
            return
        }
        for (index, value) in segment.graphValues.enumerated() {
            let x = rect.minX + CGFloat(index) * (meterWidth + 2)
            let track = NSRect(x: x, y: bottom, width: meterWidth, height: graphHeight)
            NSColor.black.withAlphaComponent(0.3).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
            let fill = NSRect(x: x, y: bottom, width: meterWidth, height: CGFloat(min(max(value, 0), 1)) * graphHeight)
            NSColor.black.setFill()
            NSBezierPath(roundedRect: fill, xRadius: 2, yRadius: 2).fill()
        }
    }
}
