import Combine
import SwiftUI
import UIKit

/// System keyboard activation status & live verification screen styled with industrial hardware surfaces.
struct EnableScreen: View {
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var status = KeyboardStatusMonitor.shared
    @State private var text = ""
    @State private var typing = false

    var body: some View {
        ScrollView {
            EnableContent(
                added: status.isAdded,
                active: status.isActive,
                persistedVerified: status.isVerified,
                text: $text,
                typing: $typing
            )
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        }
        .background(MossOttoStyle.canvas.ignoresSafeArea().onTapGesture { typing = false })
        .navigationTitle("启用系统键盘")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { status.refresh() }
        .onChange(of: phase) { p in if p == .active { status.refresh() } }
    }
}

enum EnablePalette {
    static func violet(dark: Bool) -> UIColor {
        dark ? MossOttoStyle.hex(0xE6E8EC) : MossOttoStyle.hex(0x1C2026)
    }

    static func moss(dark: Bool) -> UIColor {
        dark ? MossOttoStyle.hex(0xDCE0E6) : MossOttoStyle.hex(0x232830)
    }

    static func amber(dark: Bool) -> UIColor {
        dark ? MossOttoStyle.hex(0xC4AE88) : MossOttoStyle.hex(0x6C5A3C)
    }
}

/// Shared non-scrolling content tree so live screen and CI snapshot renderer share one layout.
struct EnableContent: View {
    let added: Bool
    var active: Bool = false
    var persistedVerified: Bool = false
    @Binding var text: String
    @Binding var typing: Bool

    static func isVerificationPassed(_ text: String) -> Bool {
        text.contains("你好")
    }

    private var textPassed: Bool {
        Self.isVerificationPassed(text)
    }

    private var verified: Bool {
        persistedVerified || textPassed
    }

    var body: some View {
        VStack(spacing: 16) {
            EnableStatusHero(added: added, active: active, verified: verified)

            VStack(spacing: 10) {
                EnableStepRow(step: 1, title: "打开设置", detail: "设置 › 通用 › 键盘 › 键盘", art: .settings)
                EnableStepRow(step: 2, title: "添加 Mosto", detail: "添加新键盘 › 选中 Mosto键盘", art: .add)
                EnableStepRow(step: 3, title: "地球键切换", detail: "长按地球键切换；各项开关直接在键盘内设置，不开完全访问照常打字", art: .globe)
            }

            if let url = URL(string: UIApplication.openSettingsURLString) {
                Link(destination: url) {
                    HStack(spacing: 8) {
                        Text(added ? "前往系统设置管理键盘" : "打开系统设置去添加")
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "arrow.up.right")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(MossOttoStyle.onViolet)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(MossOttoStyle.violet))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("真机键盘验证区")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(MossOttoStyle.inkSecondary)
                    Spacer()
                    if verified {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("验通成功")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(MossOttoStyle.moss)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(MossOttoStyle.moss.opacity(0.14)))
                    } else if active {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 11, weight: .bold))
                            Text("已切换至 Mosto键盘")
                                .font(.caption2.weight(.bold))
                        }
                        .foregroundStyle(MossOttoStyle.moss)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(MossOttoStyle.moss.opacity(0.14)))
                    } else if typing {
                        Button("收起键盘") { typing = false }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MossOttoStyle.violet)
                    } else {
                        Text(added ? "目标：你好" : "添加后可验证")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(added ? MossOttoStyle.violet : MossOttoStyle.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(added ? MossOttoStyle.violet.opacity(0.12) : MossOttoStyle.surfaceMuted))
                    }
                }
                Group {
                    if SnapshotRenderer.requested {
                        Text("全拼打 nihao 或九宫格输入“你好”")
                            .font(.subheadline)
                            .foregroundStyle(MossOttoStyle.inkSecondary.opacity(0.85))
                            .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
                    } else {
                        KeyboardProbeTextField(
                            placeholder: "全拼打 nihao 或九宫格输入“你好”",
                            text: $text,
                            isFocused: $typing,
                            onActiveTypingVerified: {
                                KeyboardStatusMonitor.shared.markVerified()
                            }
                        )
                        .frame(minHeight: 38)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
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
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(MossOttoStyle.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder((verified || active) ? MossOttoStyle.moss.opacity(0.65) : MossOttoStyle.hairline, lineWidth: (verified || active) ? 1.1 : 0.5)
            )
            .onChange(of: textPassed) { ok in
                if ok {
                    KeyboardStatus.markVerified()
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
            }

            HStack(spacing: 6) {
                Image("MostoWorksMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text("磨石工坊 · Mosto Works · 纯离线输入")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(MossOttoStyle.inkSecondary)
            }
            .padding(.top, 2)
        }
    }
}

enum KeyboardStatus {
    static let verifiedKey = "mosto.companion.keyboardVerified"
    static let switchedKey = "mosto.companion.keyboardSwitched"

    /// Dynamically discovers bundled keyboard extension bundle identifiers (e.g. `app.mossling.keyboard.ext`).
    static var extensionBundleIdentifiers: [String] {
        let fromPlugIns: [String] = Bundle.main.builtInPlugInsURL.flatMap { url in
            (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil))?
                .compactMap { Bundle(url: $0)?.bundleIdentifier }
        } ?? []
        if !fromPlugIns.isEmpty { return fromPlugIns }
        let appId = Bundle.main.bundleIdentifier ?? "app.mossling.keyboard"
        return [appId + ".ext"]
    }

    /// Matches either bare bundle IDs (`app.mossling.keyboard.ext`) or layout-qualified identifiers (`app.mossling.keyboard.ext@sw=...`).
    static func matchesExtensionId(_ raw: String, extIds: [String] = extensionBundleIdentifiers) -> Bool {
        extIds.contains { id in
            raw == id || raw.hasPrefix(id + "@") || raw.hasPrefix(id + ".") || raw.contains(id)
        }
    }

    /// Public-API `UITextInputMode` matcher using `<NSSecureCoding>` archiving (`NSKeyedArchiver`) without private KVC selectors.
    static func matchesExtension(_ mode: UITextInputMode, extIds: [String] = extensionBundleIdentifiers) -> Bool {
        let desc = String(describing: mode)
        if matchesExtensionId(desc, extIds: extIds) { return true }
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(mode, forKey: NSKeyedArchiveRootObjectKey)
        archiver.finishEncoding()
        let data = archiver.encodedData
        if extIds.contains(where: { data.range(of: Data($0.utf8)) != nil }) {
            return true
        }
        return false
    }

    /// Reads the container's standard defaults keyboard list (`AppleKeyboards`), if readable on the current OS.
    static func appleKeyboardsList(defaults: UserDefaults = .standard) -> [String]? {
        if let list = defaults.object(forKey: "AppleKeyboards") as? [String], !list.isEmpty {
            return list
        }
        if let list = defaults.dictionaryRepresentation()["AppleKeyboards"] as? [String], !list.isEmpty {
            return list
        }
        return nil
    }

    /// Pure status evaluator used by both `KeyboardStatusMonitor` and unit tests.
    static func evaluateEnabled(
        appleKeyboards: [String]?,
        inActiveModes: Bool,
        isSwitchedNow: Bool,
        persistedSwitched: Bool,
        persistedVerified: Bool,
        extIds: [String] = extensionBundleIdentifiers
    ) -> Bool {
        if inActiveModes || isSwitchedNow { return true }
        if let list = appleKeyboards, !list.isEmpty {
            return list.contains { matchesExtensionId($0, extIds: extIds) }
        }
        return persistedSwitched || persistedVerified
    }

    @MainActor
    static func isAdded() -> Bool {
        KeyboardStatusMonitor.shared.refresh()
        return KeyboardStatusMonitor.shared.isAdded
    }

    @MainActor
    static func markVerified() {
        KeyboardStatusMonitor.shared.markVerified()
    }
}

/// Real-time keyboard status observer reacting to Settings return (`didBecomeActive`) and Globe-key switches (`currentInputModeDidChangeNotification`).
@MainActor
final class KeyboardStatusMonitor: ObservableObject {
    static let shared = KeyboardStatusMonitor()

    @Published private(set) var isAdded: Bool = false
    @Published private(set) var isActive: Bool = false
    @Published private(set) var isVerified: Bool = false

    private var cancellables = Set<AnyCancellable>()
    private weak var lastResponderMode: UITextInputMode?

    private init() {
        isVerified = UserDefaults.standard.bool(forKey: KeyboardStatus.verifiedKey)
        refresh()

        let nc = NotificationCenter.default
        nc.publisher(for: UIApplication.didBecomeActiveNotification)
            .sink { [weak self] _ in
                self?.refreshWithDelayedRetries()
            }
            .store(in: &cancellables)

        nc.publisher(for: UIApplication.willEnterForegroundNotification)
            .sink { [weak self] _ in
                self?.refresh()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                    self?.refresh()
                }
            }
            .store(in: &cancellables)

        nc.publisher(for: UITextInputMode.currentInputModeDidChangeNotification)
            .sink { [weak self] note in
                let mode = note.object as? UITextInputMode
                self?.reportResponderInputMode(mode)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.refresh(currentResponderMode: mode)
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    self?.refresh()
                }
            }
            .store(in: &cancellables)
    }

    private func refreshWithDelayedRetries() {
        refresh()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            self?.refresh()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) { [weak self] in
            self?.refresh()
        }
    }

    func reportResponderInputMode(_ mode: UITextInputMode?) {
        if let mode { lastResponderMode = mode }
        let matched = mode.map { KeyboardStatus.matchesExtension($0) } ?? false
        if matched {
            let wasActive = isActive
            isActive = true
            isAdded = true
            UserDefaults.standard.set(true, forKey: KeyboardStatus.switchedKey)
            if !wasActive {
                UISelectionFeedbackGenerator().selectionChanged()
            }
        } else if mode != nil {
            isActive = false
            refresh()
        }
    }

    func markVerified() {
        UserDefaults.standard.set(true, forKey: KeyboardStatus.verifiedKey)
        UserDefaults.standard.set(true, forKey: KeyboardStatus.switchedKey)
        isVerified = true
        isAdded = true
    }

    func refresh(currentResponderMode: UITextInputMode? = nil) {
        let extIds = KeyboardStatus.extensionBundleIdentifiers
        let activeModes = UITextInputMode.activeInputModes
        let inActiveModes = activeModes.contains { KeyboardStatus.matchesExtension($0, extIds: extIds) }
        let modeToCheck = currentResponderMode ?? lastResponderMode
        let switchedNow = modeToCheck.map { KeyboardStatus.matchesExtension($0, extIds: extIds) } ?? false
        let appleList = KeyboardStatus.appleKeyboardsList()
        let persistedSwitched = UserDefaults.standard.bool(forKey: KeyboardStatus.switchedKey)
        let persistedVerified = UserDefaults.standard.bool(forKey: KeyboardStatus.verifiedKey)

        let enabled = KeyboardStatus.evaluateEnabled(
            appleKeyboards: appleList,
            inActiveModes: inActiveModes,
            isSwitchedNow: switchedNow,
            persistedSwitched: persistedSwitched,
            persistedVerified: persistedVerified,
            extIds: extIds
        )

        // If `AppleKeyboards` is readable and explicitly no longer contains our extension, clear stale cached flags.
        if let appleList, !appleList.isEmpty, !enabled {
            if persistedVerified || persistedSwitched {
                UserDefaults.standard.set(false, forKey: KeyboardStatus.verifiedKey)
                UserDefaults.standard.set(false, forKey: KeyboardStatus.switchedKey)
            }
            isVerified = false
            isActive = false
            isAdded = false
            return
        }

        isAdded = enabled
        if switchedNow {
            isActive = true
            UserDefaults.standard.set(true, forKey: KeyboardStatus.switchedKey)
        } else if currentResponderMode != nil {
            isActive = false
        }
        isVerified = persistedVerified
    }
}

/// Native `UITextField` wrapper that inspects `UIResponder.textInputMode` live when focused or switched via the Globe key.
struct KeyboardProbeTextField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    @Binding var isFocused: Bool
    var onActiveTypingVerified: () -> Void = {}

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> ProbeUITextField {
        let tf = ProbeUITextField()
        tf.placeholder = placeholder
        tf.font = UIFont.preferredFont(forTextStyle: .subheadline)
        tf.textColor = UIColor(MossOttoStyle.inkPrimary)
        tf.returnKeyType = .done
        tf.autocorrectionType = .no
        tf.spellCheckingType = .no
        tf.clearButtonMode = .never
        tf.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tf.setContentHuggingPriority(.defaultLow, for: .horizontal)
        tf.delegate = context.coordinator
        tf.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        tf.onInputModeChanged = { mode in
            Task { @MainActor in
                KeyboardStatusMonitor.shared.reportResponderInputMode(mode)
            }
        }
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 40))
        bar.sizeToFit()
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let done = UIBarButtonItem(title: "收起", style: .done, target: context.coordinator, action: #selector(Coordinator.dismissKeyboard))
        bar.items = [flex, done]
        tf.inputAccessoryView = bar
        context.coordinator.textField = tf
        return tf
    }

    func updateUIView(_ uiView: ProbeUITextField, context: Context) {
        context.coordinator.parent = self
        if uiView.placeholder != placeholder {
            uiView.placeholder = placeholder
        }
        uiView.textColor = UIColor(MossOttoStyle.inkPrimary)
        if uiView.markedTextRange == nil && uiView.text != text {
            uiView.text = text
        }
        if !isFocused && uiView.isFirstResponder {
            uiView.resignFirstResponder()
        } else if isFocused && !uiView.isFirstResponder && uiView.window != nil {
            _ = uiView.becomeFirstResponder()
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: KeyboardProbeTextField
        weak var textField: ProbeUITextField?

        init(_ parent: KeyboardProbeTextField) {
            self.parent = parent
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            if !parent.isFocused {
                DispatchQueue.main.async { self.parent.isFocused = true }
            }
            let mode = textField.textInputMode
            Task { @MainActor in
                KeyboardStatusMonitor.shared.reportResponderInputMode(mode)
            }
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            if parent.isFocused {
                DispatchQueue.main.async { self.parent.isFocused = false }
            }
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }

        @objc func dismissKeyboard() {
            textField?.resignFirstResponder()
        }

        @objc func editingChanged(_ textField: UITextField) {
            let mode = textField.textInputMode
            let current = textField.text ?? ""
            let isCommitted = textField.markedTextRange == nil
            if isCommitted && parent.text != current {
                parent.text = current
            }
            Task { @MainActor in
                KeyboardStatusMonitor.shared.reportResponderInputMode(mode)
                if isCommitted && KeyboardStatusMonitor.shared.isActive {
                    let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    let hasCJK = trimmed.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF }
                    if hasCJK || trimmed.count >= 2 {
                        self.parent.onActiveTypingVerified()
                    }
                }
            }
        }
    }
}

final class ProbeUITextField: UITextField {
    var onInputModeChanged: ((UITextInputMode?) -> Void)?
    private var modeObserver: NSObjectProtocol?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil && modeObserver == nil {
            modeObserver = NotificationCenter.default.addObserver(
                forName: UITextInputMode.currentInputModeDidChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                guard let self, self.isFirstResponder else { return }
                self.onInputModeChanged?(self.textInputMode)
            }
        } else if window == nil, let obs = modeObserver {
            NotificationCenter.default.removeObserver(obs)
            modeObserver = nil
        }
    }

    deinit {
        if let obs = modeObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {
            onInputModeChanged?(textInputMode)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, self.isFirstResponder else { return }
                self.onInputModeChanged?(self.textInputMode)
            }
        }
        return ok
    }
}

private struct EnableStatusHero: View {
    let added: Bool
    var active: Bool = false
    let verified: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let violet = Color(uiColor: EnablePalette.violet(dark: dark))
        let green = Color(uiColor: EnablePalette.moss(dark: dark))
        let stage = verified ? 3 : (active ? 2 : (added ? 1 : 0))

        HStack(spacing: 12) {
            ZStack {
                let accent = (added || active || verified) ? green : violet
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.opacity(dark ? 0.20 : 0.14))
                    .frame(width: 44, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(accent.opacity(0.45), lineWidth: 1)
                    )
                Image(systemName: (added || active || verified) ? "checkmark.circle.fill" : "keyboard")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(verified ? "Mosto键盘已验通" : (active ? "已切换至 Mosto键盘" : (added ? "已添加 · 请切换试打" : "三步启用 Mosto键盘")))
                        .font(.headline)
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { idx in
                            let lit = idx < stage
                            Capsule()
                                .fill(lit ? (verified || active ? MossOttoStyle.moss : MossOttoStyle.violet) : MossOttoStyle.inkSecondary.opacity(0.24))
                                .frame(width: 14, height: 4.5)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("启用进度")
                    .accessibilityValue(verified ? "已验通" : (active ? "已切换" : (added ? "已添加待切换" : "待添加")))
                }
                HStack(spacing: 6) {
                    statusChip(icon: "lock.fill", text: "纯离线")
                    statusChip(icon: added ? "globe" : "gearshape", text: active ? "当前键盘已就绪" : (added ? "长按地球键切换" : "按住表情键调控制台"))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(MossOttoStyle.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.5)
        )
    }

    private func statusChip(icon: String, text: String) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(MossOttoStyle.violet)
            Text(text)
                .font(.caption2.weight(.medium))
                .foregroundStyle(MossOttoStyle.inkSecondary)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(MossOttoStyle.surfaceMuted))
    }
}

private enum StepArtKind { case settings, add, globe }

private struct EnableStepRow: View {
    let step: Int
    let title: String
    let detail: String
    let art: StepArtKind
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let violet = Color(uiColor: EnablePalette.violet(dark: dark))
        let steel = MossOttoStyle.ottoIndigo
        let tint: Color = art == .globe ? steel : violet
        let symbolName: String = {
            switch art {
            case .settings: return "gearshape.fill"
            case .add: return "plus.circle.fill"
            case .globe: return "globe"
            }
        }()
        HStack(spacing: 12) {
            Image(systemName: symbolName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(tint.opacity(dark ? 0.20 : 0.12)))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(step). \(title)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(MossOttoStyle.inkPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(MossOttoStyle.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(MossOttoStyle.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(MossOttoStyle.hairline, lineWidth: 0.5)
        )
    }
}
