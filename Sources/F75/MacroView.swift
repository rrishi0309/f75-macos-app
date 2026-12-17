import SwiftUI
import UniformTypeIdentifiers

struct MacroView: View {
    @ObservedObject var store: MacroStore
    @Environment(\.colorScheme) private var scheme
    @State private var selection: UUID?
    @State private var pendingRemoval: TextMacro?
    @State private var failure: String?

    private var accent: Color {
        scheme == .dark ? .mint : Color(red: 0.01, green: 0.48, blue: 0.40)
    }
    private var current: TextMacro? { store.items.first { $0.id == selection } ?? store.items.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Text macros").font(.system(size: 23, weight: .bold, design: .rounded))
                    Text("Type saved text in any app using a shortcut on your Mac.").foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Global shortcuts", isOn: $store.enabled).toggleStyle(.switch)
            }
            if store.needsAccess {
                HStack {
                    Label("Allow Accessibility so F75 can type your macros.", systemImage: "hand.raised")
                    Spacer()
                    Button("Allow access…") { store.requestAccess() }
                }
                .padding(12).background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
            }
            HStack(spacing: 0) {
                sidebar
                Divider()
                if let macro = current {
                    editor(binding(for: macro)).id(macro.id)
                } else {
                    welcome
                }
            }
            .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(.secondary.opacity(0.2)))
            HStack {
                Button { importFile() } label: { Label("Import…", systemImage: "square.and.arrow.down") }
                Menu("Export") {
                    Button("All macros as JSON…") { export(nil) }
                    if let current { Button("Selected text as TXT…") { export(current) }.disabled(current.text.isEmpty) }
                }.fixedSize().disabled(store.items.allSatisfy { $0.text.isEmpty })
                Spacer()
                Text("Saved on this Mac in plain text. Avoid storing passwords.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 24).padding(.vertical, 20)
        .tint(accent)
        .onAppear { store.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            if store.needsAccess { store.refresh() }
        }
        .alert("Delete macro?", isPresented: Binding(get: { pendingRemoval != nil }, set: {
            if !$0 { pendingRemoval = nil }
        }), presenting: pendingRemoval) { macro in
            Button("Delete", role: .destructive) { store.items.removeAll { $0.id == macro.id } }
            Button("Cancel", role: .cancel) {}
        } message: { macro in
            Text("“\(macro.name)” and its shortcut will be removed.")
        }
        .alert("Macro file error", isPresented: Binding(get: { failure != nil }, set: {
            if !$0 { failure = nil }
        })) { Button("OK") {} } message: { Text(failure ?? "") }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            HStack {
                Text("My macros").font(.headline)
                Text("\(store.items.count)").foregroundStyle(.secondary)
                Spacer()
                Button { add(TextMacro()) } label: { Image(systemName: "plus") }
                    .accessibilityLabel("Add macro").help("Add macro")
            }.padding(14)
            Divider()
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(store.items) { item in
                        let active = current?.id == item.id
                        Button {
                            selection = item.id
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: store.conflicts.contains(item.id) ? "exclamationmark.triangle" :
                                        (item.enabled ? "text.alignleft" : "pause.circle"))
                                    .foregroundStyle(active ? accent : .secondary)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(item.name.isEmpty ? "Untitled" : item.name).fontWeight(.medium)
                                    Text(item.trigger.valid ? item.trigger.display : "No shortcut")
                                        .font(.callout).foregroundStyle(.secondary)
                                }.lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .contentShape(Rectangle())
                            .background(active ? accent.opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(active ? .isSelected : [])
                    }
                }.padding(8)
            }
        }
        .frame(width: 194)
        .background(Color.secondary.opacity(0.045))
    }

    private var welcome: some View {
        VStack(spacing: 14) {
            Image(systemName: "text.cursor").font(.system(size: 40)).foregroundStyle(accent)
            Text("Create your first macro").font(.title2.bold())
            Text("Start with a signature, a quick reply or today’s date.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack {
                Button("New macro") { add(TextMacro()) }.buttonStyle(.borderedProminent)
                Button("Try a date template") {
                    add(TextMacro(name: "Date and time", shortcut: "Control+Alt+D", text: "{{date}} · {{time}}", enabled: false))
                }
            }
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func binding(for macro: TextMacro) -> Binding<TextMacro> {
        Binding(get: { store.items.first { $0.id == macro.id } ?? macro }, set: { updated in
            if let index = store.items.firstIndex(where: { $0.id == macro.id }) { store.items[index] = updated }
        })
    }

    private func editor(_ item: Binding<TextMacro>) -> some View {
        let macro = item.wrappedValue
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TextField("Macro name", text: item.name).font(.title3.weight(.semibold))
                Toggle("Enabled", isOn: item.enabled).toggleStyle(.switch).controlSize(.small)
                Button { pendingRemoval = macro } label: { Image(systemName: "trash") }
                    .buttonStyle(.borderless).foregroundStyle(.secondary)
                    .accessibilityLabel("Delete macro").help("Delete macro")
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("Shortcut").font(.headline)
                HStack(spacing: 6) {
                    ForEach(MacroShortcut.modifiers, id: \.self) { modifier in
                        let held = macro.trigger.held.contains(modifier)
                        Button {
                            var shortcut = item.wrappedValue.trigger
                            if held { shortcut.held.remove(modifier) } else { shortcut.held.insert(modifier) }
                            item.shortcut.wrappedValue = shortcut.string
                        } label: {
                            Text(MacroShortcut.symbols[modifier] ?? modifier).font(.body.weight(.semibold))
                                .frame(width: 36, height: 26)
                                .foregroundStyle(held ? accent : .secondary)
                                .background(held ? accent.opacity(0.14) : .secondary.opacity(0.1),
                                            in: RoundedRectangle(cornerRadius: 6))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(modifier == "Alt" ? "Option" : modifier)
                        .accessibilityAddTraits(held ? .isSelected : [])
                        .help(modifier == "Alt" ? "Option" : modifier)
                    }
                    Text("+").foregroundStyle(.secondary)
                    Picker("Key", selection: Binding(get: { macro.trigger.key }, set: { key in
                        var shortcut = item.wrappedValue.trigger
                        shortcut.key = key
                        item.shortcut.wrappedValue = shortcut.string
                    })) {
                        Text("Choose key").tag("")
                        ForEach(MacroShortcut.codes.keys.sorted(), id: \.self) { key in Text(key).tag(key) }
                    }.labelsHidden().frame(width: 120)
                }
                if macro.tooLong {
                    Text("Shorten this macro to 20,000 characters to use its shortcut.").font(.caption).foregroundStyle(.orange)
                } else if store.conflicts.contains(macro.id) {
                    Text("Shortcut already in use. Choose another combination.").font(.caption).foregroundStyle(.orange)
                } else if !macro.trigger.valid {
                    Text("Choose a key and include Control, Option or Command.").font(.caption).foregroundStyle(.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Text to type").font(.headline)
                    Spacer()
                    Button("+ Date") { item.text.wrappedValue += "{{date}}" }
                    Button("+ Time") { item.text.wrappedValue += "{{time}}" }
                }.controlSize(.small)
                TextEditor(text: item.text).font(.body)
                    .scrollContentBackground(.hidden).padding(6).frame(minHeight: 74)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(.secondary.opacity(0.25)))
                    .accessibilityLabel("Text to type")
            }
            HStack {
                Toggle("Press Return after typing", isOn: item.pressEnter)
                Spacer()
                Button("Copy result") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(macro.expanded(), forType: .string)
                }.disabled(macro.text.isEmpty)
            }
        }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func add(_ item: TextMacro) {
        store.items.append(item)
        selection = item.id
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json, .plainText]
        panel.message = "Import JSON or plain text. Review each new macro before enabling it."
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        do {
            var imported = [TextMacro]()
            for url in panel.urls {
                guard (try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) <= 2_000_000 else {
                    throw CocoaError(.fileReadTooLarge)
                }
                imported += try MacroFile.load(Data(contentsOf: url), filename: url.lastPathComponent)
            }
            store.items += imported
            selection = imported.first?.id
        } catch {
            failure = "No macros imported. Use valid macro JSON or nonempty UTF-8 text up to 2 MB per file."
        }
    }

    private func export(_ item: TextMacro?) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = item == nil ? [.json] : [.plainText]
        panel.nameFieldStringValue = item.map { "\($0.name).txt" } ?? "F75 macros.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try item.map { Data($0.text.utf8) } ?? MacroFile(macros: store.items).json()
            try data.write(to: url, options: .atomic)
        } catch { failure = error.localizedDescription }
    }
}
