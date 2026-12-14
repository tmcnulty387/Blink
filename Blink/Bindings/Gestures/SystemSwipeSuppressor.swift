//
//  SystemSwipeSuppressor.swift
//  Blink
//
//  Created by Ben on 4/12/26.
//

import CoreGraphics

private let kDockControlEventType = CGEventType(rawValue: 30)!
private let kDockSwipeHIDType: Int64 = 23
private let kHorizontalGestureMotion: Int64 = 1

private let kGesturePhaseBegan: Int64 = 1
private let kGesturePhaseEnded: Int64 = 4
private let kGesturePhaseCancelled: Int64 = 8

final class SystemSwipeSuppressor {
    private var eventTap: EventTap?
    private var suppressingNativeSwipe = false
    private var bypassingNativeSwipe = false

    /// Return true to let the current native swipe reach macOS unchanged.
    var shouldBypassSwipeSuppression: (() -> Bool)?

    func startMonitoring() {
        guard eventTap == nil else { return }

        let tap = EventTap(
            label: "SystemSwipeSuppressor",
            options: .defaultTap,
            location: .sessionEventTap,
            place: .headInsertEventTap,
            types: [.gesture, kDockControlEventType],
            callback: { [weak self] proxy, type, cgEvent in
                guard let self else { return cgEvent }

                switch type {
                case .tapDisabledByTimeout, .tapDisabledByUserInput:
                    self.suppressingNativeSwipe = false
                    self.bypassingNativeSwipe = false
                    proxy.enable()
                    return cgEvent

                case .gesture:
                    return self.handleGestureEvent(cgEvent)

                default:
                    if type == kDockControlEventType {
                        return self.handleDockControlEvent(cgEvent)
                    }
                    return cgEvent
                }
            }
        )

        tap.enable()
        eventTap = tap
    }

    func stopMonitoring() {
        eventTap?.disable()
        eventTap = nil
        suppressingNativeSwipe = false
        bypassingNativeSwipe = false
    }

    private func handleGestureEvent(_ event: CGEvent) -> CGEvent? {
        guard !isSyntheticOrAppPosted(event) else {
            return event
        }

        if bypassingNativeSwipe {
            return event
        }

        return suppressingNativeSwipe ? nil : event
    }

    private func handleDockControlEvent(_ event: CGEvent) -> CGEvent? {
        guard !isSyntheticOrAppPosted(event) else {
            return event
        }

        guard isHorizontalDockSwipe(event) else {
            return event
        }

        let phase = event.getIntegerValueField(GestureField.phase)

        switch phase {
        case kGesturePhaseBegan:
            let shouldBypass = shouldBypassSwipeSuppression?() ?? false
            bypassingNativeSwipe = shouldBypass
            suppressingNativeSwipe = !shouldBypass
            return shouldBypass ? event : nil

        case kGesturePhaseEnded, kGesturePhaseCancelled:
            let isBypassing = bypassingNativeSwipe
            let wasSuppressing = suppressingNativeSwipe
            bypassingNativeSwipe = false
            suppressingNativeSwipe = false
            if #available(macOS 27.0, *), wasSuppressing, phase == kGesturePhaseEnded {
                // Dock needs the native end phase to close its gesture state.
                event.setDoubleValueField(GestureField.swipeProgress, value: 0)
                event.setDoubleValueField(GestureField.velocityX, value: 0)
                event.setDoubleValueField(GestureField.velocityY, value: 0)
                return event
            }
            return isBypassing ? event : nil

        default:
            if bypassingNativeSwipe {
                return event
            }
            return suppressingNativeSwipe ? nil : event
        }
    }

    private func isHorizontalDockSwipe(_ event: CGEvent) -> Bool {
        guard event.getIntegerValueField(GestureField.hidType) == kDockSwipeHIDType else {
            return false
        }

        return event.getIntegerValueField(GestureField.swipeMotion) == kHorizontalGestureMotion
    }

    private func isSyntheticOrAppPosted(_ event: CGEvent) -> Bool {
        if event.getIntegerValueField(kSyntheticMarkerField) == kSyntheticMarkerValue {
            return true
        }
        let sourcePID = event.getIntegerValueField(.eventSourceUnixProcessID)
        return sourcePID != 0
    }
}
