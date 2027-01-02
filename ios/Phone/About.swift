#if os(iOS)
import KikuMusic
import SwiftUI

/// The artist's photo and the start of their story, on the player and the artist page. Tapping it opens the whole story.
struct AboutCard: View { @Themed var L; let id: String, called: String; let title: String; @State private var plays: String?; @State private var full: String?; private var name: String { of == id ? full ?? called : called }
    init(id: String, name: String, title: String) { self.id = id; called = name; self.title = title }
    let ui = Ui.shared; @State private var about: About?; @State private var of = ""
    private var who: Item { Item(id: id, name: name, type: "Hero", imageId: id) }
    var body: some View { let text = of == id ? about?.words : nil
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: 240).overlay { Cover(item: who, px: 1000, corner: 0, square: false) }.clipped().overlay { LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .center) }.overlay(alignment: .topLeading) { Text(title).font(.k(16, .bold)).foregroundStyle(.white).padding(16) }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) { VStack(alignment: .leading, spacing: 3) { Text(name).font(.k(20, .heavy)).lineLimit(2); Text(of == id ? plays ?? " " : " ").font(.k(13)).foregroundStyle(L.sub).lineLimit(2) }; Spacer(minLength: 0); FollowBtn(id: id, name: name) }
                if let text { Text(text.replacingOccurrences(of: "\n\n", with: " ")).font(.k(14)).lineSpacing(3).foregroundStyle(L.sub).lineLimit(3).multilineTextAlignment(.leading).padding(.top, 10); Text("Show more").font(.k(14, .bold)).padding(.top, 4) } }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
        }.panel().contentShape(Rectangle()).onTapGesture { if text != nil { ui.cover("About", who) } else if ui.path.last?.item?.id != id || !ui.over.isEmpty { var a = Item(id: id, name: name, type: "Audio", artist: name, lead: name); a.artistId = id; ui.openArtist(a) } }.accessibilityAction(named: text != nil ? "Read more" : "Go to artist") { if text != nil { ui.cover("About", who) } }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
            .task(id: id) { if let l = try? await Pages.keptOr({ try await Api.items("Audio", sort: "PlayCount,SortName", desc: true, limit: 500, artist: id) }), !Task.isCancelled { let n = l.reduce(0) { $0 + $1.plays }; plays = "\(tally(l.count)) in your library" + (n > 0 ? " • played \(n) \(n == 1 ? "time" : "times")" : "") } }
            .task(id: id) { let n = await Kept.name(id), k = Api.keptAbout(id); if Task.isCancelled { return }; full = n; about = k?.text.isEmpty == false ? k : nil; of = id; let a = try? await Api.about(id); if !Task.isCancelled { about = a; of = id } } }
}
struct AboutView: View { let who: Item; let ui = Ui.shared; @State private var about: About?
    var body: some View { VStack(spacing: 0) { TopBar(title: who.name, icon: "down", label: "Close") { ui.back() }.pullDown { ui.back() }
        ScrollView { VStack(alignment: .leading, spacing: 18) {
            Color.clear.frame(height: 340).overlay { Cover(item: who, px: 1000, corner: 0, square: false) }.clipShape(.rect(cornerRadius: 8))
            if let about { Text(about.words).font(.k(16)).lineSpacing(5).textSelection(.enabled); if let s = about.source { Text(s).font(.k(13)).foregroundStyle(L.sub) } }
            Pill(text: "Go to artist", kind: "line") { var a = Item(id: who.id, name: who.name, type: "Audio", artist: who.name, lead: who.name); a.artistId = who.id; ui.openArtist(a) }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(16).padding(.bottom, 30) }.scrollIndicators(.hidden) }.task { if let k = Api.keptAbout(who.id), !k.text.isEmpty { about = k }; about = try? await Api.about(who.id) } }
}
#endif
