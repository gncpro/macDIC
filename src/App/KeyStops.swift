import AppKit
import SwiftUI

/// 창 안에서 Tab으로 오가는 자리. 순서는 화면마다 직접 정하며, 시스템의 "키보드 탐색" 설정이 꺼져 있어도 동작한다.
typealias StopFocus = FocusState<String?>.Binding

enum KeyStops {
    /// 지금 자리에서 by만큼 옮긴 자리. 끝에서는 처음으로 돌아가고, 지금 자리가 없어졌으면 처음부터 시작한다.
    static func next(_ order: [String], from now: String?, by: Int) -> String? {
        guard !order.isEmpty else { return nil }
        guard let i = now.flatMap(order.firstIndex(of:)) else { return by > 0 ? order.first : order.last }
        return order[((i + by) % order.count + order.count) % order.count]
    }
}

extension View {
    /// 단추, 켜고 끄기, 고르기를 Tab 자리로 만든다. ↩와 Space는 action, 화살표는 move를 실행한다.
    func stop(_ id: String, _ focus: StopFocus, ring: Bool = true, move: ((Int) -> Void)? = nil, action: @escaping () -> Void) -> some View {
        focusable(interactions: .edit).focused(focus, equals: id)
            .onKeyPress(keys: [.space, .return, KeyEquivalent("\u{3}")], phases: .down) { _ in action(); return .handled }
            .onKeyPress(keys: [.leftArrow, .upArrow, .rightArrow, .downArrow]) { key in
                guard let move else { return .ignored }
                move(key.key == .leftArrow || key.key == .upArrow ? -1 : 1)
                return .handled
            }
            .focusEffectDisabled().focusRing(ring && focus.wrappedValue == id).id(id)
    }

    /// 글을 입력하는 칸
    func textStop(_ id: String, _ focus: StopFocus) -> some View { focused(focus, equals: id).id(id) }

    func focusRing(_ on: Bool, radius: CGFloat = 7) -> some View {
        overlay { if on { RoundedRectangle(cornerRadius: radius).strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).padding(-4).allowsHitTesting(false) } }
    }
}

extension NSWindow {
    /// 조합 중인 한글을 그대로 확정한다. 확정한 것이 있으면 입력칸의 글 전체를 돌려준다.
    @discardableResult func finishComposing() -> String? {
        guard let editor = firstResponder as? NSTextView, editor.hasMarkedText() else { return nil }
        editor.unmarkText()
        editor.inputContext?.discardMarkedText()
        return editor.string
    }
}

/// Esc를 받고, Tab을 정해 둔 순서로 옮기는 창
class PanelWindow: NSWindow {
    var onTab: (Int) -> Void = { _ in }, onEscape: () -> Void = {}

    override func cancelOperation(_ sender: Any?) { onEscape() }

    /// 여러 줄 입력칸에서도 Tab이 글자로 들어가지 않게 창에서 먼저 받는다. 확인 창이 떠 있으면 그대로 둔다.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown, attachedSheet == nil else { super.sendEvent(event); return }
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        if event.keyCode == 48, flags.isEmpty || flags == .shift {
            finishComposing()
            onTab(flags.isEmpty ? 1 : -1)
        } else if event.keyCode == 116 || event.keyCode == 121, flags.isEmpty, scrollPage(event.keyCode == 121 ? 1 : -1) {
        } else { super.sendEvent(event) }
    }

    /// Page Up/Down으로 긴 내용을 넘긴다. 목록이나 여러 줄 입력칸에 있으면 그쪽에 맡긴다.
    @discardableResult func scrollPage(_ by: CGFloat) -> Bool {
        if firstResponder is NSTableView || (firstResponder as? NSTextView)?.isFieldEditor == false { return false }
        func all(_ v: NSView) -> [NSScrollView] { ((v as? NSScrollView).map { [$0] } ?? []) + v.subviews.flatMap(all) }
        let long = (contentView.map(all) ?? []).filter { !($0.documentView is NSTableView) && !($0.documentView is NSTextView) }
        guard let s = long.max(by: { $0.frame.height < $1.frame.height }), let doc = s.documentView else { return false }
        let clip = s.contentView, top = max(doc.frame.height - clip.bounds.height, 0), step = clip.bounds.height * 0.85 * (doc.isFlipped ? by : -by)
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: min(max(clip.bounds.minY + step, 0), top)))
        s.reflectScrolledClipView(clip)
        return true
    }
}
