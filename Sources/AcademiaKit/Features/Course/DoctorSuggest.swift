import SwiftUI
import PhotosUI

/// «الدكتور غير موجود؟ أقترحه» (‎drx‎): اسمُه وصورتُه يصلان لوحةَ صاحب الموقع، ويظهر في المادة بعد اعتماده
struct DoctorSuggest: View {
    @Environment(AppModel.self) private var model
    @Environment(\.theme) private var theme
    @Environment(\.dismiss) private var dismiss
    let store: CourseStore
    @State private var ar = ""
    @State private var en = ""
    @State private var item: PhotosPickerItem?
    @State private var face: UIImage?
    @State private var note: String?
    @State private var sending = false
    @State private var sent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(L("اقترح دكتورًا", "Suggest an instructor")).font(.postText(size: 19, weight: .bold)).foregroundStyle(theme.ink)
            if sent {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.ok)
                    Text(L("وصل اقتراحك، يظهر بعد اعتماده", "Suggestion sent. It appears once approved")).font(.postText(size: 15, weight: .semibold)).foregroundStyle(theme.ink)
                }
                .padding(.vertical, 20)
            } else {
                field(L("اسمه بالعربي", "Name in Arabic"), $ar)
                field(L("اسمه بالإنجليزي", "Name in English"), $en, ltr: true)
                HStack(spacing: 12) {
                    Text(L("صورته", "Photo")).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.inkSoft)
                    PhotosPicker(selection: $item, matching: .images) {
                        Text(L("اختر صورة", "Choose a photo")).font(.postText(size: 13.5, weight: .semibold)).foregroundStyle(theme.ink)
                            .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(theme.ink.opacity(0.07)))
                    }
                    .buttonStyle(.plain)
                    if let face { Image(uiImage: face).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(Circle()) }
                }
                if let note { Text(note).font(.postText(size: 13, weight: .semibold)).foregroundStyle(Theme.danger) }
                HStack(spacing: 10) {
                    Button(action: send) {
                        Group { if sending { ProgressView().tint(Color(hex: 0x1d2427)) } else { Text(L("أرسل الاقتراح", "Send suggestion")).font(.postText(size: 14.5, weight: .bold)) } }
                            .foregroundStyle(Color(hex: 0x1d2427)).frame(maxWidth: .infinity).frame(height: 44).background(Capsule().fill(Color(hex: 0xe1c172)))
                    }
                    .disabled(sending)
                    Button { dismiss() } label: {
                        Text(L("إلغاء", "Cancel")).font(.postText(size: 14.5, weight: .semibold)).foregroundStyle(theme.ink)
                            .frame(width: 96, height: 44).background(Capsule().fill(theme.ink.opacity(0.07)))
                    }
                }
                .buttonStyle(PressScale())
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: item) { _, i in
            guard let i else { return }
            Task { if let d = try? await i.loadTransferable(type: Data.self), let im = UIImage(data: d) { face = Self.square(im) } }
        }
    }

    private func field(_ t: String, _ v: Binding<String>, ltr: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(t).font(.postText(size: 13, weight: .bold)).foregroundStyle(theme.inkSoft)
            TextField("", text: Binding(get: { v.wrappedValue }, set: { v.wrappedValue = String($0.prefix(60)); note = nil }))
                .font(.postText(size: 15.5, weight: .medium)).foregroundStyle(theme.ink)
                .multilineTextAlignment(ltr || L10n.current == .en ? .leading : .trailing)
                .environment(\.layoutDirection, .leftToRight)
                .padding(.horizontal, 14).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(theme.ink.opacity(0.06)))
        }
    }

    private func send() {
        let name = ar.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { note = L("اكتب اسم الدكتور بالعربي", "Write the instructor's name in Arabic"); return }
        guard let me = model.session.uid else { note = L("سجل الدخول لترسل اقتراحك", "Sign in to send a suggestion"); return }
        sending = true
        Task {
            defer { sending = false }
            do {
                var img = ""
                if let d = face?.jpegData(compressionQuality: 0.82) { img = try await EditUpload.image(d, side: 200, model.session) ?? "" }
                let data: JSONValue = .object(["ar": .string(name), "en": .string(en.trimmingCharacters(in: .whitespacesAndNewlines)), "img": .string(img)])
                try await store.publish(sec: .drx, data: data, visibility: .pub, me: me)
                withAnimation(Motion.morph) { sent = true }
                try? await Task.sleep(for: .seconds(1.6))
                dismiss()
            } catch { note = (error as? LocalizedError)?.errorDescription ?? L("تعذر الإرسال، جرّب مرة ثانية", "Couldn't send. Try again") }
        }
    }

    /// مئتان في مئتين من وسطها، كالموقع (‎drxTake‎)
    private static func square(_ im: UIImage) -> UIImage {
        let side: CGFloat = 200, k = side / max(1, min(im.size.width, im.size.height))
        let w = im.size.width * k, h = im.size.height * k
        let f = UIGraphicsImageRendererFormat.default(); f.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: f).image { _ in
            im.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h))
        }
    }
}
