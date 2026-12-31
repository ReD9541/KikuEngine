import SwiftUI

/// Questions the music pages ask, and what the engine has to say.
public struct MusicAsks: ViewModifier { public init() {}
    @Bindable var ui = MusicUi.shared; @State private var name = ""
    private func on<V>(_ v: Binding<V?>) -> Binding<Bool> { Binding { v.wrappedValue != nil } set: { if !$0 { v.wrappedValue = nil } } }
    private var typed: String { name.trimmingCharacters(in: .whitespaces) }
    public func body(content: Content) -> some View { content
        .alert("New playlist", isPresented: on($ui.naming), presenting: ui.naming) { l in TextField("Name", text: $name); Button("Create") { let n = typed; ui.run("Made \(n)") { _ = try await Api.createPlaylist(n, l.map(\.id)); ui.version += 1 } }.disabled(typed.isEmpty); Button("Cancel", role: .cancel) {} } message: { l in Text(l.isEmpty ? "It starts empty." : "It starts with \(tally(l.count)).") }
        .alert("Rename playlist", isPresented: on($ui.renaming), presenting: ui.renaming) { p in TextField("Name", text: $name); Button("Rename") { let n = typed; ui.run("Renamed to \(n)") { try await Api.rename(p.id, n); ui.version += 1 } }.disabled(typed.isEmpty); Button("Cancel", role: .cancel) {} }
        .alert("Delete “\(ui.dropping?.name ?? "")”?", isPresented: on($ui.dropping), presenting: ui.dropping) { p in Button("Delete playlist", role: .destructive) { ui.run("Deleted \(p.name)") { try await Api.deletePlaylist(p.id); Store.shared.forget(p.id); Downloads.shared.forget(p.id); kit.gone(p); ui.version += 1 } }; Button("Cancel", role: .cancel) {} } message: { _ in Text("The songs stay in your library. The playlist can't be brought back.") }
        .sheet(item: $ui.credits) { s in VStack(alignment: .leading, spacing: 0) { HStack { VStack(alignment: .leading, spacing: 2) { Text("Credits").font(T.h1(24)); Text(s.name).font(T.text).foregroundStyle(T.sub) }; Spacer(); Pill(text: "Done") { ui.credits = nil }.keyboardShortcut(.defaultAction) }; CreditList(song: s) }.padding(24).frame(width: TOUCH ? nil : 440, height: TOUCH ? nil : 480).background(T.bg).foregroundStyle(T.ink) }
        .onChange(of: ui.naming == nil) { name = "" }.onChange(of: ui.renaming) { name = ui.renaming?.name ?? "" }
        .onChange(of: Playback.shared.error) { if let e = Playback.shared.error { ui.say(e); Playback.shared.error = nil } }.onChange(of: Connect.shared.error) { if let e = Connect.shared.error { ui.say(e); Connect.shared.error = nil } }.onChange(of: Downloads.shared.error) { if let e = Downloads.shared.error { ui.say(e); Downloads.shared.error = nil } } } }

/// The music settings, as sections of an app's own `Form`.
public struct MusicSettings: View { let down = Downloads.shared; @State private var sure = false; public init() {}
    private func note(_ t: String) -> some View { Text(t).font(T.data).foregroundStyle(T.sub) }
    @ViewBuilder private func row(_ o: Option) -> some View { switch o.kind {
        case .toggle(let on, let set): Toggle(o.name, isOn: Binding { on } set: { v in set(v) })
        case .pick(let at, let l, let set): Picker(o.name, selection: Binding { at } set: { v in set(v) }) { ForEach(l, id: \.0) { Text($0.1).tag($0.0) } } }
        if let t = o.about { note(t) } }
    public var body: some View { ForEach(options()) { g in Section(g.name) { ForEach(g.rows) { row($0) }; if let t = g.about { note(t) }
        if g.id == "downloads" { LabeledContent("On this \(DEVICE)", value: "\(tally(down.songs.count)), \(down.bytes.formatted(.byteCount(style: .file)))"); if !down.songs.isEmpty { Button("Remove all downloads…", role: .destructive) { sure = true }.confirmationDialog("Remove \(tally(down.songs.count)) from this \(DEVICE)?", isPresented: $sure) { Button("Remove", role: .destructive) { Store.shared.likedOffline = false; down.clear() } } message: { Text("They stay on your server.") } } }
    }.listRowBackground(T.card) } } }

/// The music bar and the open player. They sit in every page, because an opened page covers whatever lies over the stack.
public struct Listening: ViewModifier { let front: Bool; let ui = MusicUi.shared, deck = Deck.shared
    /// `front` is whether the page is the one you see.
    public init(front: Bool) { self.front = front }
    public func body(content: Content) -> some View { let open = front && ui.playerOpen
        content.safeAreaInset(edge: .bottom, spacing: 0) { if deck.current != nil, !open { MusicBar().transition(.move(edge: .bottom).combined(with: .opacity)) } }
            .overlay { if open { NowPage().transition(.move(edge: .bottom)) } }.navigationBarBackButtonHidden(open).animation(.snappy(duration: 0.35), value: open).animation(.snappy, value: deck.current == nil) } }
