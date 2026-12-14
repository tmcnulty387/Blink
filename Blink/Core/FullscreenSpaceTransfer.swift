import AppKit
import ApplicationServices

/// Move the Space itself using the same Spaces bar drag as a user.
@MainActor
enum FullscreenSpaceTransfer {
    static func run(
        source: CGRect, target: CGRect, index: Int, sourceCount: Int, targetCount: Int,
        canDrag: () -> Bool, didMove: () -> Bool
    ) async -> Bool {
        guard AXIsProcessTrusted(), !source.intersects(target),
            NSEvent.pressedMouseButtons == 0,
            let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return false }
        let root = AXUIElementCreateApplication(dock.processIdentifier)
        let wasOpen = missionControl(in: root) != nil
        if !wasOpen {
            let launcher = Process()
            launcher.executableURL = URL(fileURLWithPath: "/System/Applications/Mission Control.app/Contents/MacOS/Mission Control")
            do { try launcher.run() } catch { return false }
        }
        defer {
            if !wasOpen, missionControl(in: root) != nil {
                for down in [true, false] {
                    let escape = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)
                    escape?.flags = []
                    escape?.post(tap: .cghidEventTap)
                }
            }
        }
        for _ in 0..<25 {
            if missionControl(in: root) != nil { break }
            try? await Task.sleep(for: .milliseconds(80))
        }
        guard missionControl(in: root) != nil else { return false }
        // Hover to expand the source Spaces bar before reading thumbnail frames.
        mouse(.mouseMoved, at: CGPoint(x: source.midX, y: source.minY + 4))
        try? await Task.sleep(for: .milliseconds(450))
        guard let group = missionControl(in: root),
            let frames = thumbnails(in: group, on: source), frames.count == sourceCount,
            frames.indices.contains(index), frames[index].height > 20,
            canDrag(), NSEvent.pressedMouseButtons == 0
        else { return false }

        let start = CGPoint(x: frames[index].midX, y: frames[index].midY)
        var point = start
        mouse(.leftMouseDown, at: start)
        do {
            defer { mouse(.leftMouseUp, at: point) }
            try? await Task.sleep(for: .milliseconds(150))
            let hover = CGPoint(x: target.midX, y: target.minY + 5)
            for step in 1...16 {
                let t = CGFloat(step) / 16
                point = CGPoint(x: start.x + (hover.x - start.x) * t, y: start.y + (hover.y - start.y) * t)
                mouse(.leftMouseDragged, at: point)
                try? await Task.sleep(for: .milliseconds(16))
            }
            try? await Task.sleep(for: .milliseconds(400))
            guard let group = missionControl(in: root),
                let targets = thumbnails(in: group, on: target), targets.count == targetCount,
                let last = targets.last, last.height > 20
            else {
                point = start
                mouse(.leftMouseDragged, at: start)
                return false
            }
            // Aim at the trailing edge to insert after the last Space.
            point = CGPoint(x: last.maxX - 1, y: last.midY)
            mouse(.leftMouseDragged, at: point)
            try? await Task.sleep(for: .milliseconds(250))
        }
        for _ in 0..<25 {
            if didMove() { return true }
            try? await Task.sleep(for: .milliseconds(80))
        }
        return false
    }

    private static func attribute(_ key: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success else { return nil }
        return value
    }

    private static func children(_ element: AXUIElement) -> [AXUIElement] {
        attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
    }

    private static func child(_ identifier: String, of element: AXUIElement) -> AXUIElement? {
        children(element).first { attribute(kAXIdentifierAttribute, of: $0) as? String == identifier }
    }

    private static func missionControl(in dock: AXUIElement) -> AXUIElement? {
        child("mc", of: dock)
    }

    private static func thumbnails(in group: AXUIElement, on bounds: CGRect) -> [CGRect]? {
        for display in children(group) {
            guard let id = attribute("AXDisplayID", of: display) as? NSNumber,
                CGDisplayBounds(id.uint32Value) == bounds,
                let spaces = child("mc.spaces", of: display),
                let list = child("mc.spaces.list", of: spaces)
            else { continue }
            var frames = [CGRect]()
            for button in children(list) {
                guard let position = attribute(kAXPositionAttribute, of: button),
                    let size = attribute(kAXSizeAttribute, of: button),
                    CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID()
                else { return nil }
                var origin = CGPoint.zero
                var extent = CGSize.zero
                guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
                    AXValueGetValue(size as! AXValue, .cgSize, &extent)
                else { return nil }
                let frame = CGRect(origin: origin, size: extent)
                guard !frame.isEmpty, bounds.contains(frame) else { return nil }
                frames.append(frame)
            }
            return frames
        }
        return nil
    }

    private static func mouse(_ type: CGEventType, at point: CGPoint) {
        let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)
        event?.flags = []
        event?.post(tap: .cghidEventTap)
    }
}
