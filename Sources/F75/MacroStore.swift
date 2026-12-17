import AppKit
import Carbon

/// Registers only the configured combinations. No global event monitor or event tap.
private final class MacroHotKeys {
    private var handler: EventHandlerRef?
    private var registered: [EventHotKeyRef] = []
    private var actions: [UInt32: UUID] = [:]
    private var serial: UInt32 = 0
    private static let signature: OSType = 0x4637354D // F75M
    var onRelease: ((UUID) -> Void)?

    private func install() -> Bool {
        if handler != nil { return true }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        return InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var hotkey = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &hotkey)
            let owner = Unmanaged<MacroHotKeys>.fromOpaque(context).takeUnretainedValue()
            guard status == noErr, hotkey.signature == MacroHotKeys.signature, let id = owner.actions[hotkey.id]
            else { return OSStatus(eventNotHandledErr) }
            owner.onRelease?(id)
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr
    }

    func register(_ macro: TextMacro) -> Bool {
        let trigger = macro.trigger
        guard trigger.valid, let code = MacroShortcut.codes[trigger.key], install() else { return false }
        serial &+= 1
        var reference: EventHotKeyRef?
        let id = EventHotKeyID(signature: Self.signature, id: serial)
        guard RegisterEventHotKey(UInt32(code), trigger.flags, id, GetApplicationEventTarget(), 0, &reference) == noErr,
              let reference else { return false }
        registered.append(reference)
        actions[serial] = macro.id
        return true
    }

    func clear() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered.removeAll()
        actions.removeAll()
    }

    deinit {
        clear()
        if let handler { RemoveEventHandler(handler) }
    }
}

enum MacroTyping {
    /// Keep event payloads small and never split a UTF-16 surrogate pair.
    static func chunks(_ text: String) -> [[UniChar]] {
        var result: [[UniChar]] = []
        var units: [UniChar] = []
        for scalar in text.unicodeScalars {
            if units.count + scalar.utf16.count > 20 {
                result.append(units)
                units.removeAll(keepingCapacity: true)
            }
            units.append(contentsOf: scalar.utf16)
        }
        if !units.isEmpty { result.append(units) }
        return result
    }

    @MainActor
    static func insert(_ macro: TextMacro, into pid: pid_t) async {
        guard let source = CGEventSource(stateID: .privateState) else { return }
        func post(_ key: Int, text: [UniChar]? = nil) -> Bool {
            guard !Task.isCancelled, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  !IsSecureEventInputEnabled(),
                  let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: true),
                  let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(key), keyDown: false)
            else { return false }
            for event in [down, up] {
                event.flags = []
                if let text { event.keyboardSetUnicodeString(stringLength: text.count, unicodeString: text) }
                event.postToPid(pid)
            }
            return true
        }
        // Pace long snippets and stop if the shortcut is disabled or the destination changes.
        for chunk in chunks(macro.expanded()) {
            guard post(kVK_ANSI_A, text: chunk) else { return }
            try? await Task.sleep(nanoseconds: 4_000_000)
        }
        if macro.pressEnter { _ = post(kVK_Return) }
    }
}

final class MacroStore: ObservableObject {
    @Published var items: [TextMacro] {
        didSet {
            if let data = try? MacroFile(macros: items).json() { UserDefaults.standard.set(data, forKey: "macros") }
            if Self.bindings(items) != Self.bindings(oldValue) { refresh() }
        }
    }
    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "macroShortcuts")
            refresh()
        }
    }
    @Published private(set) var needsAccess = false
    @Published private(set) var conflicts = Set<UUID>()
    private let keys = MacroHotKeys()
    private var typing: Task<Void, Never>?

    init() {
        let data = UserDefaults.standard.data(forKey: "macros") ?? Data()
        items = (try? JSONDecoder().decode(MacroFile.self, from: data))?.macros ?? []
        enabled = UserDefaults.standard.bool(forKey: "macroShortcuts")
        keys.onRelease = { [weak self] id in self?.trigger(id) }
        refresh()
    }

    /// Keep typing edits from re-registering unchanged global shortcuts.
    static func bindings(_ items: [TextMacro]) -> [UUID: String] {
        var result: [UUID: String] = [:]
        for item in items where item.enabled && !item.text.isEmpty && !item.tooLong && item.trigger.valid {
            result[item.id] = item.trigger.string
        }
        return result
    }

    func requestAccess() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary),
           let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(settings)
        }
        refresh()
    }

    func refresh() {
        typing?.cancel()
        keys.clear()
        needsAccess = enabled && !AXIsProcessTrusted()
        conflicts = []
        guard enabled, !needsAccess else { return }
        let shortcuts = Self.bindings(items)
        let counts = Dictionary(grouping: shortcuts.values, by: { $0 })
        for item in items {
            guard let shortcut = shortcuts[item.id] else { continue }
            if counts[shortcut]?.count != 1 || !keys.register(item) { conflicts.insert(item.id) }
        }
    }

    private func trigger(_ id: UUID) {
        guard enabled, let macro = items.first(where: { $0.id == id }), macro.enabled else { return }
        guard AXIsProcessTrusted() else { refresh(); return }
        guard !IsSecureEventInputEnabled(), let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier else { return }
        typing?.cancel()
        typing = Task { await MacroTyping.insert(macro, into: pid) }
    }
}
