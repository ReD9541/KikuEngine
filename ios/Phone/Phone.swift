#if os(iOS)
@_exported import KikuMusic
import SwiftUI

struct Page: Hashable { var kind = "Detail"; var item: Item? }
/// A full page laid over the tabs, such as the player or Edit playlist.
struct Over: Identifiable { let id = UUID(); let kind: String; var item: Item?; var songs: [Item] = [] }
struct Choice: Identifiable { let id: String; let on: Bool; let run: () -> Void }
/// The panel that slides up from the bottom. `list` is the playlist a song was opened from, `uid` its place in the queue.
struct Sheet: Identifiable { let id = UUID(); let kind: String; var item: Item?; var list: Item?; var uid: Int?; var title = ""; var options: [Choice] = [] }

/// Where you are in the app, plus the open panel and short messages.
@Observable @MainActor final class Ui: Shell {
    static let shared = Ui(); private let music = MusicUi.shared
    var tab = Prefs.shared.startTab; var paths: [String: [Page]] = [:]; var over: [Over] = []; var sheet: Sheet?; var note: String?; var top = 59.0; var foot = 0.0; var dock = 0.0; /// True when there's room for the iPad layout. An iPad sharing its screen with another app gets the phone's.
    var wide = PAD; @ObservationIgnored private var noted = 0
    /// The colours of the cover that is playing, and whether the player is scrolled to its second bar.
    var cast: CoverColours?; var scrolledPast = false
    /// The theme in those colours, for the player and the mini player. Only with the full-width cover on.
    var coverLook: Look? { Prefs.shared.fullArt && !wide ? cast.map(L.painted) : nil }
    /// Whether the status bar needs dark text over what is showing.
    var lightBars: Bool {
        guard let c = cast, coverLook != nil, over.contains(where: { $0.kind == "Player" }), let kind = over.last?.kind, ["Player", "Queue", "Lyrics"].contains(kind) else { return L.light }
        return kind == "Lyrics" ? false : scrolledPast ? c.light : c.topLight
    }
    /// Where the lyrics card is on the player, and a picture of the lyrics page to open out of it.
    @ObservationIgnored var slot = CGRect.zero; @ObservationIgnored var still: UIImage?
    /// How far down the front page has been pulled, and which one. It follows the finger, then goes back up, or closes from right there.
    var pull = 0.0; @ObservationIgnored var pulled: UUID?
    /// Goes up whenever playlists or likes change, so lists reload.
    var version: Int { get { music.version } set { music.version = newValue } }
    /// Set when a page couldn't reach the server, so it loads again once the server is back.
    @ObservationIgnored var missed = false
    var libKind = ""; var libSort = "Recents"
    var path: [Page] { get { paths[tab] ?? [] } set { paths[tab] = newValue } }
    /// Forgets everything that belonged to whoever was signed in.
    func reset() { paths = [:]; over = []; sheet = nil; music.forget(); missed = false; libKind = ""; tab = "Home" }
    func go(_ t: String) { close(); if tab == t { path = [] } else { tab = t } }
    func library(_ kind: String) { libKind = kind; tab = "Library"; path = [] }
    func close() { withAnimation(.snappy(duration: 0.3)) { over = [] } }
    func push(_ kind: String, _ item: Item? = nil) { close(); if path.last?.kind != kind || path.last?.item?.id != item?.id { path.append(Page(kind: kind, item: item)) } }
    func back() { if !over.isEmpty { withAnimation(.snappy(duration: 0.3)) { _ = over.removeLast() } } else if !path.isEmpty { path.removeLast() } }
    func cover(_ kind: String, _ item: Item? = nil, _ songs: [Item] = []) { withAnimation(.snappy(duration: 0.3)) { over.append(Over(kind: kind, item: item, songs: songs)) } }
    let name = "Kiku"
    /// A page the engine asks for.
    func go(_ i: Item) { push("Detail", i) }
    func open(_ i: Item) { music.open(i) }
    func openAlbum(_ i: Item) { music.openAlbum(i) }
    func openArtist(_ i: Item) { music.openArtist(i) }
    func show(_ i: Item, list: Item? = nil, uid: Int? = nil) { UIImpactFeedbackGenerator(style: .light).impactOccurred(); sheet = Sheet(kind: "Menu", item: i, list: list, uid: uid) }
    func say(_ s: String) { withAnimation { note = s }; noted += 1; let n = noted; UIAccessibility.post(notification: .announcement, argument: s); Task { try? await Task.sleep(for: .seconds(3)); if noted == n { withAnimation { note = nil } } } }
    // Likes and everything done on the server are the engine's, the same in every app.
    func run(_ done: String? = nil, _ f: @escaping @MainActor () async throws -> Void) { music.run(done, f) }
    func liked(_ i: Item) -> Bool { music.liked(i) }
    func like(_ i: Item) { music.like(i) }
    func surprise() { run { Deck.shared.play(try await Api.items("Audio", sort: "Random", limit: 100), from: "Surprise mix") } }
}

/// Watches the iPhone's own dark mode. The app sets its window's and the scene follows that, so this asks the screen.
private struct PhoneDark: UIViewRepresentable {
    final class Spy: UIView {
        override func didMoveToWindow() { guard let s = window?.windowScene else { return }; tell(s); s.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (s: UIWindowScene, _) in self.tell(s) } }
        private func tell(_ s: UIWindowScene) { let d = s.screen.traitCollection.userInterfaceStyle == .dark; DispatchQueue.main.async { if Prefs.shared.phoneDark != d { Prefs.shared.phoneDark = d } } }
    }
    func makeUIView(context: Context) -> Spy { let v = Spy(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Spy, context: Context) {}
}

/// The whole app for a phone or iPad: signing in, the pages and the player.
public struct PhoneMusic: View { @Environment(\.scenePhase) private var phase
    public init() {}
    /// Call it at launch, after `Engine` has been filled in.
    public static func start() { MusicUi.shell = Ui.shared; Engine.changed = { Ui.shared.version += 1 }; Engine.missed = { Ui.shared.missed = true }; Net.shared.start(); Connect.shared.start(); Playback.shared.tallArt = Prefs.shared.fullArt && !PAD }
    public var body: some View { Group { if Store.shared.token == nil { SignIn() } else { Main() } }.foregroundStyle(L.text).tint(L.accent).preferredColorScheme(Ui.shared.lightBars ? .light : .dark).background(PhoneDark()).onChange(of: Ui.shared.lightBars) { Task { LyricsOver.window?.rootViewController?.setNeedsStatusBarAppearanceUpdate() } }.onChange(of: phase, initial: true) { Connect.shared.visible = phase == .active; if phase == .active { Prefs.shared.phoneDark = UIScreen.main.traitCollection.userInterfaceStyle == .dark; Asian.shared.run(); Task { await Kept.refresh() } } }.onChange(of: Store.shared.token) { Asian.shared.run() } }
}
/// Keeps swiping from the left edge as a way back, which iOS turns off when the title bar is hidden.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() { super.viewDidLoad(); interactivePopGestureRecognizer?.delegate = self }
    public func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
}

struct Main: View {
    let ui = Ui.shared, play = Deck.shared, down = Downloads.shared; @State private var seen: Set<String> = [Prefs.shared.startTab]
    var body: some View {
        ZStack(alignment: .bottom) {
            HStack(spacing: 0) { if ui.wide { Rail() }
            ZStack(alignment: .bottom) {
                ForEach(["Home", "Search", "Library"].filter { seen.contains($0) || $0 == ui.tab }, id: \.self) { t in
                    NavigationStack(path: Binding { ui.paths[t] ?? [] } set: { ui.paths[t] = $0 }) {
                        Group { switch t { case "Search": SearchView(); case "Library": LibraryView(); default: HomeView() } }.background { Scenery() }.toolbar(.hidden, for: .navigationBar)
                            .navigationDestination(for: Page.self) { p in Group { switch p.kind {
                                case "Settings": SettingsView().readable().background { Scenery() }; case "Set": SettingsPage(name: p.item!.id).readable().background { Scenery() }; case "Find": SettingsFind().readable().background { Scenery() }; case "Name": NameView().readable().background { Scenery() }; case "Looks": LooksView().readable().background { Scenery() }; case "Addresses": AddressesView().readable().background { Scenery() }
                                default: DetailView(start: p.item!).background(L.bg) } }.toolbar(.hidden, for: .navigationBar) }
                    }.opacity(ui.tab == t ? 1 : 0).allowsHitTesting(ui.tab == t).accessibilityHidden(ui.tab != t)
                }
                VStack { Spacer(); Dock().onGeometryChange(for: Double.self) { $0.size.height } action: { ui.dock = $0 } }.ignoresSafeArea(.keyboard)
            } }.accessibilityHidden(!ui.over.isEmpty)
            ForEach(Array(ui.over.enumerated()), id: \.element.id) { n, o in
                if o.kind == "Queue" { Color.black.opacity(0.6).ignoresSafeArea().onTapGesture { ui.back() }.transition(.opacity).zIndex(Double(n) + 0.5).accessibilityElement().accessibilityLabel("Close queue").accessibilityAddTraits(.isButton).accessibilityAction { ui.back() } }
                Group { switch o.kind {
                case "Player": PlayerView(); case "Lyrics": LyricsOver(id: o.id); case "About": AboutView(who: o.item!); case "Queue": QueueView(); case "NewPlaylist": NewPlaylistView(songs: o.songs); case "AddTo": AddToView(songs: o.songs)
                case "Edit": EditPlaylistView(list: o.item!, songs: o.songs); default: AddSongsView(list: o.item!)
                } }.readable(["Player", "Lyrics", "About", "NewPlaylist"].contains(o.kind) ? .infinity : 680).frame(maxWidth: .infinity, maxHeight: .infinity).background { if o.kind != "Lyrics", o.kind != "Queue" { (o.kind == "Player" ? ui.coverLook?.bg ?? L.bg : L.bg).ignoresSafeArea() } }
                    .modifier(Painted(look: ["Player", "Lyrics", "Queue"].contains(o.kind) ? ui.coverLook : nil))
                    .geometryGroup() // Without it, anything that loads while the page slides up is drawn where the page will end up, not where it is.
                    .modifier(Pulled(id: o.id)).transition(.rise).zIndex(Double(n + 1)).accessibilityHidden(n + 1 < ui.over.count)
            }
            if let s = ui.sheet { BottomSheet(sheet: s).id(s.id).zIndex(50) }
            // Right above the bar at the bottom, whose first 24 points are see-through, or at the very bottom of a page that covers it.
            if let n = ui.note { Text(n).font(.k(14, .bold)).foregroundStyle(L.bg).frame(maxWidth: ui.wide ? 520 : .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 14).background(L.text, in: .rect(cornerRadius: L.light ? 16 : 8)).padding(.horizontal, 8).padding(.bottom, ui.over.isEmpty ? max(0, ui.dock - 24) + 8 : 8).transition(.opacity).zIndex(60).allowsHitTesting(false) }
        }
        .background(L.bg).onGeometryChange(for: [Double].self) { [$0.safeAreaInsets.top, $0.safeAreaInsets.bottom, $0.size.width] } action: { ui.top = $0[0]; if $0[1] < 100 { ui.foot = $0[1] }; if ui.wide != ($0[2] >= 700) { ui.wide = $0[2] >= 700 } }
        .task(id: "\(play.current?.imageId ?? "")\(Store.shared.online == nil ? "" : "+")\(ui.wide ? "w" : "")") {
            let c: CoverColours? = if let i = play.current { await Covers.colours(i) } else { nil }
            if !Task.isCancelled { ui.cast = c; Prefs.shared.coverDark = ui.wide ? nil : c.map { !$0.light } } // The last cover's colours stay until the new ones are ready.
        }
        .task { await Pages.trim(); if await Api.connect() { down.resume(); await MusicUi.shared.checkLikes(); try? await down.syncLiked(); await Kept.refresh() } }.onChange(of: Store.shared.moves) { ui.missed = false; ui.version += 1 }.onChange(of: Store.shared.online != nil) { if Store.shared.online != nil, ui.missed { ui.missed = false; ui.version += 1 } }.onChange(of: ui.tab) { seen.insert(ui.tab) }
        .onChange(of: Playback.shared.error) { if let e = Playback.shared.error { ui.say(e); Playback.shared.error = nil } }.onChange(of: Connect.shared.error) { if let e = Connect.shared.error { ui.say(e); Connect.shared.error = nil } }.onChange(of: down.error) { if let e = down.error { ui.say(e); down.error = nil } }
        .task(id: Connect.shared.remote == nil ? nil : play.current?.id) { if Connect.shared.remote != nil, let i = play.current { await MusicUi.shared.checkLike(i) } }
        .onChange(of: play.current == nil) { if play.current == nil { ui.over.removeAll { ["Player", "Lyrics", "Queue"].contains($0.kind) } } }
    }
}

/// Repaints a page in the cover's colours, or leaves it in the chosen theme.
private struct Painted: ViewModifier { let look: Look?
    func body(content: Content) -> some View { content.foregroundStyle((look ?? L).text).tint((look ?? L).accent).environment(\.coverLook, look).animation(FADE, value: Ui.shared.cast) }
}
/// How a page moves from one cover's colours to the next. Animating the change where it is made left the play strip unpainted.
private let FADE = Animation.easeInOut(duration: 0.6)

/// How far the song is. On its own, so the rest of the bar isn't redrawn twice a second while you scroll.
struct MiniBar: View { var color = Color.white; let play = Deck.shared
    var body: some View { let at = play.duration > 0 ? min(1, play.position / play.duration) : 0
        GeometryReader { g in color.opacity(0.28).overlay(alignment: .leading) { color.frame(width: g.size.width * at) } }.frame(height: 2).animation(play.playing ? .linear(duration: 0.5) : nil, value: at).geometryGroup() }
}

/// The small play strip.
private struct Strip: View { let now: Item, tint: Color; let ui = Ui.shared, play = Deck.shared
    var body: some View {
        let look = ui.coverLook, K = look ?? L, ink = look?.text ?? .white
        let r = K.trim != nil ? 12.0 : K.light ? 16 : 8
        HStack(spacing: 0) {
            Button { ui.cover("Player") } label: { HStack(spacing: 10) { Cover(item: now, px: 160, corner: 4).frame(width: 40); VStack(alignment: .leading, spacing: 1) { let away = Connect.shared.remote, out = Playback.shared.output, place = away?.name ?? out?.name; if place != nil { Marquee(text: "\(now.name) • \(now.artist)", font: .k(14)).marked(now.id, ink) } else { Marquee(text: now.name, font: .k(14)) }; if let place { HStack(spacing: 5) { Ic(away != nil ? "cast" : out!.icon, 13); Text(place).font(.k(13, .bold)) }.foregroundStyle(K.miniAccent) } else { Text(now.artist).font(.k(13)).opacity(0.8).marked(now.id, ink.opacity(0.8)) } }.lineLimit(1); Spacer(minLength: 0) }.contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Open player, \(now.name), \(now.artist)" + (Asian.marked.contains(now.id) ? ", Explicit" : "") + (Connect.shared.remote.map { ", playing on \($0.name)" } ?? ""))
            Btn(icon: "cast", label: "Devices", tint: Connect.shared.remote != nil || Playback.shared.output != nil ? K.miniAccent : ink, size: 18) { ui.sheet = Sheet(kind: "Devices") }
            SaveBtn(item: now, tint: ink, size: 20, on: K.miniAccent)
            Btn(icon: play.playing || play.buffering ? "pause" : "play", label: play.playing ? "Pause" : "Play", tint: ink, size: 23) { play.toggle() }
        }.foregroundStyle(ink).padding(.leading, 8).frame(height: 56).background(K.mini ?? tint)
            .overlay(alignment: .bottomLeading) { MiniBar(color: ink).padding(.horizontal, 8) }
            .overlay(alignment: .top) { if let t = K.trim { t.frame(height: 2) } }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: K.trim != nil ? 0 : r, bottomLeadingRadius: r, bottomTrailingRadius: r, topTrailingRadius: K.trim != nil ? 0 : r)).overlay { if look != nil { UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: r, bottomTrailingRadius: r, topTrailingRadius: r).strokeBorder(ink.opacity(0.18)) } }.padding(.horizontal, 8)
            .environment(\.coverLook, look).animation(FADE, value: ui.cast)
    }
}

/// What's playing, with the four places underneath.
struct Dock: View {
    let ui = Ui.shared, play = Deck.shared
    var body: some View {
        VStack(spacing: 4) {
            if let now = play.current { Tinted(item: now) { Strip(now: now, tint: $0) }.frame(maxWidth: ui.wide ? 760 : .infinity) }
            if !ui.wide { HStack(spacing: 0) { ForEach([("Home", "Home", "home"), ("Search", "Search", "search"), ("Library", "Library", "library"), ("", "Create", "plus")], id: \.1) { t, name, icon in let on = ui.tab == t
                Button { if t.isEmpty { ui.sheet = Sheet(kind: "Create") } else { ui.go(t) } } label: { VStack(spacing: 4) { Ic(on ? icon + "On" : icon, 21).frame(height: 24); Text(name).font(.system(size: 11, weight: on ? .bold : .medium)) }.foregroundStyle(on ? L.text : L.sub).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            } } }
        }.padding(.top, ui.wide && play.current == nil ? 0 : 24).padding(.bottom, ui.wide ? play.current == nil ? 0 : 12 : ui.foot > 0 ? -12 : 0) /* The bar reaches down to just above the home line. */ .background { LinearGradient(stops: [.init(color: L.bg.opacity(0), location: 0), .init(color: L.bg, location: 0.35), .init(color: L.bg, location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }
    }
}

/// On an iPad the four places stand down the left side, where a thumb holding it can reach them.
struct Rail: View { let ui = Ui.shared
    var body: some View { VStack(spacing: 10) { Logo(size: 38).padding(.top, 14).padding(.bottom, 18).accessibilityHidden(true)
        ForEach([("Home", "Home", "home"), ("Search", "Search", "search"), ("Library", "Library", "library"), ("", "Create", "plus")], id: \.1) { t, name, icon in let on = ui.tab == t
            Button { if t.isEmpty { ui.sheet = Sheet(kind: "Create") } else { ui.go(t) } } label: { VStack(spacing: 5) { Ic(on ? icon + "On" : icon, 23).frame(height: 26); Text(name).font(.system(size: 12, weight: on ? .bold : .medium)) }.foregroundStyle(on ? L.text : L.sub).frame(width: 72, height: 66).background(on ? L.high : .clear, in: .rect(cornerRadius: 16)).contentShape(Rectangle()) }.buttonStyle(.plain).hoverEffect(.highlight).accessibilityAddTraits(on ? .isSelected : []) }
        Spacer() }.frame(width: 92).background { L.card.ignoresSafeArea() }.overlay(alignment: .trailing) { L.line.opacity(0.35).frame(width: 1).ignoresSafeArea() } }
}

struct Field: View { let label: String; @Binding var value: String; var hidden = false, url = false; @FocusState private var on: Bool
    var body: some View { VStack(alignment: .leading, spacing: 8) { Text(label).font(.k(14, .bold)); Group { if hidden { SecureField("", text: $value).textContentType(.password) } else { TextField("", text: $value).keyboardType(url ? .URL : .default).textContentType(url ? nil : .username) } }.focused($on).accessibilityLabel(label).font(.k(16, .medium)).textInputAutocapitalization(.never).autocorrectionDisabled().padding(.horizontal, 14).frame(minHeight: 50).background(L.high, in: .rect(cornerRadius: 5)).contentShape(Rectangle()).onTapGesture { on = true } } } }

struct SignIn: View {
    @State private var step = ""; @State private var home = Store.shared.servers.first ?? ""; @State private var away = Store.shared.servers.dropFirst().first ?? ""; @State private var name = ""; @State private var pass = ""; @State private var code = ""; @State private var error: String?; @State private var busy = false; @State private var job: Task<Void, Never>?
    private func go(_ f: @escaping @MainActor () async throws -> Void) { job?.cancel(); job = Task { @MainActor in
        busy = true; error = nil; code = ""
        do { if await Api.connect() { try await f() } else if !Task.isCancelled { error = "Can't reach your server. Check the addresses, or turn on Tailscale if you're out." } }
        catch is CancellationError { return } catch let e as ApiError { error = e.code == 401 ? (step == "Code" ? "Quick Connect is turned off on your server." : "That name or password isn't right.") : e.localizedDescription } catch { if !Task.isCancelled { self.error = "Lost the connection to your server." } }
        busy = false
    } }
    private func withPassword() { error = Store.shared.setServers(home + "\n" + away); if error == nil { go { try await Api.login(name.trimmingCharacters(in: .whitespaces), pass) } } }
    private func withCode() { step = "Code"; go {
        let (shown, secret) = try await Api.quickStart(); code = shown; let end = Date.now + 300
        while try await !Api.quickReady(secret) { if .now > end { throw ApiError(code: 0, text: "The code ran out. Get a new one.") }; try await Task.sleep(for: .seconds(2.5)) }
        try await Api.quickFinish(secret)
    } }
    private func leave() { job?.cancel(); busy = false; error = nil; step = "" }
    private var edited: Bool { home != Store.shared.servers.first ?? "" || away != Store.shared.servers.dropFirst().first ?? "" }
    var body: some View {
        Group { switch step {
        case "": VStack(spacing: 12) {
            Spacer(); Logo(size: 92); Text("All your music.\nOn your server.").font(.k(34, .heavy)).multilineTextAlignment(.center).padding(.top, 10).accessibilityAddTraits(.isHeader); Spacer()
            Pill(text: "Sign in with a code", wide: true) { withCode() }; Pill(text: "Use a password", kind: "line", wide: true) { step = "Password" }
            Text(Store.shared.online ?? "No server found yet. Use a password to change the addresses.").font(.k(13)).foregroundStyle(L.sub).multilineTextAlignment(.center).padding(.vertical, 10)
        }.padding(.horizontal, 28)
        case "Code": ScrollView { TopBar(title: "Sign in with a code") { leave() }; VStack(alignment: .leading, spacing: 28) {
            HStack(spacing: 8) { ForEach(0..<max(6, code.count), id: \.self) { n in Text(n < code.count ? String(Array(code)[n]) : " ").font(.k(30, .heavy)).frame(maxWidth: .infinity, minHeight: 62).background(L.high, in: .rect(cornerRadius: 6)) } }.accessibilityElement().accessibilityLabel("Code \(code)")
            VStack(alignment: .leading, spacing: 12) { ForEach(Array(["Open Jellyfin where you're already signed in.", "Open your profile and choose Quick Connect.", "Type in this code."].enumerated()), id: \.offset) { n, t in HStack(alignment: .top, spacing: 0) { Text("\(n + 1).").frame(width: 26, alignment: .leading); Text(t) } } }.font(.k(16, .medium))
            Text(error ?? "Kiku continues by itself once the code is accepted.").font(.k(14)).foregroundStyle(error != nil ? L.danger : L.sub)
            Pill(text: "Get a new code", kind: "line", wide: true) { withCode() }
        }.padding(.horizontal, 28).padding(.top, 32) }
        default: ScrollView { TopBar(title: "Use a password") { leave() }; VStack(alignment: .leading, spacing: 22) {
            Field(label: "Username", value: $name); Field(label: "Password", value: $pass, hidden: true).submitLabel(.go).onSubmit { if !name.isEmpty { withPassword() } }; Field(label: "Server address at home", value: $home, url: true); Field(label: "Server address when out", value: $away, url: true)
            if let error { Text(error).font(.k(16, .medium)).foregroundStyle(L.danger) }
            Pill(text: "Sign in", wide: true) { withPassword() }.disabled(busy || name.isEmpty)
            if edited { Pill(text: "Save addresses and use a code", kind: "line", wide: true) { error = Store.shared.setServers(home + "\n" + away); if error == nil { withCode() } } }
        }.padding(24) }
        } }.frame(maxWidth: PAD ? 480 : .infinity).frame(maxWidth: .infinity, maxHeight: .infinity).background { Scenery() }.task { _ = await Api.connect() }
    }
}
#endif
