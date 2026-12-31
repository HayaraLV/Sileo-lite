import SwiftUI
import UIKit

extension Color {
    init(hex: String, alpha: Double = 1) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red, green, blue: Double
        if cleaned.count == 6 {
            red = Double((value >> 16) & 0xFF) / 255
            green = Double((value >> 8) & 0xFF) / 255
            blue = Double(value & 0xFF) / 255
        } else {
            red = 0; green = 0; blue = 0
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }
}

/// Deep navy surfaces, a cool accent, and semantic state colours. Sileo-lite
/// intentionally has no green brand accent.
enum Theme {
    private static let palettes: [AccentChoice: Color] = [
        .azure: Color(hex: "#72A7FF"),
        .iris: Color(hex: "#A995FF"),
        .rose: Color(hex: "#F28BC5"),
        .amber: Color(hex: "#F4B76A")
    ]
    private(set) static var accent: Color = palettes[.azure]!

    static func setAccent(_ choice: AccentChoice) {
        accent = palettes[choice] ?? palettes[.azure]!
    }
    static func color(for choice: AccentChoice) -> Color { palettes[choice] ?? palettes[.azure]! }

    static let background = Color(hex: "#070A11")
    static let backgroundLift = Color(hex: "#0D1320")
    static let surface = Color(hex: "#121927")
    static let surfaceRaised = Color(hex: "#1A2334")
    static let surfaceSoft = Color(hex: "#0E1624")
    static let textPrimary = Color(hex: "#F4F7FF")
    static let textSecondary = Color(hex: "#9DAAC3")
    static let textTertiary = Color(hex: "#68758D")
    static let hairline = Color.white.opacity(0.075)
    static let cyan = Color(hex: "#64D8F0")
    static let violet = Color(hex: "#A995FF")
    static let rose = Color(hex: "#F28BC5")
    static let indigo = Color(hex: "#4B62E8")
    static let unknown = Color(hex: "#A5B0C4")
    static let suspicious = Color(hex: "#FFB15A")
    static let blocked = Color(hex: "#FF6B7E")
    static let danger = Color(hex: "#FF5F79")
    static let warning = Color(hex: "#FFC067")
    static let success = accent

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accent.opacity(0.72), violet.opacity(0.75)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var heroGradient: LinearGradient {
        LinearGradient(colors: [Color(hex: "#192A55"), Color(hex: "#11172B"), Color(hex: "#0B101C")],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func trustColor(_ trust: TrustLevel) -> Color {
        switch trust {
        case .verified: return accent
        case .trusted: return cyan
        case .unknown: return unknown
        case .suspicious: return suspicious
        case .blocked: return blocked
        }
    }

    static func severityColor(_ severity: FindingSeverity) -> Color {
        switch severity {
        case .critical: return blocked
        case .high: return suspicious
        case .medium: return warning
        case .low: return cyan
        case .info: return unknown
        }
    }

    static func levelColor(_ level: DiagnosticLevel) -> Color {
        switch level {
        case .ready: return accent
        case .warning: return warning
        case .failed: return blocked
        case .unavailable: return unknown
        case .informational: return cyan
        }
    }

    static func font(_ size: CGFloat, _ weight: Font.Weight = .regular, rounded: Bool = false) -> Font {
        .system(size: size, weight: weight, design: rounded ? .rounded : .default)
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            LinearGradient(colors: [Color(hex: "#0B1427").opacity(0.8), Theme.background.opacity(0.2), Theme.background],
                           startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            Circle().fill(Theme.accent.opacity(0.11)).frame(width: 330, height: 330).blur(radius: 80).offset(x: 130, y: -290)
            Circle().fill(Theme.violet.opacity(0.075)).frame(width: 300, height: 300).blur(radius: 95).offset(x: -170, y: 210)
        }
        .allowsHitTesting(false)
    }
}

struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 24
    var tint: Color = Theme.accent
    var highlighted: Bool = false

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.surface.opacity(0.9))
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(LinearGradient(colors: [tint.opacity(highlighted ? 0.18 : 0.08), Color.white.opacity(0.015), Color.clear],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [tint.opacity(highlighted ? 0.6 : 0.22), Color.white.opacity(0.045), Color.white.opacity(0.02)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    }
                    .shadow(color: Color.black.opacity(0.28), radius: 18, x: 0, y: 10)
            }
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 24, tint: Color = Theme.accent, highlighted: Bool = false) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, tint: tint, highlighted: highlighted))
    }
}

struct PressScaleStyle: ButtonStyle {
    var scale: CGFloat = 0.975
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct AccentButtonStyle: ButtonStyle {
    var color: Color = Theme.accent
    var height: CGFloat = 52
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(16, .semibold, rounded: true))
            .foregroundStyle(Color(hex: "#08101D"))
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: height * 0.34, style: .continuous)
                    .fill(LinearGradient(colors: [color, color.opacity(0.78)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .shadow(color: color.opacity(0.28), radius: 14, y: 7)
            )
            .opacity(configuration.isPressed ? 0.82 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.textPrimary
    var height: CGFloat = 48
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.font(15, .semibold, rounded: true))
            .foregroundStyle(tint)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 15)
            .background(
                RoundedRectangle(cornerRadius: height * 0.34, style: .continuous)
                    .fill(Color.white.opacity(configuration.isPressed ? 0.11 : 0.055))
                    .overlay(RoundedRectangle(cornerRadius: height * 0.34, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1))
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

struct CircleIconButton: View {
    let systemName: String
    var tint: Color = Theme.textPrimary
    var size: CGFloat = 42
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .background(Circle().fill(Theme.surfaceRaised.opacity(0.9)))
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(PressScaleStyle())
    }
}

struct ScreenTitle: View {
    let eyebrow: String?
    let title: String
    let subtitle: String?
    var trailing: AnyView?

    init(eyebrow: String? = nil, title: String, subtitle: String? = nil) {
        self.eyebrow = eyebrow; self.title = title; self.subtitle = subtitle; self.trailing = nil
    }

    init<T: View>(eyebrow: String? = nil, title: String, subtitle: String? = nil, @ViewBuilder trailing: () -> T) {
        self.eyebrow = eyebrow; self.title = title; self.subtitle = subtitle; self.trailing = AnyView(trailing())
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if let eyebrow {
                    Text(eyebrow.uppercased())
                        .font(Theme.font(11, .bold))
                        .tracking(1.9)
                        .foregroundStyle(Theme.accent)
                }
                Text(title)
                    .font(Theme.font(36, .bold, rounded: true))
                    .foregroundStyle(Theme.textPrimary)
                    .minimumScaleFactor(0.8)
                if let subtitle {
                    Text(subtitle)
                        .font(Theme.font(14, .medium))
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 8)
            if let trailing { trailing }
        }
    }
}

struct SectionTitle: View {
    let title: String
    var subtitle: String? = nil
    var icon: String? = nil
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.font(21, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
                if let subtitle { Text(subtitle).font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary) }
            }
            Spacer()
        }
    }
}

struct TagPill: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Theme.textSecondary
    var filled: Bool = true
    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).font(.system(size: 10, weight: .bold)) }
            Text(text).font(Theme.font(11.5, .semibold)).lineLimit(1)
        }
        .foregroundStyle(filled ? tint : tint.opacity(0.95))
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(Capsule().fill(filled ? tint.opacity(0.13) : Color.clear))
        .overlay(Capsule().strokeBorder(tint.opacity(filled ? 0.16 : 0.5), lineWidth: 1))
    }
}

struct TrustBadge: View {
    let trust: TrustLevel
    var compact: Bool = false
    var body: some View {
        let color = Theme.trustColor(trust)
        HStack(spacing: 5) {
            Image(systemName: trustSymbol).font(.system(size: compact ? 10 : 11.5, weight: .bold))
            Text(trust.title).font(Theme.font(compact ? 10.5 : 11.5, .bold)).lineLimit(1)
        }
        .foregroundStyle(color)
        .padding(.horizontal, compact ? 8 : 10)
        .padding(.vertical, compact ? 4.5 : 5.5)
        .background(Capsule().fill(color.opacity(0.13)))
        .overlay(Capsule().strokeBorder(color.opacity(0.22), lineWidth: 1))
    }

    private var trustSymbol: String {
        switch trust {
        case .verified: return "checkmark.seal.fill"
        case .trusted: return "link.circle.fill"
        case .unknown: return "questionmark.circle.fill"
        case .suspicious: return "exclamationmark.triangle.fill"
        case .blocked: return "xmark.octagon.fill"
        }
    }
}

struct PackageIconView: View {
    let name: String
    let identifier: String
    var urlString: String? = nil
    var size: CGFloat = 58
    var corner: CGFloat? = nil

    private var paletteIndex: Int {
        identifier.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0x7fffffff } % 4
    }
    private var gradient: LinearGradient {
        let palettes: [[String]] = [
            ["#3A6FE8", "#6A4FE4"], ["#176E89", "#2552A9"],
            ["#8A4BC2", "#4D5BE8"], ["#A5506C", "#5B4EC9"]
        ]
        let colors = palettes[paletteIndex]
        return LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: corner ?? size * 0.29, style: .continuous)
                .fill(gradient)
            RoundedRectangle(cornerRadius: corner ?? size * 0.29, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.8)
            if let urlString, let url = URL(string: urlString), ["https", "http"].contains(url.scheme?.lowercased() ?? "") {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image.resizable().scaledToFill()
                    } else {
                        fallback
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: corner ?? size * 0.29, style: .continuous))
            } else {
                fallback
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(0.3), radius: size * 0.12, y: size * 0.07)
    }

    private var fallback: some View {
        Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased())
            .font(Theme.font(size * 0.42, .heavy, rounded: true))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
    }
}

struct MetricPill: View {
    let icon: String
    let value: String
    let label: String
    var tint: Color = Theme.accent
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(tint)
                .frame(width: 28, height: 28).background(Circle().fill(tint.opacity(0.13)))
            Text(value).font(Theme.font(23, .bold, rounded: true)).foregroundStyle(Theme.textPrimary).contentTransition(.numericText())
            Text(label).font(Theme.font(11.5, .semibold)).foregroundStyle(Theme.textSecondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassCard(cornerRadius: 19, tint: tint)
    }
}

struct ScoreRing: View {
    let value: Int
    let caption: String
    var tint: Color = Theme.accent
    var size: CGFloat = 86
    @State private var animated = 0

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.065), lineWidth: 7)
                Circle().trim(from: 0, to: CGFloat(animated) / 100)
                    .stroke(AngularGradient(colors: [tint, tint.opacity(0.55)], center: .center),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(value)").font(Theme.font(size * 0.27, .bold, rounded: true)).foregroundStyle(Theme.textPrimary)
            }
            .frame(width: size, height: size)
            Text(caption).font(Theme.font(11, .semibold)).foregroundStyle(Theme.textSecondary)
        }
        .onAppear { withAnimation(.easeOut(duration: 0.8)) { animated = value } }
        .onChange(of: value) { _, newValue in withAnimation(.easeOut(duration: 0.5)) { animated = newValue } }
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.11)).frame(width: 88, height: 88)
                Circle().strokeBorder(Theme.accent.opacity(0.25), lineWidth: 1).frame(width: 88, height: 88)
                Image(systemName: icon).font(.system(size: 31, weight: .medium)).foregroundStyle(Theme.accent)
            }
            Text(title).font(Theme.font(21, .bold, rounded: true)).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
            Text(message).font(Theme.font(14, .medium)).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center).lineSpacing(3)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(SecondaryButtonStyle()).frame(maxWidth: 250).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 26)
        .glassCard(cornerRadius: 24)
    }
}

struct NoticeBanner: View {
    let title: String
    let message: String
    var icon: String = "info.circle.fill"
    var tint: Color = Theme.accent
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint).padding(.top, 1)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.font(13.5, .bold)).foregroundStyle(Theme.textPrimary)
                Text(message).font(Theme.font(12.5, .medium)).foregroundStyle(Theme.textSecondary).fixedSize(horizontal: false, vertical: true).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(tint.opacity(0.085)))
        .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(tint.opacity(0.18), lineWidth: 1))
    }
}

struct LoadingSkeletonView: View {
    @State private var phase: CGFloat = -0.8
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 17).fill(Color.white.opacity(0.07)).frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 8) {
                    Capsule().fill(Color.white.opacity(0.085)).frame(width: 150, height: 15)
                    Capsule().fill(Color.white.opacity(0.055)).frame(width: 220, height: 10)
                }
            }
            Capsule().fill(Color.white.opacity(0.055)).frame(height: 10)
            Capsule().fill(Color.white.opacity(0.045)).frame(width: 230, height: 10)
        }
        .padding(17)
        .glassCard(cornerRadius: 22)
        .overlay {
            GeometryReader { proxy in
                LinearGradient(colors: [.clear, Color.white.opacity(0.065), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: proxy.size.width * 0.7)
                    .offset(x: proxy.size.width * phase)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .allowsHitTesting(false)
        }
        .onAppear {
            withAnimation(.linear(duration: 1.35).repeatForever(autoreverses: false)) { phase = 1.1 }
        }
    }
}

struct LoadingSkeletonList: View {
    var count: Int = 3
    var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { _ in LoadingSkeletonView() }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct IconRowLabel: View {
    let icon: String
    let title: String
    var tint: Color = Theme.accent
    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint).frame(width: 19)
            Text(title).font(Theme.font(14, .medium)).foregroundStyle(Theme.textSecondary)
        }
    }
}

struct DividerLine: View {
    var body: some View { Rectangle().fill(Theme.hairline).frame(height: 1) }
}

extension Date {
    var compactRelative: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.locale = Locale(identifier: "en_US")
        return formatter.localizedString(for: self, relativeTo: Date())
    }
    var shortDateTime: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMM d, HH:mm"
        return formatter.string(from: self)
    }
    var logTimestamp: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter.string(from: self)
    }
}

extension Int64 {
    var byteSizeText: String {
        ByteCountFormatter.string(fromByteCount: self, countStyle: .file)
    }
}

/// Lightweight wrapping layout for API/permission chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            usedWidth = max(usedWidth, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(usedWidth, maxWidth == .infinity ? usedWidth : maxWidth), height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let maxWidth = bounds.width
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
            if x > 0, x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y),
                          proposal: ProposedViewSize(width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
