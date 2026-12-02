import SwiftUI
import UIKit

// MARK: - Màu sắc & kiểu dáng dùng chung

enum Theme {
    static let navy = Color(red: 0.114, green: 0.165, blue: 0.302)
    static let navyDark = Color(red: 0.063, green: 0.094, blue: 0.188)
    static let red = Color(red: 0.898, green: 0.141, blue: 0.231)
    static let green = Color(red: 0.063, green: 0.553, blue: 0.396)
    static let orange = Color(red: 0.851, green: 0.490, blue: 0.000)

    static var background: Color { Color(.systemGroupedBackground) }
    static var card: Color { Color(.secondarySystemGroupedBackground) }
    static var field: Color { Color(.tertiarySystemGroupedBackground) }

    static var headerGradient: LinearGradient {
        LinearGradient(colors: [navy, navyDark], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Theme.card)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct FieldStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(Theme.field)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
    func fieldBox() -> some View { modifier(FieldStyle()) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.red

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(tint.opacity(configuration.isPressed ? 0.8 : 1))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Thành phần nhỏ

struct Avatar: View {
    let channel: Channel
    var size: CGFloat = 44

    var body: some View {
        AsyncImage(url: URL(string: channel.thumb)) { phase in
            if let img = phase.image {
                img.resizable().scaledToFill()
            } else {
                ZStack {
                    Theme.navy.opacity(0.15)
                    Text(String(channel.title.prefix(1)).uppercased())
                        .font(.system(size: size * 0.4, weight: .bold))
                        .foregroundColor(Theme.navy)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct MonetBadge: View {
    let value: String
    var compact = true

    var body: some View {
        let color: Color = value == "yes" ? Theme.green : (value == "pending" ? Theme.orange : Color.gray)
        let icon = value == "yes" ? "checkmark.seal.fill" : (value == "pending" ? "clock.fill" : "xmark.circle")
        HStack(spacing: 4) {
            Image(systemName: icon).font(.caption2)
            Text(compact ? Fmt.monetizedShort(value) : Fmt.monetizedLabel(value))
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(color.opacity(0.16))
        .foregroundColor(color)
        .clipShape(Capsule())
    }
}

struct StatTile: View {
    let icon: String
    let value: String
    let label: String
    var tint: Color = Theme.red

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon).font(.subheadline).foregroundColor(tint)
            Text(value).font(.title3.bold()).lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.caption).foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct Chip: View {
    let title: String
    var selected: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? Theme.red : Theme.field)
                .foregroundColor(selected ? Color.white : Color.primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let text: String
    var trailing: String = ""

    var body: some View {
        HStack {
            Text(text).font(.headline)
            Spacer()
            if !trailing.isEmpty {
                Text(trailing).font(.subheadline).foregroundColor(.secondary)
            }
        }
        .padding(.top, 4)
    }
}

/// Ô nhập mail + các nút chọn nhanh mail đã có.
@MainActor
struct MailPicker: View {
    @EnvironmentObject var store: Store
    @Binding var email: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "envelope.fill").foregroundColor(.secondary)
                TextField("vd: mailA@gmail.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                if !email.isEmpty {
                    Button { email = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .fieldBox()

            if !store.mails.isEmpty {
                Text("Chọn nhanh mail đã có").font(.caption).foregroundColor(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.mails, id: \.self) { m in
                            Chip(title: m, selected: email == m) { email = m }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Thông báo nhỏ (toast)

struct ToastModifier: ViewModifier {
    @Binding var message: String?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let m = message {
                    Text(m)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color.black.opacity(0.85))
                        .clipShape(Capsule())
                        .padding(.bottom, 28)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .onAppear {
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                                withAnimation { message = nil }
                            }
                        }
                }
            }
            .animation(.easeInOut(duration: 0.25), value: message)
    }
}

extension View {
    func toast(_ message: Binding<String?>) -> some View {
        modifier(ToastModifier(message: message))
    }
}
