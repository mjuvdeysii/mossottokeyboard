import SwiftUI
import StoreKit
import SafariServices
import UIKit

@main
struct MossOttoKeyboardApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

/// Focused 3-tab Companion architecture: Companion Home (`companion`), Guide (`guide`), and About (`about`).
enum AppTab: Int, CaseIterable, Hashable {
    case companion
    case guide
    case about
}

private struct AppNavigationKey: EnvironmentKey { static let defaultValue: AppNavigation? = nil }
extension EnvironmentValues {
    var appNavigation: AppNavigation? {
        get { self[AppNavigationKey.self] }
        set { self[AppNavigationKey.self] = newValue }
    }
}

@MainActor
final class AppNavigation: ObservableObject {
    @Published var tab: AppTab = .companion
    @Published var guideSection: GuideSection = .atlas
    let family: FamilyStageModel

    init() {
        self.family = FamilyStageModel()
    }

    func focusFamilyMember(_ member: FamilyMember) {
        family.focusFromRoster(member)
        tab = .companion
    }

    func openGuide(_ section: GuideSection) {
        guideSection = section
        tab = .guide
    }

    func openAbout() {
        tab = .about
    }
}

struct ContentView: View {
    @StateObject private var nav = AppNavigation()
    @State private var showLaunchOverlay: Bool = BrandLaunchOverlay.shouldShowOnColdLaunch()
    @State private var launchDismissing: Bool = false

    var body: some View {
        ZStack {
            TabView(selection: $nav.tab) {
                NavigationStack {
                    CompanionHomeScreen(family: nav.family)
                        .navigationTitle("Mosto键盘")
                        .navigationBarTitleDisplayMode(.large)
                }
                .tabItem { Label("键盘", systemImage: "keyboard.fill") }
                .tag(AppTab.companion)

                NavigationStack {
                    GuideScreen(nav: nav)
                        .navigationTitle("使用指南")
                        .navigationBarTitleDisplayMode(.large)
                }
                .tabItem { Label("指南", systemImage: "book.pages.fill") }
                .tag(AppTab.guide)

                NavigationStack {
                    AboutScreen(nav: nav)
                        .navigationTitle("关于")
                        .navigationBarTitleDisplayMode(.large)
                }
                .tabItem { Label("关于", systemImage: "info.circle.fill") }
                .tag(AppTab.about)
            }
            .environment(\.appNavigation, nav)
            .tint(mostoTint)

            if showLaunchOverlay {
                BrandLaunchOverlay(onFinish: {
                    guard !launchDismissing else { return }
                    launchDismissing = true
                    withAnimation(.easeInOut(duration: 0.24)) {
                        showLaunchOverlay = false
                    }
                })
                .transition(.opacity.combined(with: .scale(scale: 1.02)))
                .allowsHitTesting(!launchDismissing)
                .zIndex(10)
            }
        }

        #if DEBUG
        .task {
            if SnapshotRenderer.requested,
               let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                SnapshotRenderer.run(in: scene)
            }
        }
        #endif
    }
}

/// Restrained industrial cold-launch reveal showcasing Mosto键盘 & 磨石工坊 · Mosto Works.
struct BrandLaunchOverlay: View {
    var staticPreview: Bool = false
    var onFinish: () -> Void = {}

    @State private var settled: Bool = false
    @State private var finished: Bool = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func shouldShowOnColdLaunch(
        snapshotRequested: Bool = SnapshotRenderer.requested,
        isTesting: Bool = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    ) -> Bool {
        !snapshotRequested && !isTesting
    }

    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat, night: Bool = false) -> CGSize {
        let view = BrandLaunchOverlay(staticPreview: true)
            .frame(width: width, height: 460)
            .environment(\.colorScheme, night ? .dark : .light)
        let r = ImageRenderer(content: view)
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    private var shown: Bool { staticPreview || settled }

    var body: some View {
        ZStack {
            MossOttoStyle.canvas
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    MossOttoStyle.surface.opacity(colorScheme == .dark ? 0.55 : 0.85),
                    Color.clear,
                ],
                center: .center,
                startRadius: 12,
                endRadius: 230
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 24)

                VStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 21, style: .continuous)
                            .fill(MossOttoStyle.surface)
                            .frame(width: 84, height: 84)
                            .overlay(
                                RoundedRectangle(cornerRadius: 21, style: .continuous)
                                    .strokeBorder(MossOttoStyle.cardBorder(colorScheme), lineWidth: 0.85)
                            )
                            .shadow(
                                color: Color.black.opacity(colorScheme == .dark ? 0.42 : 0.08),
                                radius: 14,
                                x: 0,
                                y: 6
                            )

                        Image("BrandMark")
                            .resizable()
                            .scaledToFill()
                            .frame(width: 68, height: 68)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6)
                            )
                    }
                    .scaleEffect(shown ? 1.0 : 0.94)
                    .offset(y: shown ? 0 : 6)

                    VStack(spacing: 5) {
                        Text("Mosto键盘")
                            .font(.system(size: 23, weight: .bold))
                            .tracking(-0.3)
                            .foregroundStyle(MossOttoStyle.inkPrimary)

                        Text("纯离线精准中文输入引擎")
                            .font(.caption.weight(.medium))
                            .tracking(1.1)
                            .foregroundStyle(MossOttoStyle.inkSecondary)
                    }
                    .opacity(shown ? 1.0 : 0.0)
                    .offset(y: shown ? 0 : 4)
                }

                Spacer(minLength: 24)

                VStack(spacing: 10) {
                    Rectangle()
                        .fill(MossOttoStyle.hairline)
                        .frame(width: 28, height: 0.7)

                    Image("MostoWorksLockup")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 26)
                        .accessibilityLabel("磨石工坊 · Mosto Works")
                }
                .opacity(shown ? 0.92 : 0.0)
                .padding(.bottom, 30)
            }
            .padding(.horizontal, 24)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            completeLaunch()
        }
        .onAppear {
            guard !staticPreview else { return }
            if reduceMotion {
                settled = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.42) {
                    completeLaunch()
                }
                return
            }
            UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.45)
            withAnimation(.spring(response: 0.36, dampingFraction: 0.82)) {
                settled = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.90) {
                completeLaunch()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Mosto键盘，磨石工坊出品")
        .accessibilityHint("轻点立即进入应用")
    }

    private func completeLaunch() {
        guard !staticPreview, !finished else { return }
        finished = true
        onFinish()
    }
}

// MARK: - Tab 1: Companion Home (键盘)

private struct CompanionHomeScreen: View {
    @ObservedObject var family: FamilyStageModel
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var status = KeyboardStatusMonitor.shared
    @State private var verifyText = ""
    @State private var typing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                CompanionKeyboardStudioHero(added: status.isAdded, active: status.isActive)

                CompanionSpecStrip()

                CompanionEnableCard(
                    added: status.isAdded,
                    active: status.isActive,
                    persistedVerified: status.isVerified,
                    verifyText: $verifyText,
                    typing: $typing,
                    onVerified: {
                        KeyboardStatus.markVerified()
                        family.celebrateVerification()
                    }
                )

                CompanionCapabilitiesSection()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .background(
            MossOttoStyle.canvas
                .ignoresSafeArea()
                .onTapGesture { typing = false }
        )
        .onAppear { status.refresh() }
        .onChange(of: phase) { nextPhase in
            if nextPhase == .active {
                status.refresh()
            }
        }
    }
}

/// Mature, industrial hardware keyboard craft hero showcasing the live 简洁 (iOS native) & Mosto dual-skin materials.
struct CompanionKeyboardStudioHero: View {
    enum SkinPreset: Int, CaseIterable, Identifiable {
        case plainDay, plainNight, mostoDay, mostoNight
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .plainDay: return "简洁 · 日间"
            case .plainNight: return "简洁 · 深色"
            case .mostoDay: return "Mosto · 日光"
            case .mostoNight: return "Mosto · 夜灯"
            }
        }
        var isPlain: Bool { self == .plainDay || self == .plainNight }
        var isNight: Bool { self == .plainNight || self == .mostoNight }
        var trayBg: Color {
            switch self {
            case .plainDay: return Color(uiColor: MossOttoStyle.hex(0xE4E6EB))
            case .plainNight: return Color(uiColor: MossOttoStyle.hex(0x1A1A1C))
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0xEFEBF6))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0x191625))
            }
        }
        var capTop: Color {
            switch self {
            case .plainDay: return Color(uiColor: MossOttoStyle.hex(0xFFFFFF))
            case .plainNight: return Color(uiColor: MossOttoStyle.hex(0x3B3B3E))
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0xFFFEFC))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0x37314B))
            }
        }
        var capBottom: Color {
            switch self {
            case .plainDay: return Color(uiColor: MossOttoStyle.hex(0xFFFFFF))
            case .plainNight: return Color(uiColor: MossOttoStyle.hex(0x3B3B3E))
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0xF6F3ED))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0x2A253C))
            }
        }
        var fnBg: Color {
            switch self {
            case .plainDay: return Color(uiColor: MossOttoStyle.hex(0xFFFFFF))
            case .plainNight: return Color(uiColor: MossOttoStyle.hex(0x323235))
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0xDFD9EC))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0x1E1B2B))
            }
        }
        var accentTop: Color {
            switch self {
            case .plainDay: return Color(uiColor: MossOttoStyle.hex(0x0066CC))
            case .plainNight: return Color(uiColor: MossOttoStyle.hex(0x0066CC))
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0xE7B54D))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0xE0AB45))
            }
        }
        var accentBottom: Color {
            switch self {
            case .plainDay: return Color(uiColor: MossOttoStyle.hex(0x0066CC))
            case .plainNight: return Color(uiColor: MossOttoStyle.hex(0x0066CC))
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0xD49C31))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0xCA932C))
            }
        }
        var ink: Color {
            switch self {
            case .plainDay: return Color.black
            case .plainNight: return Color.white
            case .mostoDay: return Color(uiColor: MossOttoStyle.hex(0x22193D))
            case .mostoNight: return Color(uiColor: MossOttoStyle.hex(0xF3EDE2))
            }
        }
        var accentInk: Color {
            isPlain ? Color.white : Color(uiColor: MossOttoStyle.hex(0x241748))
        }
        var lipShadow: Color {
            if isPlain { return .clear }
            if isNight { return Color.black.opacity(0.45) }
            return Color(uiColor: MossOttoStyle.hex(0x2B1961, 0.16))
        }
    }

    let added: Bool
    let active: Bool
    private let syncsWithColorScheme: Bool
    @State private var preset: SkinPreset
    @State private var pressedKey: String? = nil
    @Environment(\.colorScheme) private var colorScheme

    init(added: Bool, active: Bool = false, initialPreset: SkinPreset = .plainDay, syncsWithColorScheme: Bool = true) {
        self.added = added
        self.active = active
        self.syncsWithColorScheme = syncsWithColorScheme
        _preset = State(initialValue: initialPreset)
    }

    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat, night: Bool = false) -> CGSize {
        let view = CompanionKeyboardStudioHero(
            added: true,
            initialPreset: night ? .plainNight : .plainDay,
            syncsWithColorScheme: false
        )
        .frame(width: width)
        .environment(\.colorScheme, night ? .dark : .light)
        let r = ImageRenderer(content: view)
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    private let demoCandidates = ["今天", "天气", "下午好", "会议"]
    private let rowKeys = ["Q", "W", "E", "R", "T", "Y", "U"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image("BrandMark")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8.5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                            .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6)
                    )

                VStack(alignment: .leading, spacing: 1) {
                    Text("离线中文输入法")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Text("全拼 · 九宫格 · 可选双拼 · 触点纠错")
                        .font(.caption2)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                }

                Spacer(minLength: 4)

                HStack(spacing: 4) {
                    Circle()
                        .fill((active || added) ? MossOttoStyle.moss : MossOttoStyle.lampAmber)
                        .frame(width: 6, height: 6)
                    Text(active ? "使用中" : (added ? "已就绪" : "待添加"))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle((active || added) ? MossOttoStyle.inkPrimary : MossOttoStyle.lampAmber)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(MossOttoStyle.surfaceMuted))
                .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
            }

            // Miniature live keyboard deck previewing 简洁 (iOS native) & Mosto keycap materials
            VStack(spacing: 7) {
                HStack(spacing: 5) {
                    Text("jintian")
                        .font(.system(size: 11, weight: .semibold, design: preset.isPlain ? .default : .rounded))
                        .foregroundStyle(preset.ink.opacity(0.75))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(preset.isPlain ? preset.ink.opacity(preset.isNight ? 0.12 : 0.065) : preset.fnBg.opacity(0.75)))
                        .fixedSize()
                    ForEach(Array(demoCandidates.enumerated()), id: \.offset) { idx, word in
                        Text(word)
                            .font(.system(size: 13, weight: idx == 0 ? .semibold : .regular, design: preset.isPlain ? .default : .rounded))
                            .foregroundStyle(preset.ink)
                            .padding(.horizontal, idx == 0 ? 7 : 4)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(idx == 0 ? (preset.isPlain ? preset.ink.opacity(preset.isNight ? 0.14 : 0.065) : preset.accentTop.opacity(preset.isNight ? 0.24 : 0.14)) : Color.clear)
                            )
                            .lineLimit(1)
                            .fixedSize(horizontal: idx < 3, vertical: false)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(preset.ink.opacity(0.55))
                        .fixedSize()
                }
                .padding(.horizontal, 4)

                HStack(spacing: 5) {
                    ForEach(rowKeys, id: \.self) { ch in
                        previewKey(label: ch, isFunction: false, isAccent: false)
                    }
                }

                HStack(spacing: 5) {
                    previewKey(label: "123", isFunction: true, isAccent: false, width: 46)
                    previewKey(label: preset.isPlain ? "空格" : "Mosto · 空格", isFunction: false, isAccent: false)
                    previewKey(label: "中", isFunction: true, isAccent: false, width: 36)
                    previewKey(label: "发送", isFunction: false, isAccent: true, width: 58)
                }
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(preset.trayBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(preset.isNight ? Color.white.opacity(0.10) : MossOttoStyle.hairline, lineWidth: 0.7)
            )

            HStack(spacing: 6) {
                ForEach(SkinPreset.allCases) { item in
                    let active = preset == item
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(.easeInOut(duration: 0.18)) { preset = item }
                    } label: {
                        Text(item.title)
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? MossOttoStyle.onViolet : MossOttoStyle.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(
                                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                    .fill(active ? MossOttoStyle.violet : MossOttoStyle.surfaceMuted)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                    .strokeBorder(active ? Color.clear : MossOttoStyle.hairline, lineWidth: 0.6)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(MossOttoStyle.surface)
                .shadow(color: MossOttoStyle.cardShadow(colorScheme), radius: 5, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(MossOttoStyle.cardBorder(colorScheme), lineWidth: 0.65)
        )
        .onAppear {
            if syncsWithColorScheme {
                preset = colorScheme == .dark ? .plainNight : .plainDay
            }
        }
    }

    @ViewBuilder
    private func previewKey(label: String, isFunction: Bool, isAccent: Bool, width: CGFloat? = nil) -> some View {
        let isDown = pressedKey == label
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
            pressedKey = label
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if pressedKey == label { pressedKey = nil }
            }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: preset.isPlain ? 9 : 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isAccent ? [preset.accentTop, preset.accentBottom] : (isFunction ? [preset.fnBg, preset.fnBg] : [preset.capTop, preset.capBottom]),
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .shadow(color: (isDown || preset.isPlain) ? .clear : preset.lipShadow, radius: 0.8, x: 0, y: 1.1)

                Text(label)
                    .font(.system(size: label.count > 2 ? 11.5 : 14.5, weight: isAccent ? .semibold : .medium, design: preset.isPlain ? .default : .rounded))
                    .foregroundStyle(isAccent ? preset.accentInk : preset.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: width == nil ? .infinity : width, minHeight: 34, maxHeight: 34)
            .offset(y: isDown ? 1.0 : 0)
        }
        .buttonStyle(.plain)
    }
}

/// Hardware-grade 3-metric offline authority strip beneath the Home keyboard studio.
struct CompanionSpecStrip: View {
    @Environment(\.colorScheme) private var colorScheme

    private let metrics: [(value: String, label: String)] = [
        ("2.79 万字", "全量汉字字库"),
        ("31.6 万+", "十年精校词典"),
        ("0 KB", "云端联网上传"),
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(metrics.enumerated()), id: \.offset) { idx, item in
                if idx > 0 {
                    Rectangle()
                        .fill(MossOttoStyle.hairline)
                        .frame(width: 0.6, height: 28)
                }
                VStack(spacing: 2) {
                    Text(item.value)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Text(item.label)
                        .font(.caption2)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MossOttoStyle.surface)
                .shadow(color: MossOttoStyle.cardShadow(colorScheme), radius: 4, x: 0, y: 1.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(MossOttoStyle.cardBorder(colorScheme), lineWidth: 0.65)
        )
    }
}

private enum TypingChallenge: Int, CaseIterable, Identifiable {
    case greeting, typo, colloquial, mixed
    var id: Int { rawValue }
    var chip: String {
        switch self {
        case .greeting: return "快速上手"
        case .typo: return "偏键纠错"
        case .colloquial: return "口语简拼"
        case .mixed: return "中英混输"
        }
    }
    var prompt: String {
        switch self {
        case .greeting: return "切换 Mosto键盘，全拼打 nihao 或九宫格输入“你好”"
        case .typo: return "刻意按偏打 jintina，看引擎自动扶正为“今天”"
        case .colloquial: return "打 keainie 或 zouluo，下拉可按音节筛选或长按以词定字"
        case .mixed: return "连续输入 woyongiphone，体验中英免切顺打"
        }
    }
    func isPassed(_ text: String) -> Bool {
        switch self {
        case .greeting: return EnableContent.isVerificationPassed(text)
        case .typo: return text.contains("今天")
        case .colloquial: return text.contains("可爱捏") || text.contains("走咯") || text.contains("哈哈")
        case .mixed: return text.lowercased().contains("iphone")
        }
    }
}

/// Real system-keyboard enablement guidance and interactive native `UITextField` verification (no fake typing sandbox).
struct CompanionEnableCard: View {
    let added: Bool
    var active: Bool = false
    var persistedVerified: Bool = false
    @Binding var verifyText: String
    @Binding var typing: Bool
    var onVerified: () -> Void = {}
    @State private var challenge: TypingChallenge = .greeting

    private var challengePassed: Bool {
        challenge.isPassed(verifyText)
    }

    private var verified: Bool {
        persistedVerified || challengePassed
    }

    var body: some View {
        Card(title: "系统键盘") {
            HStack(spacing: 12) {
                HardwareIconBadge(
                    symbol: (verified || active || added) ? "checkmark.circle.fill" : "keyboard.badge.ellipsis",
                    size: 40,
                    prominent: verified || active || added
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(verified ? "系统键盘已验通" : (active ? "已切换至 Mosto键盘" : (added ? "已添加到系统键盘" : "三步启用 Mosto键盘")))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Text(active ? "当前正使用 Mosto键盘，在下方随意试打即可验通" : (added ? "在任意输入框长按地球键即可切换" : "全拼与九宫格开箱即用 · 设置 › 通用 › 键盘"))
                        .font(.caption)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                }

                Spacer(minLength: 4)

                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link(destination: url) {
                        Text(added ? "系统设置" : "去添加")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(added ? MossOttoStyle.inkPrimary : MossOttoStyle.onViolet)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(added ? MossOttoStyle.surfaceMuted : MossOttoStyle.violet)
                            )
                            .overlay(
                                Capsule().strokeBorder(added ? MossOttoStyle.hairline : Color.clear, lineWidth: 0.7)
                            )
                    }
                    .fixedSize()
                }
            }

            if !added && !active && !verified {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    stepRow(index: "1", text: "打开 系统设置 › 通用 › 键盘 › 键盘")
                    stepRow(index: "2", text: "轻点 添加新键盘，选择 Mosto键盘")
                    stepRow(index: "3", text: "各项开关直接在键盘内设置，随改随生效；不开启“允许完全访问”也能完整打字，开启后仅用于震动与声效")
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("真机键盘验证")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                    Spacer()
                    if challengePassed {
                        Label("本项通过", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(MossOttoStyle.moss)
                    } else if active {
                        Label("Mosto 使用中", systemImage: "checkmark.circle.fill")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(MossOttoStyle.moss)
                    } else if typing {
                        Button("收起键盘") { typing = false }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MossOttoStyle.violet)
                    } else {
                        NavigationLink {
                            EnableScreen()
                        } label: {
                            HStack(spacing: 3) {
                                Text("详细步骤")
                                Image(systemName: "chevron.right")
                            }
                            .font(.caption.weight(.medium))
                            .foregroundStyle(MossOttoStyle.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 6) {
                    ForEach(TypingChallenge.allCases) { item in
                        let selected = challenge == item
                        Button {
                            UISelectionFeedbackGenerator().selectionChanged()
                            challenge = item
                            verifyText = ""
                        } label: {
                            Text(item.chip)
                                .font(.caption2.weight(selected ? .semibold : .medium))
                                .foregroundStyle(selected ? MossOttoStyle.onViolet : MossOttoStyle.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(selected ? MossOttoStyle.violet : MossOttoStyle.surfaceMuted)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .strokeBorder(selected ? Color.clear : MossOttoStyle.hairline, lineWidth: 0.6)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Group {
                    if SnapshotRenderer.requested {
                        Text(challenge.prompt)
                            .font(.subheadline)
                            .foregroundStyle(MossOttoStyle.inkSecondary.opacity(0.85))
                            .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                    } else {
                        HStack(spacing: 8) {
                            KeyboardProbeTextField(
                                placeholder: challenge.prompt,
                                text: $verifyText,
                                isFocused: $typing,
                                onActiveTypingVerified: {
                                    if !persistedVerified {
                                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                                    }
                                    onVerified()
                                }
                            )
                            .frame(minHeight: 34)
                            if !verifyText.isEmpty {
                                Button("清空") {
                                    verifyText = ""
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(MossOttoStyle.violet)
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(MossOttoStyle.canvas)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            (verified || active) ? MossOttoStyle.moss.opacity(0.65) : (typing ? MossOttoStyle.violet.opacity(0.55) : MossOttoStyle.hairline),
                            lineWidth: (typing || verified || active) ? 1.2 : 0.8
                        )
                )
                .onChange(of: challengePassed) { passed in
                    if passed {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                        onVerified()
                    }
                }
            }
        }
    }

    private func stepRow(index: String, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HardwareStepBadge(step: index, size: 18)
            Text(text)
                .font(.caption)
                .foregroundStyle(MossOttoStyle.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Interactive 2x2 Bento capabilities grid overview for Mosto键盘 with quick-jumps into Guide and Privacy.
struct CompanionCapabilitiesSection: View {
    @Environment(\.appNavigation) private var nav

    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat) -> CGSize {
        let r = ImageRenderer(content: CompanionCapabilitiesSection().frame(width: width))
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    struct Item: Identifiable {
        let id: String
        let icon: String
        let tint: Color
        let title: String
        let detail: String
        let linkLabel: String?
    }

    static let items: [Item] = [
        Item(
            id: "schemes",
            icon: "text.magnifyingglass",
            tint: MossOttoStyle.moss,
            title: "精准候选与以词定字",
            detail: "下拉展开按音节筛选，长按词组以词定字。",
            linkLabel: "看技巧"
        ),
        Item(
            id: "gestures",
            icon: "scope",
            tint: MossOttoStyle.ottoIndigo,
            title: "偏键纠错与手势",
            detail: "触点几何自动扶正，空格游标与左划清空。",
            linkLabel: "看手势"
        ),
        Item(
            id: "xiaohe",
            icon: "square.stack.3d.up",
            tint: MossOttoStyle.moss,
            title: "双皮肤与双拼",
            detail: "原生简洁与 Mosto 双皮肤，内置双拼练习。",
            linkLabel: "探双拼"
        ),
        Item(
            id: "offline",
            icon: "lock.shield",
            tint: MossOttoStyle.moss,
            title: "纯本机离线边界",
            detail: "零联网、零读剪贴板，所有词库留在设备。",
            linkLabel: "看承诺"
        ),
    ]

    var body: some View {
        Card(title: "核心能力") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(Self.items) { item in
                    bentoTile(item)
                }
            }
        }
    }

    @ViewBuilder
    private func bentoTile(_ item: Item) -> some View {
        let action: (() -> Void)? = {
            switch item.id {
            case "schemes": return { UISelectionFeedbackGenerator().selectionChanged(); nav?.openGuide(.atlas) }
            case "gestures": return { UISelectionFeedbackGenerator().selectionChanged(); nav?.openGuide(.atlas) }
            case "xiaohe": return { UISelectionFeedbackGenerator().selectionChanged(); nav?.openGuide(.xiaohe) }
            case "offline": return { UISelectionFeedbackGenerator().selectionChanged(); nav?.openAbout() }
            default: return nil
            }
        }()

        let tileContent = VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                HardwareIconBadge(symbol: item.icon, size: 34)
                Spacer(minLength: 4)
                if let linkLabel = item.linkLabel {
                    HStack(spacing: 2) {
                        Text(linkLabel)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(MossOttoStyle.surface))
                    .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
                }
            }

            Text(item.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MossOttoStyle.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            Text(item.detail)
                .font(.caption)
                .foregroundStyle(MossOttoStyle.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MossOttoStyle.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.65)
        )

        if let action {
            Button(action: action) { tileContent }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
        } else {
            tileContent
                .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - Tab 2: Guide (指南 — 输入与手势 & 小鹤双拼)

enum GuideSection: Int, CaseIterable, Identifiable {
    case atlas
    case xiaohe

    var id: Int { rawValue }
    var title: String {
        switch self {
        case .atlas: return "输入与手势"
        case .xiaohe: return "双拼练习"
        }
    }
}

private struct GuideScreen: View {
    @ObservedObject var nav: AppNavigation

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("指南分类", selection: $nav.guideSection) {
                    ForEach(GuideSection.allCases) { sec in
                        Text(sec.title).tag(sec)
                    }
                }
                .pickerStyle(.segmented)

                switch nav.guideSection {
                case .atlas:
                    GestureAtlasContent()
                case .xiaohe:
                    XiaoheGuideContent()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(MossOttoStyle.canvas.ignoresSafeArea())
    }
}

struct GestureAtlasContent: View {
    enum MostoPreviewAction: String, CaseIterable {
        case kaomoji = "双击底栏 Mosto"
        case toggleLight = "长按右上齿轮"
        case openSettings = "按住底栏 Mosto"

        var shortEffect: String {
            switch self {
            case .kaomoji: return "颜文字"
            case .toggleLight: return "换光效"
            case .openSettings: return "开设置"
            }
        }

        var badge: String {
            switch self {
            case .kaomoji: return "(=^･ω･^=)  单击 Mosto 表情 · 双击 200+ 颜文字"
            case .toggleLight: return "长按右上齿轮 0.4s 切换日光 / 夜灯"
            case .openSettings: return "按住底栏 Mosto 0.45s 直达键盘设置"
            }
        }
    }

    @State private var selectedMosto: MostoPreviewAction? = nil
    @State private var mostoBounce = false
    @State private var nightOverride: Bool? = nil
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var previewNight: Bool { nightOverride ?? (colorScheme == .dark) }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Card(title: "全拼与九宫格上手") {
                atlasRow(
                    cap: "ni",
                    title: "全拼整句与简拼",
                    chips: ["nihao → 你好", "nh / bzd 简拼", "中英自然混输"]
                )
                Divider()
                atlasRow(
                    cap: "9键",
                    title: "九宫格全拼单手速打",
                    chips: ["9 键打字与数字", "分类符号同位返回", "切英文自动全键盘"]
                )
            }

            Card(title: "高频核心手势") {
                atlasRow(
                    cap: ",↑。",
                    title: "标点上滑副符号",
                    chips: ["，↑。", "/↑、", "¥↑$", "（↑【】"]
                )
                Divider()
                atlasRow(
                    cap: "123↗",
                    title: "滑键借层与双手和弦",
                    chips: ["按住滑键直出", "松手自动回弹"]
                )
                Divider()
                atlasRow(
                    symbol: "arrow.left.and.right",
                    title: "空格游标与智能跳出",
                    chips: ["左右滑移游标", "括号空格跳出"]
                )
                Divider()
                atlasRow(
                    symbol: "delete.left",
                    title: "左划清空、空闲删词与长按快删",
                    chips: ["组字左划一键清空", "空闲左划删整词 + \u{21A9}\u{FE0E} 撤回", "长按 >1s 逐词快删"]
                )
                Divider()
                atlasRow(
                    cap: "q↑1",
                    title: "首行上滑数字与单手模式",
                    chips: ["首行 q–p 上滑直出 1–0", "84% 竖屏单手左右贴边"]
                )
                Divider()
                atlasRow(
                    symbol: "gearshape",
                    title: "顶栏齿轮与 8 格主控台",
                    chips: ["8 格瓷砖一键切单手 / 纯字母 ABC", "长按齿轮秒切日光夜灯"]
                )
            }

            Card(title: "纠错、英文、心算与短语") {
                atlasRow(
                    symbol: "scope",
                    title: "整句触点纠错",
                    chips: ["偏键自动读准", "空格后 \u{21A9}\u{FE0E} 撤回"]
                )
                Divider()
                atlasRow(
                    cap: "Aa",
                    title: "成熟英文与纯字母模式",
                    chips: ["句首自动大写", "离线下一词联想", "纯字母 ABC 零干预"]
                )
                Divider()
                atlasRow(
                    symbol: "plus.forwardslash.minus",
                    title: "四则心算与相对日期",
                    chips: ["286/4= 空格连算", "下周一 联想日期"]
                )
                Divider()
                atlasRow(
                    symbol: "text.badge.checkmark",
                    title: "系统自定义短语",
                    chips: ["本机读取系统文本替换", "60 秒轻节流零卡顿"]
                )
                Divider()
                atlasRow(
                    cap: "bzd",
                    title: "高频简拼与日常口语",
                    chips: ["hh → 哈哈", "wsm → 为什么", "zouluo → 走咯", "长按候选忘词"]
                )
                Divider()
                atlasRow(
                    symbol: "waveform",
                    title: "原生模糊音（可选）",
                    chips: ["z/zh · c/ch · s/sh · n/l · f/h · r/l", "an/ang · en/eng · in/ing", "键盘设置内开启"]
                )
            }

            Card(title: "底栏 Mosto 超级键与顶栏齿轮") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(uiImage: mostoImage(activePreviewSprite))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 28, height: 28)
                            .scaleEffect((mostoBounce && !reduceMotion) ? 1.16 : 1.0)
                            .onTapGesture(count: 2) { triggerMostoPreview(.kaomoji) }
                            .onTapGesture { triggerMostoPreview(.kaomoji) }
                            .onLongPressGesture(minimumDuration: 0.4) { triggerMostoPreview(.openSettings) }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityLabel("底栏 Mosto 超级键，单击表情，双击颜文字，按住打开设置")

                        Text(selectedMosto?.badge ?? "点按下方动作或左侧 Mosto 预览反馈")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(previewNight ? Color.white.opacity(0.74) : MossOttoStyle.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)

                        Spacer(minLength: 4)

                        Button {
                            triggerMostoPreview(.openSettings)
                        } label: {
                            Image(systemName: previewNight ? "gearshape.fill" : "gearshape")
                                .font(.system(size: 14.5, weight: .regular))
                                .foregroundStyle(
                                    previewNight
                                        ? Color(uiColor: MossOttoStyle.hex(0xE6E8EC))
                                        : MossOttoStyle.inkPrimary
                                )
                                .frame(width: 30, height: 28)
                                .background(
                                    Capsule().fill(
                                        previewNight
                                            ? Color.white.opacity(0.12)
                                            : Color.black.opacity(0.06)
                                    )
                                )
                        }
                        .buttonStyle(.plain)
                        .simultaneousGesture(
                            LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                                triggerMostoPreview(.toggleLight)
                            }
                        )
                        .accessibilityLabel("顶栏齿轮，轻点打开设置，长按切换日光与夜灯")
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(previewNight ? Color(uiColor: MossOttoStyle.hex(0x1D2026)) : Color(uiColor: MossOttoStyle.hex(0xE6E8EC)))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(previewNight ? Color.white.opacity(0.10) : MossOttoStyle.hairline, lineWidth: 0.7)
                    )

                    HStack(spacing: 6) {
                        ForEach(MostoPreviewAction.allCases, id: \.rawValue) { act in
                            mostoActionTile(action: act, effect: act.shortEffect)
                        }
                    }
                }
            }
        }
    }

    private var activePreviewSprite: String {
        if selectedMosto == .openSettings { return "MostoYawn" }
        if previewNight { return "MostoNight" }
        if selectedMosto == .kaomoji { return "MostoBlink" }
        return "Mosto"
    }

    private func triggerMostoPreview(_ action: MostoPreviewAction) {
        let style: UIImpactFeedbackGenerator.FeedbackStyle = action == .openSettings ? .soft : (action == .toggleLight ? .medium : .light)
        UIImpactFeedbackGenerator(style: style).impactOccurred()
        withAnimation(reduceMotion ? .none : .spring(response: 0.24, dampingFraction: 0.65)) {
            if action == .toggleLight { nightOverride = !previewNight }
            selectedMosto = action
            mostoBounce = true
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            withAnimation(.easeOut(duration: 0.14)) {
                mostoBounce = false
            }
        }
    }

    private func mostoActionTile(action: MostoPreviewAction, effect: String) -> some View {
        let active = selectedMosto == action
        return Button {
            triggerMostoPreview(action)
        } label: {
            VStack(spacing: 2) {
                Text(action.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(active ? MossOttoStyle.onViolet : MossOttoStyle.violet)
                Text(effect)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(active ? MossOttoStyle.onViolet : MossOttoStyle.inkPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(active ? MossOttoStyle.violet : MossOttoStyle.surfaceMuted))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func atlasRow(cap: String = "", symbol: String? = nil, title: String, chips: [String]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            MonolithKeycapView(label: cap, symbol: symbol, cornerRadius: 9)
                .frame(width: 58, height: 40)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                WrapLayout(spacing: 5, lineSpacing: 5) {
                    ForEach(chips, id: \.self) { chip in
                        Text(chip)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(MossOttoStyle.inkSecondary)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(MossOttoStyle.surfaceMuted)
                            )
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Tab 3: About & IP Family (关于)

private struct AboutScreen: View {
    @ObservedObject var nav: AppNavigation
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var status = KeyboardStatusMonitor.shared

    var body: some View {
        ScrollView {
            AboutCompanionContent(added: status.isAdded, nav: nav)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .background(MossOttoStyle.canvas.ignoresSafeArea())
        .onAppear { status.refresh() }
        .onChange(of: phase) { nextPhase in
            if nextPhase == .active { status.refresh() }
        }
    }
}

/// Commercial About page highlighting the Mosto Works studio, plain-language privacy promise, and legal docs.
struct AboutCompanionContent: View {
    let added: Bool
    var nav: AppNavigation? = nil
    @Environment(\.colorScheme) private var colorScheme
    @State private var showMostoWebsite = false
    @State private var showMosslingWebsite = false
    @State private var showMosslingStore = false
    @State private var showSupportWebsite = false

    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat) -> CGSize {
        let r = ImageRenderer(content: AboutCompanionContent(added: true).frame(width: width))
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image("BrandMark")
                        .resizable()
                        .scaledToFill()
                        .frame(width: 54, height: 54)
                        .clipShape(RoundedRectangle(cornerRadius: 12.5, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12.5, style: .continuous)
                                .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6)
                        )
                        .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mosto键盘")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(MossOttoStyle.inkPrimary)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Image("MostoWorksMark")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 14, height: 14)
                                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))
                            Text("磨石工坊 · Mosto Works")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(MossOttoStyle.inkSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                    .layoutPriority(1)

                    Spacer(minLength: 4)

                    Button {
                        showMostoWebsite = true
                    } label: {
                        HStack(spacing: 4) {
                            Text("官网")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(MossOttoStyle.surfaceMuted))
                        .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("打开 Mosto键盘 官方网站")
                }

                Divider()

                Text("每天被触碰最多次的交互面，值得与硬件同等级的准度、手势节奏与隐私边界。")
                    .font(.caption)
                    .foregroundStyle(MossOttoStyle.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(MossOttoStyle.surface)
                    .shadow(color: MossOttoStyle.cardShadow(colorScheme), radius: 5, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(MossOttoStyle.cardBorder(colorScheme), lineWidth: 0.65)
            )
            .sheet(isPresented: $showMostoWebsite) {
                MosslingWebsiteSheet(url: URL(string: LegalText.site) ?? MosslingLink.websiteURL)
                    .ignoresSafeArea()
            }

            Card(title: "隐私承诺") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    trustTile(icon: "wifi.slash", tint: MossOttoStyle.moss, title: "全程不联网", subtitle: "零网络请求")
                    trustTile(icon: "doc.on.clipboard", tint: MossOttoStyle.moss, title: "不读剪贴板", subtitle: "也不读通讯录")
                    trustTile(icon: "hand.raised", tint: MossOttoStyle.violet, title: "无需完全访问", subtitle: "不授权照常打字")
                    trustTile(icon: "iphone", tint: MossOttoStyle.ottoIndigo, title: "只留在手机里", subtitle: "随删随清")
                }

                Divider()

                cardLink {
                    PrivacyCommitmentView()
                } label: {
                    aboutRow(
                        icon: "lock.shield",
                        iconColor: MossOttoStyle.moss,
                        title: "本机数据与隐私说明",
                        subtitle: added ? "当前系统键盘已启用 · 独立存放于键盘内" : "启用后可在系统键盘设置内管理学习记录"
                    )
                }
            }

            MostoWorksBrandCard()

            MosslingSisterAppCard(
                onOpenWebsite: { showMosslingWebsite = true },
                onOpenStore: { showMosslingStore = true }
            )
            .sheet(isPresented: $showMosslingWebsite) {
                MosslingWebsiteSheet()
                    .ignoresSafeArea()
            }
            .sheet(isPresented: $showMosslingStore) {
                MosslingAppStoreSheet()
                    .ignoresSafeArea()
            }

            Card(title: "法务与合规") {
                ForEach(Array(LegalText.docs.enumerated()), id: \.element.id) { idx, doc in
                    if idx > 0 { Divider() }
                    cardLink {
                        LegalView(doc: doc)
                    } label: {
                        aboutRow(
                            icon: aboutIcon(doc.id),
                            iconColor: doc.id == "notices" ? MossOttoStyle.moss : MossOttoStyle.inkSecondary,
                            title: doc.title,
                            subtitle: aboutSubtitle(doc.id)
                        )
                    }
                }

                Divider()

                Button {
                    showSupportWebsite = true
                } label: {
                    aboutRow(
                        icon: "questionmark.circle",
                        iconColor: MossOttoStyle.violet,
                        title: "官方支持与联系我们",
                        subtitle: "mostoworks.com/keyboard · support@mostoworks.com"
                    )
                }
                .buttonStyle(.plain)
            }
            .sheet(isPresented: $showSupportWebsite) {
                MosslingWebsiteSheet(url: URL(string: LegalText.supportURL) ?? MosslingLink.websiteURL)
                    .ignoresSafeArea()
            }

            StudioVersionFooter()
        }
    }

    private func trustTile(icon: String, tint: Color, title: String, subtitle: String) -> some View {
        let _ = tint
        return VStack(alignment: .leading, spacing: 7) {
            HardwareIconBadge(symbol: icon, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(MossOttoStyle.inkSecondary)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(MossOttoStyle.canvas))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func cardLink<Dest: View, Label: View>(
        @ViewBuilder destination: () -> Dest,
        @ViewBuilder label: () -> Label
    ) -> some View {
        if SnapshotRenderer.requested {
            label()
        } else {
            NavigationLink(destination: destination(), label: label)
                .buttonStyle(.plain)
        }
    }

    private func aboutRow(icon: String, iconColor: Color, title: String, subtitle: String?) -> some View {
        let _ = iconColor
        return HStack(spacing: 12) {
            HardwareIconBadge(symbol: icon, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(MossOttoStyle.inkSecondary.opacity(0.5))
        }
        .contentShape(Rectangle())
    }
}

/// Restrained editorial creation-story card giving Mosto Keyboard authentic studio depth.
private struct MostoStoryCard: View {
    @State private var expanded = false

    var body: some View {
        Card(title: "创作故事") {
            VStack(alignment: .leading, spacing: 8) {
                Text("为什么从零重写一把纯离线键盘")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                Text("手机上陪伴时间最长的界面，是每天升起数百次的键盘。我们从零打磨触点几何纠错与 28.5 MB 零脏页本机离线引擎，只为把安静、准确与零联网边界还给每一次敲击。")
                    .font(.caption)
                    .foregroundStyle(MossOttoStyle.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if expanded {
                    Text("守在空格键旁的紫色小魔王 Mosto，白天安静守在你的指尖扶正偏键；夜晚回到书桌旁，与同属「磨石工坊 · Mosto Works」的《摸索台灯》一起温柔陪伴。")
                        .font(.caption)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                } label: {
                    HStack(spacing: 4) {
                        Text(expanded ? "收起故事" : "阅读完整故事")
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.violet)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }
}

/// Official 磨石工坊 · Mosto Works master brand identity card (v1.0 Celadon Liquid Glass mark + pure-vector lockup).
struct MostoWorksBrandCard: View {
    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat) -> CGSize {
        let r = ImageRenderer(content: MostoWorksBrandCard().frame(width: width))
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    var body: some View {
        Card(title: "出品厂牌 · 磨石工坊") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Image("MostoWorksLockup")
                        .resizable()
                        .scaledToFit()
                        .frame(height: 36, alignment: .leading)
                        .accessibilityLabel("磨石工坊 · Mosto Works")
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 2)

                Text("独立工具与陪伴软件工坊，坚持纯离线、零追踪与硬件级交互打磨。每一件作品都以真实手感与长期克制为先。")
                    .font(.caption)
                    .foregroundStyle(MossOttoStyle.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 8) {
                    brandWorkChip(title: "Mosto键盘", subtitle: "离线输入法", active: true)
                    brandWorkChip(title: "摸索台灯", subtitle: "亲子夜灯", active: false)
                }
            }
        }
    }

    private func brandWorkChip(title: String, subtitle: String, active: Bool) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(active ? MossOttoStyle.violet : MossOttoStyle.moss)
                .frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(MossOttoStyle.inkSecondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(MossOttoStyle.canvas)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(active ? MossOttoStyle.violet.opacity(0.28) : MossOttoStyle.hairline, lineWidth: 0.65)
        )
        .accessibilityElement(children: .combine)
    }
}

private struct StudioVersionFooter: View {
    private var versionLine: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        return "Mosto键盘 v\(short) · 纯离线零追踪"
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Image("MostoWorksMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 22, height: 22)
                    .clipShape(RoundedRectangle(cornerRadius: 5.5, style: .continuous))
                Text("磨石工坊出品 · Mosto Works")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(MossOttoStyle.inkPrimary.opacity(0.88))
            }
            Text(versionLine)
                .font(.caption2.weight(.medium).monospacedDigit())
                .foregroundStyle(MossOttoStyle.inkSecondary)
            Text("mostoworks.com · support@mostoworks.com")
                .font(.caption2)
                .foregroundStyle(MossOttoStyle.inkSecondary)
            Text("© 2026 磨石工坊 · Mosto Works")
                .font(.caption2)
                .foregroundStyle(MossOttoStyle.inkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }
}

// MARK: - Consumer Privacy Detail & Legal Views

private struct PrivacyCommitmentView: View {
    var body: some View {
        ScrollView {
            PrivacyCommitmentContent()
                .padding(16)
        }
        .background(MossOttoStyle.canvas.ignoresSafeArea())
        .navigationTitle("隐私说明")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyCommitmentContent: View {
    @Environment(\.colorScheme) private var colorScheme

    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat) -> CGSize {
        let r = ImageRenderer(content: PrivacyCommitmentContent().frame(width: width))
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    struct RowItem: Identifiable {
        let id: String
        let icon: String
        let tint: Color
        let title: String
        let detail: String
    }

    static let items: [RowItem] = [
        RowItem(
            id: "local-only",
            icon: "cpu",
            tint: MossOttoStyle.violet,
            title: "全部计算都在手机本地完成",
            detail: "词库和语料模型直接随应用安装在设备里，不依赖云端，也不接入第三方大模型。"
        ),
        RowItem(
            id: "independent",
            icon: "lock.shield",
            tint: MossOttoStyle.moss,
            title: "键盘与伴侣应用彼此独立",
            detail: "系统键盘的学习记录与偏好仅存放在键盘扩展自己的本机空间，伴侣应用仅保存键盘验证状态，绝不跨应用读取输入内容。"
        ),
        RowItem(
            id: "full-access",
            icon: "hand.raised",
            tint: MossOttoStyle.ottoIndigo,
            title: "“允许完全访问”只用于声效与震动",
            detail: "不开启也能使用全部全拼、九宫格、双拼与自动纠错功能；开启后也绝不联网或读取剪贴板，系统文本替换仅在内存中按需匹配。"
        ),
        RowItem(
            id: "clear-anytime",
            icon: "trash",
            tint: MossOttoStyle.ottoIndigo,
            title: "随时可一键清空",
            detail: "你可以在系统键盘内打开设置，前往“控制台 › 更多 › 本机词库”一键清空已学词语与触点习惯，或卸载应用彻底移除。"
        ),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                HardwareIconBadge(symbol: "checkmark.shield.fill", size: 42, prominent: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("零数据收集 · 零联网请求")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Text("不联网、不读取剪贴板，与 App Store 隐私声明一致")
                        .font(.caption)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(MossOttoStyle.surface)
                    .shadow(color: MossOttoStyle.cardShadow(colorScheme), radius: 5, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(MossOttoStyle.cardBorder(colorScheme), lineWidth: 0.65)
            )

            Card(title: "你的输入只属于你自己") {
                ForEach(Array(Self.items.enumerated()), id: \.element.id) { idx, item in
                    if idx > 0 { Divider() }
                    HStack(alignment: .top, spacing: 12) {
                        HardwareIconBadge(symbol: item.icon, size: 34)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(MossOttoStyle.inkPrimary)
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(MossOttoStyle.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }
}

struct LegalView: View {
    let doc: LegalText.Doc

    @MainActor
    static func renderSnapshotSizeForTests(docId: String, width: CGFloat, night: Bool = false) -> CGSize {
        guard let doc = LegalText.docs.first(where: { $0.id == docId }) else { return .zero }
        let view = LegalDocumentContent(doc: doc)
            .padding(16)
            .frame(width: width)
            .background(MossOttoStyle.canvas)
            .environment(\.colorScheme, night ? .dark : .light)
        let r = ImageRenderer(content: view)
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    var body: some View {
        ScrollView {
            LegalDocumentContent(doc: doc)
                .padding(16)
        }
        .background(MossOttoStyle.canvas.ignoresSafeArea())
        .navigationTitle(doc.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Executive structured document renderer for Privacy, Terms, and Open-Source Notices (shared with CI snapshots).
struct LegalDocumentContent: View {
    let doc: LegalText.Doc
    @State private var expandedLicenses: Set<String> = []
    @Environment(\.colorScheme) private var colorScheme

    private var allLicensesExpanded: Bool {
        expandedLicenses.count == LegalText.noticeComponents.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    HardwareIconBadge(symbol: aboutIcon(doc.id), size: 36, prominent: true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(doc.title)
                            .font(.headline)
                            .foregroundStyle(MossOttoStyle.inkPrimary)
                        Text("生效日期：\(LegalText.effective)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(MossOttoStyle.inkSecondary)
                    }
                    Spacer(minLength: 0)
                }

                if doc.id == "notices" {
                    HStack(spacing: 6) {
                        metaChip("\(LegalText.noticeComponents.count) 项宽松许可开放数据")
                        metaChip("0 传染性开源协议")
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(MossOttoStyle.surface)
                    .shadow(color: MossOttoStyle.cardShadow(colorScheme), radius: 5, x: 0, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(MossOttoStyle.cardBorder(colorScheme), lineWidth: 0.65)
            )

            ForEach(Array(doc.sections.enumerated()), id: \.offset) { secIdx, section in
                if doc.id == "notices" && secIdx == 0 {
                    Card(title: section.0) {
                        if case .text(let intro) = section.1.first {
                            Text(intro)
                                .font(.caption)
                                .lineSpacing(3)
                                .foregroundStyle(MossOttoStyle.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(spacing: 10) {
                            ForEach(LegalText.noticeComponents) { comp in
                                noticeComponentCard(comp)
                            }
                        }

                        if case .text(let outro) = section.1.last {
                            Text(outro)
                                .font(.caption2)
                                .lineSpacing(2.5)
                                .foregroundStyle(MossOttoStyle.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else if doc.id == "notices" && secIdx == 1 {
                    Card(title: section.0) {
                        HStack(alignment: .center, spacing: 8) {
                            Text("完整保留全部 6 项内置开放数据的原始版权与许可全文，点击任意条目展开查阅。")
                                .font(.caption)
                                .lineSpacing(2.5)
                                .foregroundStyle(MossOttoStyle.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Button {
                                UISelectionFeedbackGenerator().selectionChanged()
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    if allLicensesExpanded {
                                        expandedLicenses.removeAll()
                                    } else {
                                        expandedLicenses = Set(LegalText.noticeComponents.map(\.id))
                                    }
                                }
                            } label: {
                                Text(allLicensesExpanded ? "收起全部" : "展开全部")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(MossOttoStyle.inkPrimary)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(MossOttoStyle.surfaceMuted))
                                    .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
                            }
                            .buttonStyle(.plain)
                            .fixedSize()
                        }

                        VStack(spacing: 8) {
                            ForEach(Array(LegalText.noticeComponents.enumerated()), id: \.element.id) { idx, comp in
                                verbatimLicenseDrawer(index: idx + 1, comp: comp)
                            }
                        }
                    }
                } else {
                    Card(title: section.0) {
                        ForEach(Array(section.1.enumerated()), id: \.offset) { _, item in
                            switch item {
                            case .text(let t):
                                Text(t)
                                    .font(.subheadline)
                                    .lineSpacing(3)
                                    .foregroundStyle(MossOttoStyle.inkPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            case .bullets(let list):
                                VStack(alignment: .leading, spacing: 9) {
                                    ForEach(Array(list.enumerated()), id: \.offset) { _, b in
                                        structuredBulletRow(b)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            if !doc.actions.isEmpty {
                Card(title: "相关链接与支持") {
                    ForEach(Array(doc.actions.enumerated()), id: \.offset) { idx, action in
                        if idx > 0 { Divider() }
                        if let url = URL(string: action.url) {
                            Link(destination: url) {
                                HStack(spacing: 12) {
                                    HardwareIconBadge(
                                        symbol: action.url.contains("apps.apple.com") ? "arrow.up.right.square" : "safari",
                                        size: 34
                                    )
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(action.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(MossOttoStyle.inkPrimary)
                                        Text(action.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(MossOttoStyle.inkSecondary)
                                    }
                                    Spacer(minLength: 4)
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundStyle(MossOttoStyle.inkPrimary)
                                        .frame(width: 24, height: 24)
                                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(MossOttoStyle.surfaceMuted))
                                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            StudioVersionFooter()
        }
    }

    private func metaChip(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(MossOttoStyle.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(MossOttoStyle.surfaceMuted))
            .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
    }

    private func noticeComponentCard(_ comp: LegalText.NoticeComponent) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(comp.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Text("\(comp.packageName) · 作者 \(comp.author)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Text(comp.licenseTag)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(MossOttoStyle.surface))
                    .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.65))
                    .fixedSize()
            }

            Text(comp.summary)
                .font(.caption)
                .lineSpacing(2.5)
                .foregroundStyle(MossOttoStyle.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if let srcURL = URL(string: comp.sourceURL) {
                    Link(destination: srcURL) {
                        HStack(spacing: 3) {
                            Text("源码仓库")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(MossOttoStyle.surface))
                        .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                }
                if let licURL = URL(string: comp.licenseURL) {
                    Link(destination: licURL) {
                        HStack(spacing: 3) {
                            Text("许可条款")
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .bold))
                        }
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(MossOttoStyle.surface))
                        .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(MossOttoStyle.canvas))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(MossOttoStyle.hairline, lineWidth: 0.65))
    }

    private func verbatimLicenseDrawer(index: Int, comp: LegalText.NoticeComponent) -> some View {
        let isOpen = expandedLicenses.contains(comp.id)
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                UISelectionFeedbackGenerator().selectionChanged()
                withAnimation(.easeInOut(duration: 0.18)) {
                    if isOpen {
                        expandedLicenses.remove(comp.id)
                    } else {
                        expandedLicenses.insert(comp.id)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    HardwareStepBadge(step: "\(index)", size: 20)
                    Text(comp.packageName)
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    Text(comp.licenseTag)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                        .fixedSize()
                    Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isOpen {
                Divider()
                    .padding(.horizontal, 11)
                Text(comp.verbatimLicense)
                    .font(.system(size: 11, design: .monospaced))
                    .lineSpacing(2)
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(MossOttoStyle.surface)
            }
        }
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(MossOttoStyle.canvas))
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(MossOttoStyle.hairline, lineWidth: 0.65))
    }

    @ViewBuilder
    private func structuredBulletRow(_ raw: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(MossOttoStyle.inkSecondary.opacity(0.65))
                .frame(width: 5, height: 5)
                .padding(.top, 7)

            if let colon = raw.firstIndex(of: "：") {
                let lead = String(raw[..<colon])
                let rest = String(raw[raw.index(after: colon)...])
                if !lead.isEmpty && lead.count <= 16 && !lead.contains("http") {
                    (Text(lead + "：").font(.subheadline.weight(.semibold)).foregroundColor(MossOttoStyle.inkPrimary)
                     + Text(rest).font(.subheadline).foregroundColor(MossOttoStyle.inkSecondary))
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(raw)
                        .font(.subheadline)
                        .lineSpacing(3)
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(raw)
                    .font(.subheadline)
                    .lineSpacing(3)
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}


// MARK: - R96: Sister App Cross-Promotion — 摸索台灯 (Mossling, Apple ID 6825856138)

enum MosslingLink {
    static let appleID: Int = 6825856138
    static let bundleID: String = "app.mossling"
    static let appStoreURL = URL(string: "https://apps.apple.com/app/id6825856138")!
    static let studioURL = URL(string: "https://mostoworks.com/")!
    static let websiteURL = URL(string: "https://mostoworks.com/mossotto.html")!
}

/// Restrained, editorial sister-app card for 摸索台灯 (Moss & Otto 0-3y parenting companion).
struct MosslingSisterAppCard: View {
    var onOpenWebsite: () -> Void = {}
    var onOpenStore: () -> Void = {}

    @MainActor
    static func renderSnapshotSizeForTests(width: CGFloat) -> CGSize {
        let r = ImageRenderer(content: MosslingSisterAppCard().frame(width: width))
        r.scale = 2.0
        return r.uiImage?.size ?? .zero
    }

    var body: some View {
        Card(title: "同门作品") {
            HStack(spacing: 12) {
                Image("MosslingAppIcon")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .clipShape(RoundedRectangle(cornerRadius: 10.5, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                            .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.6)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text("摸索台灯")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                        .lineLimit(1)
                    Text("0–3 岁离线亲子夜灯")
                        .font(.caption)
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    Button(action: onOpenWebsite) {
                        Text("官网")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MossOttoStyle.inkPrimary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(MossOttoStyle.surfaceMuted))
                            .overlay(Capsule().strokeBorder(MossOttoStyle.hairline, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("打开摸索台灯官网")

                    Button(action: onOpenStore) {
                        Text("商店")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MossOttoStyle.onViolet)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(MossOttoStyle.violet))
                    }
                    .buttonStyle(.plain)
                    .fixedSize()
                    .accessibilityLabel("在 App Store 打开摸索台灯")
                }
            }
        }
    }
}

/// Native in-app Safari sheet presenting the official OTTOSSOM / 摸索台灯 website.
struct MosslingWebsiteSheet: UIViewControllerRepresentable {
    var url: URL = MosslingLink.websiteURL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let cfg = SFSafariViewController.Configuration()
        cfg.entersReaderIfAvailable = false
        let vc = SFSafariViewController(url: url, configuration: cfg)
        vc.preferredControlTintColor = UIColor(MossOttoStyle.violet)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

/// Native in-app App Store product card (`SKStoreProductViewController`) for 摸索台灯 (Apple ID 6825856138).
struct MosslingAppStoreSheet: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> SKStoreProductViewController {
        let vc = SKStoreProductViewController()
        vc.delegate = context.coordinator
        vc.loadProduct(withParameters: [SKStoreProductParameterITunesItemIdentifier: NSNumber(value: MosslingLink.appleID)]) { ok, _ in
            if !ok {
                DispatchQueue.main.async {
                    guard !context.coordinator.didDismiss else { return }
                    context.coordinator.didDismiss = true
                    context.coordinator.dismiss()
                    UIApplication.shared.open(MosslingLink.appStoreURL)
                }
            }
        }
        return vc
    }

    func updateUIViewController(_ uiViewController: SKStoreProductViewController, context: Context) {}

    static func dismantleUIViewController(_ uiViewController: SKStoreProductViewController, coordinator: Coordinator) {
        coordinator.didDismiss = true
    }

    final class Coordinator: NSObject, SKStoreProductViewControllerDelegate {
        let dismiss: DismissAction
        var didDismiss = false
        init(dismiss: DismissAction) { self.dismiss = dismiss }
        func productViewControllerDidFinish(_ viewController: SKStoreProductViewController) {
            didDismiss = true
            dismiss()
        }
    }
}
