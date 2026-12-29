import SwiftUI

/// زرُّ «ترجم» على كلام الناس (وصفُ المادة والانطباعُ وملاحظةُ الدرجات) كما في الموقع (‎trInfo‎): يظهر حين لغةُ النصّ غيرُ لغة
/// القارئ، وحالُ كلّ نصٍّ: أصلُه، أو يُترجم، أو تُرجم، أو تعذّر. وما اختيرت لغتُه «دائمًا» يُترجم وحدَه
@MainActor
@Observable
final class PeekTranslator {
    static let shared = PeekTranslator()
    enum Phase: Equatable { case original, loading, done(String), failed }
    struct Ask: Hashable {
        let id: String, text: String, from: String, to: String
        let community: Community
        var key: String { to + "|" + id + "|" + text }
    }

    private var phases: [String: Phase] = [:]
    /// ما يُترجم دائمًا، وما لا يُترجم أبدًا، وإلى أيّ لغتيه
    private(set) var always: Set<String> = Set(LocalPrefs.get("ln.al", as: [String].self) ?? [])
    private(set) var never: Set<String> = Set(LocalPrefs.get("ln.nv", as: [String].self) ?? [])
    private(set) var target: String? = LocalPrefs.get("ln.tt", as: String.self)

    func aim(_ from: String) -> String {
        if let t = target, t != from { return t }
        return L10n.current.rawValue
    }

    /// ‎nil‎: لا زرّ — بلغة القارئ، أو لا كلامَ فيه، أو اختار ألّا تُترجم
    func ask(_ post: Post, _ text: String?, _ community: Community, mine: Bool) -> Ask? {
        guard !mine, let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty, let from = Langs.detect(t) else { return nil }
        let to = aim(from)
        guard from != to, !never.contains(from) else { return nil }
        return Ask(id: post.id, text: t, from: from, to: to, community: community)
    }

    func phase(_ a: Ask) -> Phase { phases[a.key] ?? .original }

    func toggle(_ a: Ask) {
        switch phase(a) {
        case .loading: return
        case .done: withAnimation(Motion.morph) { phases[a.key] = .original }
        default: run(a)
        }
    }

    func run(_ a: Ask) {
        guard phase(a) != .loading else { return }
        withAnimation(Motion.morph) { phases[a.key] = .loading }
        Task {
            let got = await Translator.shared.all([a.text], to: a.to, .post(a.id), a.community)
            withAnimation(Motion.morph) { phases[a.key] = got[a.text].map(Phase.done) ?? .failed }
        }
    }

    /// أوّلَ ما يظهر نصٌّ لغتُه في «دائمًا»
    func greet(_ a: Ask) { if always.contains(a.from), phases[a.key] == nil { run(a) } }

    func set(always on: Bool, _ c: String) {
        if on { always.insert(c); never.remove(c) } else { always.remove(c) }
        keep()
    }
    func set(never on: Bool, _ c: String) {
        if on { never.insert(c); always.remove(c) } else { never.remove(c) }
        keep()
    }
    func set(target c: String) { target = c; keep() }
    private func keep() {
        LocalPrefs.set("ln.al", Array(always)); LocalPrefs.set("ln.nv", Array(never)); LocalPrefs.set("ln.tt", target)
    }
}

/// «ترجم» وترسُها، بعد التاريخ
struct TranslateButton: View {
    @Environment(\.theme) private var theme
    let ask: PeekTranslator.Ask
    let compact: Bool

    var body: some View {
        let t = PeekTranslator.shared, tint = theme.isDark ? Color(hex: 0x56b8b0) : Color(hex: 0x006d77)
        let done: Bool = { if case .done = t.phase(ask) { return true }; return false }()
        HStack(spacing: 2) {
            Button { t.toggle(ask) } label: {
                HStack(spacing: 4) {
                    GlyphIcon("tr", size: compact ? 12 : 14)
                    Text(done ? L("عرض الأصل", "Show original") : L("ترجم", "Translate")).font(.postText(size: compact ? 11.5 : 12.5, weight: .semibold))
                }
                .foregroundStyle(tint).padding(.horizontal, 4).padding(.vertical, 6).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Toggle(L("ترجم تلقائيًا كل ما بلغة: \(Langs.name(ask.from))", "Always translate \(Langs.name(ask.from))"), isOn: Binding(get: { t.always.contains(ask.from) }, set: { t.set(always: $0, ask.from); if $0 { t.greet(ask) } }))
                Toggle(L("لا تترجم لغة: \(Langs.name(ask.from)) أبدًا", "Never translate \(Langs.name(ask.from))"), isOn: Binding(get: { t.never.contains(ask.from) }, set: { t.set(never: $0, ask.from) }))
                let two = Langs.mine.filter { $0 != ask.from }
                if two.count > 1 {
                    Picker(L("الترجمة إلى", "Translate to"), selection: Binding(get: { ask.to }, set: { t.set(target: $0) })) {
                        ForEach(two, id: \.self) { Text(Langs.of($0)?.name ?? $0).tag($0) }
                    }
                }
            } label: {
                Image(systemName: "gearshape").font(.system(size: compact ? 10 : 11, weight: .medium)).foregroundStyle(theme.inkSoft.opacity(0.8))
                    .frame(width: 22, height: 24).contentShape(Rectangle())
            }
            .accessibilityLabel(L("إعدادات الترجمة", "Translation settings"))
        }
        .fixedSize()
        .padding(.vertical, -6)
        .onAppear { t.greet(ask) }
    }
}

/// تحت النصّ: «مترجم آليا من …» وعودتُه إلى أصله، أو تعذّرت وتُعاد
struct TranslateMark: View {
    @Environment(\.theme) private var theme
    let ask: PeekTranslator.Ask
    var body: some View {
        switch PeekTranslator.shared.phase(ask) {
        case .done: MachineMark(from: ask.from) { PeekTranslator.shared.toggle(ask) }
        case .failed:
            HStack(spacing: 5) {
                Text(L("تعذرت الترجمة", "Couldn't translate")).foregroundStyle(theme.inkSoft)
                Text(verbatim: "·").foregroundStyle(theme.inkSoft)
                Button { PeekTranslator.shared.run(ask) } label: {
                    Text(L("أعد المحاولة", "Try again")).fontWeight(.semibold).foregroundStyle(theme.ink).padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .font(.postText(size: 12, weight: .medium)).lineLimit(1).padding(.vertical, -8)
        default: EmptyView()
        }
    }
}

/// «مترجَم آليًّا من …»
struct MachineMark: View {
    @Environment(\.theme) private var theme
    let from: String
    var back: (() -> Void)? = nil
    var body: some View {
        let tint = theme.isDark ? Color(hex: 0x56b8b0) : Color(hex: 0x2c5e65)
        HStack(spacing: 5) {
            GlyphIcon("tr", size: 14).foregroundStyle(tint)
            Text(L("مترجم آليا من \(Langs.name(from))", "Machine-translated from \(Langs.name(from))")).foregroundStyle(theme.pack.soft)
            if let back {
                Text(verbatim: "·").foregroundStyle(theme.pack.soft)
                Button(action: back) { Text(L("عرض الأصل", "Show original")).fontWeight(.semibold).foregroundStyle(tint).padding(.vertical, 8).contentShape(Rectangle()) }.buttonStyle(.plain)
            }
        }
        .font(.postText(size: 12, weight: .medium)).lineLimit(1)
        .transition(.opacity)
    }
}

/// كلامُ المساهمة بحاله: أصلُه أو ترجمتُه أو أسطرٌ تلمع حتّى تصل، وعلامتُها تحتها
struct PeekWords<Full: View>: View {
    let ask: PeekTranslator.Ask?
    let text: PeekText
    let size: CGFloat
    @ViewBuilder var show: (PeekText) -> Full

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let ask {
                switch PeekTranslator.shared.phase(ask) {
                case .loading: PendingLines(size: size).padding(.vertical, 4)
                case .done(let t): show(translated(t))
                default: show(text)
                }
                TranslateMark(ask: ask)
            } else { show(text) }
        }
    }

    /// الاقتباسُ كلامُ غيره فيبقى فوق الترجمة كما هو
    private func translated(_ t: String) -> PeekText {
        var out = PeekText.of(html: nil, plain: t)
        if out.quote == nil { out.quote = text.quote }
        return out
    }
}
