import SwiftUI

/// System keyboard activation status & live verification screen styled with OTTOSSOM ceramic surfaces.
struct EnableScreen: View {
    @Environment(\.scenePhase) private var phase
    @State private var added = KeyboardStatus.isAdded()
    @State private var text = ""
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            EnableContent(added: added, text: $text, typing: $typing)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
        }
        .background(MossOttoStyle.canvas.ignoresSafeArea().onTapGesture { typing = false })
        .navigationTitle("启用系统键盘")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("收起") { typing = false }.fontWeight(.semibold)
            }
        }
        .onChange(of: phase) { p in if p == .active { added = KeyboardStatus.isAdded() } }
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
    @Binding var text: String
    var typing: FocusState<Bool>.Binding

    static func isVerificationPassed(_ text: String) -> Bool {
        text.contains("你好")
    }

    private var verified: Bool {
        Self.isVerificationPassed(text)
    }

    var body: some View {
        VStack(spacing: 16) {
            EnableStatusHero(added: added, verified: verified)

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
                    } else if typing.wrappedValue {
                        Button("收起键盘") { typing.wrappedValue = false }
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
                        Text("全拼输入 nihao 或切换九宫格打一句“你好”试试")
                            .font(.subheadline)
                            .foregroundStyle(MossOttoStyle.inkSecondary.opacity(0.68))
                            .frame(maxWidth: .infinity, minHeight: 38, alignment: .topLeading)
                    } else {
                        TextField("全拼输入 nihao 或切换九宫格打一句“你好”试试", text: $text, axis: .vertical)
                            .lineLimit(2...4)
                            .focused(typing)
                            .font(.subheadline)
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
                            verified ? MossOttoStyle.moss.opacity(0.65) : (typing.wrappedValue ? MossOttoStyle.violet.opacity(0.55) : MossOttoStyle.hairline),
                            lineWidth: (typing.wrappedValue || verified) ? 1.2 : 0.8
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
                    .strokeBorder(verified ? MossOttoStyle.moss.opacity(0.65) : MossOttoStyle.hairline, lineWidth: verified ? 1.1 : 0.5)
            )
            .onChange(of: verified) { ok in
                if ok { UINotificationFeedbackGenerator().notificationOccurred(.success) }
            }

            HStack(spacing: 6) {
                Image("MostoWorksMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 16, height: 16)
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                Text("磨石工坊 · Mosto Works · 纯离线输入")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(MossOttoStyle.inkSecondary.opacity(0.75))
            }
            .padding(.top, 2)
        }
    }
}

enum KeyboardStatus {
    /// Reads global defaults read-only to see if the keyboard extension has been added in iOS Settings.
    static func isAdded() -> Bool {
        guard let list = UserDefaults.standard.object(forKey: "AppleKeyboards") as? [String] else { return false }
        let ext = Bundle.main.builtInPlugInsURL.flatMap { u in
            (try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: nil))?.compactMap { Bundle(url: $0)?.bundleIdentifier }
        } ?? []
        return list.contains { ext.contains($0) }
    }
}

private struct EnableStatusHero: View {
    let added: Bool
    let verified: Bool
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let dark = colorScheme == .dark
        let violet = Color(uiColor: EnablePalette.violet(dark: dark))
        let green = Color(uiColor: EnablePalette.moss(dark: dark))
        let stage = verified ? 3 : (added ? 2 : 0)

        HStack(spacing: 12) {
            ZStack {
                let accent = (added || verified) ? green : violet
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(accent.opacity(dark ? 0.20 : 0.14))
                    .frame(width: 44, height: 44)
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(accent.opacity(0.45), lineWidth: 1)
                    )
                Image(systemName: (added || verified) ? "checkmark.circle.fill" : "keyboard")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(accent)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(verified ? "Mosto键盘已验通" : (added ? "已添加 · 请试打验证" : "三步启用 Mosto键盘"))
                        .font(.headline)
                        .foregroundStyle(MossOttoStyle.inkPrimary)
                    Spacer(minLength: 4)
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { idx in
                            let lit = idx < stage
                            Capsule()
                                .fill(lit ? (verified ? MossOttoStyle.moss : MossOttoStyle.violet) : MossOttoStyle.inkSecondary.opacity(0.24))
                                .frame(width: 14, height: 4.5)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("启用进度")
                    .accessibilityValue(verified ? "已验通" : (added ? "已添加待验证" : "待添加"))
                }
                HStack(spacing: 6) {
                    statusChip(icon: "lock.fill", text: "纯离线")
                    statusChip(icon: added ? "globe" : "gearshape", text: added ? "长按地球键切换" : "按住表情键调控制台")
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
        let gold = Color(uiColor: EnablePalette.amber(dark: dark))
        let tint: Color = art == .globe ? gold : violet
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
