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
    private var bindings: [UInt32: (shortcut: GlobalHotKeyShortcut, ref: EventHotKeyRef)] = [:]
    var onStatus: ((String) -> Void)?
    var onToggleControlCenter: (() -> Void)?
    var onToggleFloating: (() -> Void)?
    var onJumpToAttention: (() -> Void)?

    init() {
        installHandlerIfNeeded()
    }

    deinit {
        for binding in bindings.values { UnregisterEventHotKey(binding.ref) }
        if let handler = eventHandlerRef { RemoveEventHandler(handler) }
    }

    func stop() {
        for binding in bindings.values { UnregisterEventHotKey(binding.ref) }
        bindings.removeAll()
    }

    func apply(_ config: HaloHotKeyConfig) {
        guard config.enabled else { stop(); onStatus?("快捷键已关闭"); return }
        update([1: config.toggleControlCenter, 2: config.toggleFloating, 3: config.jumpToAttention])
    }

    private func update(_ desired: [UInt32: GlobalHotKeyShortcut]) {
        var notes: [String] = []
        for id in desired.keys.sorted() where desired[id]?.enabled == false {
            if let old = bindings.removeValue(forKey: id) { UnregisterEventHotKey(old.ref) }
        }
        for id in desired.keys.sorted() {
            guard let key = desired[id], key.enabled else { continue }
            let old = bindings[id]
            if old?.shortcut == key { continue }
            if eventHandlerRef != nil, let ref = register(shortcut: key, id: id) {
                if let old { UnregisterEventHotKey(old.ref) }
                bindings[id] = (key, ref)
            } else {
                var message = "\(key.displayLabel) 注册失败"
                if let old { message += "，仍用 \(old.shortcut.displayLabel)" }
                var alternative = key
                alternative.modifiers ^= 0x1000
                if eventHandlerRef != nil, let probe = register(shortcut: alternative, id: 99) {
                    UnregisterEventHotKey(probe)
                    message += "，可试 " + (key.displayLabel.hasPrefix("⌃") ? String(key.displayLabel.dropFirst()) : "⌃" + key.displayLabel)
                }
                notes.append(message)
            }
        }
        let active = bindings.keys.sorted().compactMap { bindings[$0]?.shortcut.displayLabel }.joined(separator: "  ")
        onStatus?((notes + [active.isEmpty ? "未注册快捷键" : "已注册 " + active]).joined(separator: " · "))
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
            guard hotKeyID.signature == 0x484C444B else { return OSStatus(eventNotHandledErr) }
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
