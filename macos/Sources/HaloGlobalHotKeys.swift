import Carbon.HIToolbox
import Foundation

/// 官方 macOS Carbon 全局快捷键管理器（`RegisterEventHotKey`）。
/// 零额外权限（不需要输入监控或辅助功能权限），支持热更新与退出自动反注册。
@MainActor
final class HaloGlobalHotKeyManager {
    private static let signature: OSType = 0x484C444B // 'HLDK'
    private static let toggleControlCenterID: UInt32 = 1
    private static let toggleFloatingID: UInt32 = 2
    private static let jumpToAttentionID: UInt32 = 3

    private var eventHandlerRef: EventHandlerRef?
    private var controlCenterRef: EventHotKeyRef?
    private var floatingRef: EventHotKeyRef?
    private var attentionRef: EventHotKeyRef?

    var onToggleControlCenter: (() -> Void)?
    var onToggleFloating: (() -> Void)?
    var onJumpToAttention: (() -> Void)?

    init() {
        installHandlerIfNeeded()
    }

    deinit {
        if let ref = controlCenterRef { UnregisterEventHotKey(ref) }
        if let ref = floatingRef { UnregisterEventHotKey(ref) }
        if let ref = attentionRef { UnregisterEventHotKey(ref) }
        if let handler = eventHandlerRef { RemoveEventHandler(handler) }
    }

    func apply(_ config: HaloHotKeyConfig) {
        unregister(&controlCenterRef)
        unregister(&floatingRef)
        unregister(&attentionRef)

        guard config.enabled else { return }

        if config.toggleControlCenter.enabled {
            controlCenterRef = register(shortcut: config.toggleControlCenter, id: Self.toggleControlCenterID)
        }
        if config.toggleFloating.enabled {
            floatingRef = register(shortcut: config.toggleFloating, id: Self.toggleFloatingID)
        }
        if config.jumpToAttention.enabled {
            attentionRef = register(shortcut: config.jumpToAttention, id: Self.jumpToAttentionID)
        }
    }

    func stop() {
        unregister(&controlCenterRef)
        unregister(&floatingRef)
        unregister(&attentionRef)
    }

    private func installHandlerIfNeeded() {
        guard eventHandlerRef == nil else { return }
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr else { return status }
            let manager = Unmanaged<HaloGlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            let firedID = hotKeyID.id
            Task { @MainActor in
                manager.handleHotKey(id: firedID)
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventSpec, selfPtr, &eventHandlerRef)
    }

    private func register(shortcut: GlobalHotKeyShortcut, id: UInt32) -> EventHotKeyRef? {
        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        return status == noErr ? hotKeyRef : nil
    }

    private func unregister(_ ref: inout EventHotKeyRef?) {
        if let existing = ref {
            UnregisterEventHotKey(existing)
            ref = nil
        }
    }

    private func handleHotKey(id: UInt32) {
        switch id {
        case Self.toggleControlCenterID:
            onToggleControlCenter?()
        case Self.toggleFloatingID:
            onToggleFloating?()
        case Self.jumpToAttentionID:
            onJumpToAttention?()
        default:
            break
        }
    }
}
