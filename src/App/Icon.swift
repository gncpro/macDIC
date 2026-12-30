import AppKit

/// 메뉴 막대와 검색창에 쓰는 「책갈피 D」. 앱 아이콘(`design/icon.html`의 가)과 같은 모양을 작은 크기에 맞춰 단순하게 그린다.
/// 앱 아이콘의 남색은 어두운 막대에서 묻히므로 바탕과 책갈피 색을 더 밝고 선명하게 한다. 색이 있어 템플릿 그림으로 쓰지 않는다.
enum Icon {
    static let menuBar = draw(18), search = draw(24)

    /// 18포인트를 기준으로 그린 모양을 크기에 맞춰 늘린다.
    private static func draw(_ size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: true) { _ in
            NSGraphicsContext.current?.cgContext.scaleBy(x: size / 18, y: size / 18)
            fill(NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 18, height: 18), xRadius: 4, yRadius: 4), (0x3F7DE8, 0x1B48A6))
            fill(pages, (0xFFFFFF, 0xFFF3DC))
            fill(bookmark, (0xFF7347, 0xF93820))
            return true
        }
        image.accessibilityDescription = "macDIC"
        return image
    }

    /// 기둥인 책갈피. 아래쪽이 제비 꼬리처럼 갈라진다.
    private static var bookmark: NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 4, y: 3))
        path.line(to: NSPoint(x: 8, y: 3))
        path.line(to: NSPoint(x: 8, y: 15))
        path.line(to: NSPoint(x: 6, y: 13.25))
        path.line(to: NSPoint(x: 4, y: 15))
        path.close()
        return path
    }

    /// 둥근 쪽인 책장
    private static var pages: NSBezierPath {
        let path = NSBezierPath()
        for radius in [5.5, 2.75] {
            path.move(to: NSPoint(x: 8, y: 9 - radius))
            path.appendArc(withCenter: NSPoint(x: 9, y: 9), radius: radius, startAngle: -90, endAngle: 90)
            path.line(to: NSPoint(x: 8, y: 9 + radius))
            path.close()
        }
        path.windingRule = .evenOdd
        return path
    }

    /// 위에서 아래로 옅어지거나 짙어지는 색으로 채운다. 뒤집힌 좌표라 90도가 아래쪽이다.
    private static func fill(_ path: NSBezierPath, _ colors: (Int, Int)) {
        func color(_ hex: Int) -> NSColor { NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1) }
        NSGradient(starting: color(colors.0), ending: color(colors.1))?.draw(in: path, angle: 90)
    }
}
