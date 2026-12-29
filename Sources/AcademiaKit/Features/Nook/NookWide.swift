import SwiftUI

/// إطارُ البند داخل المربّع الواسع: خطٌّ خافتٌ حوله
private struct NookBox: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    func body(content: Content) -> some View {
        content.padding(.horizontal, hSize == .compact ? 11 : 9).padding(.vertical, 8)
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(theme.ink.opacity(theme.isDark ? 0.13 : 0.12), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
    }
}
private extension View { func nookBox() -> some View { modifier(NookBox()) } }

/// «لغة المادة إنجليزي»: اسمٌ خافتٌ وقيمةٌ واضحة
private struct NookTag: View {
    @Environment(\.theme) private var theme
    let label: String
    let value: String
    var ltr = false
    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.postText(size: 12, weight: .medium)).foregroundStyle(theme.inkSoft)
            Text(verbatim: value).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.ink).environment(\.layoutDirection, ltr ? .leftToRight : L10n.current == .ar ? .rightToLeft : .leftToRight)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .nookBox()
    }
}

// MARK: - المادة

struct NookInfoWide: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let data: InfoData
    let course: Course
    @State private var pop: InfoPopKind?
    @State private var full = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if data.book?.isEmpty == false || data.bookImg?.isEmpty == false {
                Button { show(.book) } label: {
                    HStack(spacing: 10) {
                        NookBookMini(course: course, img: data.bookImg, url: nil, width: 26)
                        if let b = data.book, !b.isEmpty { Text(b).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink).lineLimit(2).minimumScaleFactor(0.75).multilineTextAlignment(.leading) }
                    }
                    .nookBox()
                }
                .buttonStyle(PressScale())
            }
            if !data.topicList.isEmpty { Button { show(.topics) } label: { topics.nookBox() }.buttonStyle(PressScale()) }
            let tags: [(String, String)] = [(L("لغة المادة", "Language"), data.langLabel ?? ""), (L("نوعية المادة", "Course type"), data.typeLabel ?? ""),
                                            (L("نسبة الترابط بالمنهج", "Curriculum connection"), (data.rel ?? 0) > 0 ? "\(data.rel ?? 0)%" : "")].filter { !$0.1.isEmpty }
            if !tags.isEmpty { FlowLayout(spacing: 6) { ForEach(tags, id: \.0) { NookTag(label: $0.0, value: $0.1) } } }
            if let d = data.desc, !d.isEmpty {
                Text(d).font(.postText(size: 13, weight: .medium)).lineSpacing(4).foregroundStyle(theme.ink.opacity(0.88)).lineLimit(full ? nil : 4)
                    .frame(maxWidth: .infinity, alignment: .leading).nookBox()
                    .onTapGesture { withAnimation(Motion.morph) { full.toggle() } }
            }
        }
        .fullScreenCover(item: $pop) { k in InfoPopup(kind: k, data: data, course: course).presentationBackground(Color.black.opacity(0.45)) }
    }

    /// أوّلُها، والباقي بعدده — واللمسةُ تفتحها كلَّها
    private var topics: some View {
        let xs = Array(data.topicList.prefix(hSize == .compact ? 10 : 7)), rest = data.topicList.count - xs.count
        return VStack(alignment: .leading, spacing: 7) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 10, alignment: .leading)], alignment: .leading, spacing: 7) {
                ForEach(xs.indices, id: \.self) { i in
                    HStack(spacing: 6) {
                        Text(verbatim: xs[i].num.isEmpty ? "\(i + 1)" : xs[i].num).font(.digits(size: 10)).foregroundStyle(Color(hex: 0x14233f)).lineLimit(1).minimumScaleFactor(0.6)
                            .frame(width: 18, height: 18).background(Circle().fill(Color(hex: 0xe1c172)))
                        Text(verbatim: xs[i].name.isEmpty ? L("فصل", "Ch") + " " + xs[i].num : xs[i].name).font(.postText(size: 12.5, weight: .medium)).foregroundStyle(theme.ink).lineLimit(1).truncationMode(.tail)
                    }
                }
            }
            if rest > 0 { Text(L("و\(rest) غيرها", "and \(rest) more")).font(.postText(size: 11.5, weight: .bold)).foregroundStyle(theme.tintText) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func show(_ k: InfoPopKind) { var t = Transaction(); t.disablesAnimations = true; withTransaction(t) { pop = k } }
}

// MARK: - الدكتور

struct NookDoctorWide: View {
    @Environment(\.theme) private var theme
    let doctor: NookFacts.Doctor
    let now: Date

    var body: some View {
        let e = doctor.entry, mood = NookOffice(e.hours, now: now).mood
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 11) {
                AvatarView(name: e.name, img: doctor.img, size: 48, flat: true)
                    .overlay(Circle().strokeBorder(tone(mood), lineWidth: 2))
                    .overlay(alignment: .bottomTrailing) { Circle().fill(tone(mood)).frame(width: 13, height: 13).overlay(Circle().strokeBorder(theme.isDark ? theme.surface : .white, lineWidth: 2)) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: e.name).font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.ink).lineLimit(2)
                    if let r = doctor.rating {
                        HStack(spacing: 4) {
                            Text(verbatim: String(format: "%.1f", r)).font(.postText(size: 13, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink)
                            Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(theme.gold)
                        }
                    }
                }
            }
            NookDoctorTags(entry: e)
        }
    }

    private func tone(_ m: NookOffice.Mood) -> Color {
        switch m {
        case .on: return Color(hex: 0x5fbf7a)
        case .soon: return Color(hex: 0xe1c172)
        default: return theme.inkSoft.opacity(0.7)
        }
    }
}

/// بنودُ الدكتور: مكتبُه وإيميله وساعاتُه وتقييمُه، ثمّ ما كُتب عنه
struct NookDoctorTags: View {
    @Environment(\.theme) private var theme
    let entry: DoctorEntry
    @State private var full = false
    var body: some View {
        let e = entry
        let days = L10n.current == .ar ? OfficeHour.daysAr : OfficeHour.daysEn
        let office = [e.building.flatMap { $0.isEmpty ? nil : L("مبنى", "Bldg") + " " + $0 }, e.room.flatMap { $0.isEmpty ? nil : $0 }].compactMap { $0 }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 8) {
            FlowLayout(spacing: 6) {
                if !office.isEmpty { NookTag(label: L("المكتب", "Office"), value: office) }
                if let m = e.email, !m.isEmpty {
                    if let u = URL(string: "mailto:" + m) { Link(destination: u) { NookTag(label: L("الإيميل", "Email"), value: m, ltr: true) } } else { NookTag(label: L("الإيميل", "Email"), value: m, ltr: true) }
                }
                ForEach(e.hours.indices, id: \.self) { i in
                    let h = e.hours[i]
                    NookTag(label: days.indices.contains(h.day) ? days[h.day] : "", value: OfficeHour.fmt(h.from) + " – " + OfficeHour.fmt(h.to))
                }
                if let t = e.teach, t > 0 { NookTag(label: L("تقييم الشرح", "Teaching"), value: "\(t.formatted())/10", ltr: true) }
                if let g = e.grade, g > 0 { NookTag(label: L("سخاء وعدل تصحيحه", "Grading fairness"), value: "\(g.formatted())/10", ltr: true) }
            }
            if let d = e.review, !d.isEmpty {
                Text(d).font(.postText(size: 13, weight: .medium)).lineSpacing(4).foregroundStyle(theme.ink.opacity(0.88)).lineLimit(full ? nil : 4)
                    .frame(maxWidth: .infinity, alignment: .leading).nookBox()
                    .onTapGesture { withAnimation(Motion.morph) { full.toggle() } }
            }
        }
    }
}

// MARK: - الغياب

struct NookAbsenceWide: View {
    @Environment(\.theme) private var theme
    let facts: NookFacts

    var body: some View {
        let v = facts.policy, m = facts.absence, used = facts.absent.used
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(L("الغياب", "Absence")).font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    NookStep(value: m.abs, label: L("الغياب", "Absence")) { set(abs: $0, late: m.late) }
                }
                if v.length > 0 {
                    FlowLayout(spacing: 5) { ForEach(1...min(v.length, 30), id: \.self) { bead($0, v, cut: $0 <= used) } }
                    FlowLayout(spacing: 10) {
                        if v.free > 0 { key(Color(hex: 0x8fd0a0), L("مجاني", "Free")) }
                        if v.dedFrom > 0 { key(Color(hex: 0xd98181), L("خصم", "Deduct") + (v.dedAmt > 0 ? " (−\(v.dedAmt.formatted(.number.precision(.fractionLength(0...2))))%)" : "")) }
                        if v.dn > 0 { key(Color(hex: 0x1f232b), "DN") }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).nookBox()
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(L("التأخير", "Lates")).font(.postText(size: 13, weight: .semibold)).foregroundStyle(theme.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    NookStep(value: m.late, label: L("التأخير", "Lates")) { set(abs: m.abs, late: $0) }
                }
                if v.late > 0 { Text(L("كل \(v.late) تأخير = غياب واحد", "\(v.late) lates = 1 absence")).font(.postText(size: 12.5, weight: .bold)).foregroundStyle(theme.ink) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).nookBox()
        }
        .sensoryFeedback(.selection, trigger: m.abs * 100 + m.late)
    }

    private func set(abs: Int, late: Int) { facts.nook.setAbsence(facts.term, facts.course.code, lab: facts.lab, abs: abs, late: late) }

    /// حبّةٌ برقمها ولون منطقتها — وما استُهلك مشطوب
    private func bead(_ i: Int, _ v: AbsView, cut: Bool) -> some View {
        let dn = v.dn > 0 && i >= v.dn, ded = !dn && v.dedFrom > 0 && i >= v.dedFrom, ok = !dn && !ded && i <= v.free
        let c: Color = dn ? Color(hex: 0x1f232b) : ded ? Color(hex: 0xd98181) : ok ? Color(hex: 0x8fd0a0) : theme.isDark ? .white.opacity(0.35) : Color(hex: 0xc9d6da)
        return Text(verbatim: "\(i)").font(.digits(size: 11)).foregroundStyle(dn ? .white : Color(hex: 0x14233f))
            .frame(width: 22, height: 22).background(Circle().fill(c))
            .overlay { if dn { Circle().strokeBorder(.white.opacity(theme.isDark ? 0.35 : 0), lineWidth: 1) } }
            .overlay { if cut { Capsule().fill(dn ? Color.white : Color(hex: 0x14233f)).frame(width: 25, height: 2).rotationEffect(.degrees(-45)) } }
            .opacity(cut ? 0.72 : 1)
            .accessibilityLabel("\(i)")
    }
    private func key(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(c).overlay(Circle().strokeBorder(.white.opacity(theme.isDark ? 0.3 : 0), lineWidth: 0.8)).frame(width: 9, height: 9)
            Text(t).font(.postText(size: 11, weight: .semibold)).foregroundStyle(theme.ink.opacity(0.85))
        }
        .lineLimit(1)
    }
}

/// عدّاد: ناقصٌ والرقمُ وزائد
struct NookStep: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let value: Int
    let label: String
    let set: (Int) -> Void
    var body: some View {
        HStack(spacing: 0) {
            side("minus", off: value <= 0) { set(max(0, value - 1)) }
            Text(verbatim: "\(value)").font(.postText(size: 15, weight: .bold)).monospacedDigit().foregroundStyle(theme.ink).frame(minWidth: 22)
                .contentTransition(.numericText(value: Double(value))).animation(Motion.micro, value: value)
            side("plus", off: value >= 99) { set(min(99, value + 1)) }
        }
        .background(Capsule().fill(theme.ink.opacity(0.07)))
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(label).accessibilityValue("\(value)")
        .accessibilityAdjustableAction { d in set(max(0, min(99, value + (d == .increment ? 1 : -1)))) }
    }
    private func side(_ s: String, off: Bool, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: s).font(.system(size: 11, weight: .bold)).foregroundStyle(theme.ink.opacity(off ? 0.3 : 0.85)).frame(width: hSize == .compact ? 36 : 29, height: 32).contentShape(Rectangle().inset(by: -5)) }
            .buttonStyle(PressScale()).buttonRepeatBehavior(.enabled).disabled(off)
    }
}

// MARK: - الدرجة

struct NookGradeWide: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let facts: NookFacts
    @State private var dating: Due?
    private struct Due: Identifiable { let id: String; let now: String? }

    var body: some View {
        if let g = facts.grade {
            VStack(alignment: .leading, spacing: 8) {
                ladder(g)
                VStack(spacing: 0) {
                    ForEach(Array(g.rows.enumerated()), id: \.element.name) { i, r in row(r, Color(hex: GradePeek.colors[i % GradePeek.colors.count])) }
                    Rectangle().fill(theme.ink.opacity(0.1)).frame(height: 1).padding(.vertical, 5)
                    HStack(spacing: 9) {
                        Text(verbatim: "−" + NookGrade.tidy(facts.absent.cut) + "%").font(.postText(size: 13, weight: .bold)).foregroundStyle(facts.absent.cut > 0 ? Color(hex: 0xd98181) : theme.inkSoft)
                            .frame(width: hSize == .compact ? 58 : 50, height: 30).environment(\.layoutDirection, .leftToRight)
                        Text(L("خصم الغياب والتأخير", "Absence/late penalty")).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 36)
                    HStack(spacing: 9) {
                        NookScore(value: facts.bonus > 0 ? facts.bonus : nil, top: 100, label: L("درجات إضافية", "Bonus")) { v in facts.mark(["gbonus"], v.flatMap { $0 > 0 ? .number($0) : nil }) }
                        Text(L("درجات إضافية", "Bonus")).font(.postText(size: 12.5, weight: .semibold)).foregroundStyle(theme.ink).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(height: 38)
                }
                .nookBox()
                if facts.gradeData.methodSet { NookTag(label: L("طريقة التقييم", "Grading method"), value: facts.gradeData.method == "std" ? "Standard" : "Average", ltr: true) }
                if let n = facts.gradeData.note, !n.isEmpty { Text(n).font(.postText(size: 13, weight: .medium)).lineSpacing(4).foregroundStyle(theme.ink.opacity(0.88)).frame(maxWidth: .infinity, alignment: .leading).nookBox() }
            }
            .sheet(item: $dating) { d in
                NookDue(name: d.id, now: d.now, term: facts.nook.terms.first { $0.name == facts.term }) { facts.setDue(d.id, $0) }
                    .presentationDetents([.height(360)]).themed(.community(facts.community))
            }
        }
    }

    /// حرفُك ونسبتُك، وتحتهما سُلَّمُ الحروف وأنت عليه
    private func ladder(_ g: NookGrade) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                Text(verbatim: g.band.letter).font(.display(size: 22, weight: .bold)).foregroundStyle(Color(hex: g.band.color).mix(with: theme.isDark ? .white : .black, by: theme.isDark ? 0.12 : 0.18)).environment(\.layoutDirection, .leftToRight)
                Text(verbatim: g.percent).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.inkSoft).environment(\.layoutDirection, .leftToRight)
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(NookGrade.bands, id: \.letter) { b in
                        RoundedRectangle(cornerRadius: 2.5).fill(Color(hex: b.color).opacity(b.letter == g.band.letter ? 1 : 0.32))
                    }
                }
                .overlay(alignment: .leading) {
                    Capsule().fill(theme.ink).frame(width: 3, height: 15).offset(x: max(0, min(geo.size.width - 3, geo.size.width * g.at - 1.5))).animation(Motion.settle, value: g.at)
                }
            }
            .frame(height: 8)
        }
        .padding(.horizontal, 2).padding(.bottom, 2)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(g.band.letter) \(g.percent)")
    }

    private func row(_ r: NookGrade.Row, _ c: Color) -> some View {
        HStack(spacing: hSize == .compact ? 9 : 7) {
            NookScore(value: r.got, top: r.pct, label: r.name) { facts.setGot(r.name, $0) }
            Text(verbatim: NookGrade.tidy(r.pct) + "%").font(.postText(size: 10.5, weight: .heavy)).foregroundStyle(Color(hex: 0x14233f)).lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: 36).frame(maxHeight: .infinity).background(c).environment(\.layoutDirection, .leftToRight)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: r.name.isEmpty ? "—" : r.name).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.85)
                if let d = r.due { Text(verbatim: d).font(.postText(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(theme.inkSoft) }
            }
            Spacer(minLength: 0)
            Button { dating = Due(id: r.name, now: r.due) } label: {
                Image(systemName: "calendar").font(.system(size: 15, weight: .medium)).foregroundStyle(r.due == nil ? theme.inkSoft.opacity(0.75) : theme.gold).frame(width: hSize == .compact ? 34 : 24, height: 40).contentShape(Rectangle().inset(by: -5))
            }
            .buttonStyle(PressScale()).accessibilityLabel(L("موعد البند", "Item date") + " · " + r.name)
        }
        .frame(height: 44)
    }
}

/// كم نلتَ من البند: يُكتب، ويُحفظ وهو يُكتب
struct NookScore: View {
    @Environment(\.theme) private var theme
    @Environment(\.horizontalSizeClass) private var hSize
    let value: Double?
    /// وزنُ البند: لا يُنال منه أكثرُ منه
    let top: Double
    let label: String
    let set: (Double?) -> Void
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        HStack(spacing: 1) {
            TextField("", text: $text, prompt: Text(verbatim: "—").foregroundStyle(theme.inkSoft.opacity(0.7)))
                .font(.postText(size: 13.5, weight: .bold)).foregroundStyle(theme.ink).multilineTextAlignment(.center)
                .keyboardType(.decimalPad).textFieldStyle(.plain).focused($typing)
            Text(verbatim: "%").font(.postText(size: 10.5, weight: .semibold)).foregroundStyle(theme.inkSoft)
        }
        .padding(.horizontal, hSize == .compact ? 6 : 5).frame(width: hSize == .compact ? 58 : 50, height: 30)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.ink.opacity(0.05)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(value != nil || typing ? theme.gold : theme.ink.opacity(0.18), lineWidth: 1))
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { show() }
        .onChange(of: value) { _, _ in if !typing { show() } }
        .onChange(of: typing) { _, on in if !on { show() } }
        .onChange(of: text) { _, t in
            guard typing else { return }
            let clean = t.compactMap { c -> String? in c == "." || c == "٫" || c == "," ? "." : c.wholeNumberValue.map(String.init) }.joined()
            if clean != t { text = clean }
            let v = Double(clean).map { min(top, max(0, $0)) }
            if v != value { set(v) }
        }
        .accessibilityLabel(label)
    }
    private func show() { text = value.map { NookGrade.tidy($0) } ?? "" }
}

/// موعدُ البند، من بكراتٍ لا تخرج عن ترمه
private struct NookDue: View {
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let name: String
    let now: String?
    let term: NookStore.Term?
    let set: (String?) -> Void
    @State private var day = Date.now

    var body: some View {
        let from = term?.start ?? .distantPast, to = max(from, term?.end ?? .distantFuture)
        VStack(spacing: 6) {
            HStack {
                Text(L("موعد", "Date of") + " " + name).font(.postText(size: 16, weight: .bold)).foregroundStyle(theme.ink).lineLimit(1)
                Spacer()
                if now != nil { Button(L("إزالة", "Remove"), role: .destructive) { set(nil); dismiss() }.font(.postText(size: 14, weight: .semibold)).foregroundStyle(Theme.danger) }
                Button(L("تم", "Done")) { set(NookStore.dayString(day)); dismiss() }.font(.postText(size: 15, weight: .bold)).foregroundStyle(theme.tintText).padding(.leading, 12)
            }
            .buttonStyle(.plain)
            DatePicker("", selection: $day, in: from...to, displayedComponents: .date).datePickerStyle(.wheel).labelsHidden()
        }
        .padding(20)
        .onAppear { day = min(to, max(from, NookStore.day(now) ?? .now)) }
        .presentationBackground(theme.surface)
    }
}
