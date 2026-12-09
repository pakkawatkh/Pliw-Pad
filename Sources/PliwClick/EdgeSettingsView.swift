import SwiftUI
import PliwClickCore

struct EdgeSettingsTab: View {
    @ObservedObject var config: PliwClickConfig
    @State private var selectedEdge: TrackpadEdge = .right
    @State private var selectedFingerSlot: Int = 1
    @State private var isAdjustingZoneWidth = false

    private var lang: AppLanguage { config.language }

    private var currentEdgeBinding: EdgeBindingConfig {
        config.binding(for: selectedEdge)
    }

    private var currentSlot: EdgeSlotConfig {
        selectedFingerSlot == 1 ? currentEdgeBinding.oneFinger : currentEdgeBinding.twoFinger
    }

    var body: some View {
        Form {
            Section {
                Toggle(
                    L10n.t("เปิดใช้งานขอบแทร็กแพด (Edge Sliders)", "Enable Trackpad Edge Sliders", lang: lang),
                    isOn: $config.edgeSlidersEnabled
                )

                Text(L10n.t(
                    "แต่ละขอบตั้งแยกได้ทั้ง 1 นิ้วและ 2 นิ้วเป็นคนละคำสั่งพร้อมกัน (รวมสูงสุด 8 คำสั่งบน 4 ขอบ)",
                    "Each edge supports independent 1-finger and 2-finger actions simultaneously (up to 8 actions across 4 edges).",
                    lang: lang
                ))
                .font(.caption)
                .foregroundColor(.secondary)
            }

            Section(L10n.t("พื้นที่โซนขอบแทร็กแพด (คลิกขอบเพื่อตั้งค่า)", "Trackpad Edge Zones (Click an edge to configure)", lang: lang)) {
                TrackpadEdgeMapView(
                    config: config,
                    selectedEdge: $selectedEdge,
                    isAdjustingZoneWidth: isAdjustingZoneWidth,
                    lang: lang
                )
                .frame(height: 168)
                .padding(.vertical, 4)

                HStack {
                    Text(L10n.t("ความกว้างขอบ", "Edge Zone Width", lang: lang))
                    Slider(
                        value: $config.edgeZoneWidth,
                        in: 0.02...0.15,
                        step: 0.01,
                        onEditingChanged: { editing in
                            withAnimation(.easeInOut(duration: 0.18)) {
                                isAdjustingZoneWidth = editing
                            }
                        }
                    )
                    Text("\(Int(round(config.edgeZoneWidth * 100)))%")
                        .monospacedDigit()
                        .foregroundColor(isAdjustingZoneWidth ? .accentColor : .secondary)
                        .fontWeight(isAdjustingZoneWidth ? .semibold : .regular)
                        .frame(width: 40, alignment: .trailing)
                }

                HStack {
                    Text(L10n.t("ระยะเลื่อนต่อขั้น", "Step Distance", lang: lang))
                    Slider(value: $config.edgeStepDistance, in: 0.025...0.12, step: 0.005)
                    Text("\(Int(round(config.edgeStepDistance * 100)))%")
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }
            .disabled(!config.edgeSlidersEnabled)

            Section(L10n.t("ป้องกันอุ้งมือลั่น (Palm Rejection)", "Palm Rejection", lang: lang)) {
                Toggle(
                    L10n.t("ทำงานเฉพาะปลายนิ้ว (กันอุ้งมือโดนขอบ)", "Finger-Only Detection (Ignore Palm)", lang: lang),
                    isOn: $config.edgePalmRejectionEnabled
                )

                if config.edgePalmRejectionEnabled {
                    Picker(
                        L10n.t("ระดับความเข้มงวด", "Sensitivity", lang: lang),
                        selection: $config.edgePalmRejectionLevel
                    ) {
                        ForEach(EdgePalmRejectionLevel.allCases) { level in
                            Text(level.displayName(lang: lang)).tag(level)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                Toggle(
                    L10n.t("พักขอบแทร็กแพดชั่วคราวขณะพิมพ์คีย์บอร์ด", "Pause Edge Sliders While Typing", lang: lang),
                    isOn: $config.edgeDisableWhileTyping
                )

                Text(L10n.t(
                    "ตรวจสอบขนาดหน้าสัมผัสเพื่อตัดอุ้งมือหรือสันมือที่วางพาดขอบออก และพักคำสั่งขอบชั่วคราวระหว่างพิมพ์",
                    "Filters out large palm or heel-of-hand contacts by touch size and briefly pauses edge triggers while typing.",
                    lang: lang
                ))
                .font(.caption)
                .foregroundColor(.secondary)
            }
            .disabled(!config.edgeSlidersEnabled)

            Section(selectedEdge.displayName(lang: lang)) {
                Picker(
                    L10n.t("โหมดจำนวนนิ้ว", "Finger Mode", lang: lang),
                    selection: $selectedFingerSlot
                ) {
                    Text(slotSegmentTitle(fingers: 1, slot: currentEdgeBinding.oneFinger)).tag(1)
                    Text(slotSegmentTitle(fingers: 2, slot: currentEdgeBinding.twoFinger)).tag(2)
                }
                .pickerStyle(.segmented)

                Toggle(
                    selectedFingerSlot == 1
                        ? L10n.t("เปิดใช้งานแบบ 1 นิ้ว", "Enable 1-Finger Action", lang: lang)
                        : L10n.t("เปิดใช้งานแบบ 2 นิ้ว", "Enable 2-Finger Action", lang: lang),
                    isOn: Binding(
                        get: { currentSlot.isEnabled },
                        set: { newValue in
                            config.updateBinding(for: selectedEdge) { binding in
                                binding.updateSlot(forFingers: selectedFingerSlot) { $0.isEnabled = newValue }
                            }
                        }
                    )
                )

                if currentSlot.isEnabled {
                    Picker(
                        L10n.t("คำสั่ง / ทางลัดด่วน", "Action / Quick Preset", lang: lang),
                        selection: Binding(
                            get: { currentSlot.preset },
                            set: { newValue in
                                config.updateBinding(for: selectedEdge) { binding in
                                    binding.updateSlot(forFingers: selectedFingerSlot) { $0.preset = newValue }
                                }
                            }
                        )
                    ) {
                        ForEach(EdgeActionPreset.allCases) { preset in
                            Label(preset.displayName(lang: lang), systemImage: preset.systemImage)
                                .tag(preset)
                        }
                    }

                    if currentSlot.preset == .customShortcut {
                        ShortcutRecorderButton(
                            title: selectedEdge.positiveDirectionLabel(lang: lang),
                            binding: currentSlot.customPositiveShortcut,
                            lang: lang
                        ) { newShortcut in
                            config.updateBinding(for: selectedEdge) { binding in
                                binding.updateSlot(forFingers: selectedFingerSlot) {
                                    $0.customPositiveShortcut = newShortcut
                                }
                            }
                        }

                        ShortcutRecorderButton(
                            title: selectedEdge.negativeDirectionLabel(lang: lang),
                            binding: currentSlot.customNegativeShortcut,
                            lang: lang
                        ) { newShortcut in
                            config.updateBinding(for: selectedEdge) { binding in
                                binding.updateSlot(forFingers: selectedFingerSlot) {
                                    $0.customNegativeShortcut = newShortcut
                                }
                            }
                        }
                    }

                    Toggle(
                        L10n.t("กลับทิศทาง (+ / -)", "Invert Direction (+ / -)", lang: lang),
                        isOn: Binding(
                            get: { currentSlot.invertDirection },
                            set: { newValue in
                                config.updateBinding(for: selectedEdge) { binding in
                                    binding.updateSlot(forFingers: selectedFingerSlot) { $0.invertDirection = newValue }
                                }
                            }
                        )
                    )
                }
            }
            .disabled(!config.edgeSlidersEnabled)
        }
        .formStyle(.grouped)
        .padding(.vertical, 4)
    }

    private func slotSegmentTitle(fingers: Int, slot: EdgeSlotConfig) -> String {
        let prefix = fingers == 1
            ? L10n.t("1 นิ้ว", "1 Finger", lang: lang)
            : L10n.t("2 นิ้ว", "2 Fingers", lang: lang)
        if slot.isEnabled {
            return "\(prefix) · \(slot.preset.shortName(lang: lang))"
        }
        return "\(prefix) · \(L10n.t("ปิด", "Off", lang: lang))"
    }
}

private struct TrackpadEdgeMapView: View {
    @ObservedObject var config: PliwClickConfig
    @Binding var selectedEdge: TrackpadEdge
    let isAdjustingZoneWidth: Bool
    let lang: AppLanguage

    var body: some View {
        HStack {
            Spacer()
            GeometryReader { geo in
                let w = geo.size.width
                let h = geo.size.height
                let ratio = CGFloat(max(0.02, min(0.18, config.edgeZoneWidth)))
                // Identical physical thickness across all 4 edges (referenced to trackpad width)
                let bandThickness = w * ratio
                let pct = Int(round(config.edgeZoneWidth * 100))

                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color(nsColor: .controlBackgroundColor))

                    // Live proportional Edge Zone overlay bands (clipped to trackpad)
                    ZStack {
                        if config.binding(for: .left).hasAnyEnabled {
                            HStack(spacing: 0) {
                                edgeZoneBand(edge: .left)
                                    .frame(width: bandThickness, height: h)
                                Spacer(minLength: 0)
                            }
                        }

                        if config.binding(for: .right).hasAnyEnabled {
                            HStack(spacing: 0) {
                                Spacer(minLength: 0)
                                edgeZoneBand(edge: .right)
                                    .frame(width: bandThickness, height: h)
                            }
                        }

                        if config.binding(for: .top).hasAnyEnabled {
                            VStack(spacing: 0) {
                                edgeZoneBand(edge: .top)
                                    .frame(width: w, height: bandThickness)
                                Spacer(minLength: 0)
                            }
                        }

                        if config.binding(for: .bottom).hasAnyEnabled {
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                edgeZoneBand(edge: .bottom)
                                    .frame(width: w, height: bandThickness)
                            }
                        }

                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(
                                Color.accentColor.opacity(isAdjustingZoneWidth ? 0.65 : 0.22),
                                style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                            )
                            .padding(.leading, config.binding(for: .left).hasAnyEnabled ? bandThickness : 4)
                            .padding(.trailing, config.binding(for: .right).hasAnyEnabled ? bandThickness : 4)
                            .padding(.top, config.binding(for: .top).hasAnyEnabled ? bandThickness : 4)
                            .padding(.bottom, config.binding(for: .bottom).hasAnyEnabled ? bandThickness : 4)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .animation(.spring(response: 0.26, dampingFraction: 0.78), value: config.edgeZoneWidth)
                    .animation(.easeInOut(duration: 0.2), value: config.edgeBindings)

                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(
                            isAdjustingZoneWidth ? Color.accentColor.opacity(0.6) : Color.secondary.opacity(0.32),
                            lineWidth: isAdjustingZoneWidth ? 1.5 : 1
                        )

                    VStack(spacing: 2) {
                        if isAdjustingZoneWidth {
                            Text(L10n.t("ความหนาขอบเท่ากันทุกด้าน (\(pct)%)", "Uniform edge width: \(pct)%", lang: lang))
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundColor(.accentColor)
                                .transition(.opacity.combined(with: .scale(scale: 0.94)))
                        } else {
                            Image(systemName: "rectangle.and.hand.point.up.left")
                                .font(.callout)
                                .foregroundColor(.secondary.opacity(0.6))
                            Text(L10n.t("คลิกขอบเพื่อตั้งค่า", "Click an edge", lang: lang))
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                        }
                    }
                    .animation(.easeInOut(duration: 0.16), value: isAdjustingZoneWidth)

                    edgeButton(.top)
                        .frame(width: 116, height: 22)
                        .offset(y: -60)

                    edgeButton(.bottom)
                        .frame(width: 116, height: 22)
                        .offset(y: 60)

                    edgeButton(.left)
                        .frame(width: 64, height: 56)
                        .offset(x: -86)

                    edgeButton(.right)
                        .frame(width: 64, height: 56)
                        .offset(x: 86)
                }
            }
            .frame(width: 248, height: 160)
            Spacer()
        }
    }

    @ViewBuilder
    private func edgeZoneBand(edge: TrackpadEdge) -> some View {
        let isSelected = selectedEdge == edge
        let opacity: Double = isAdjustingZoneWidth
            ? (isSelected ? 0.50 : 0.34)
            : (isSelected ? 0.28 : 0.14)

        Rectangle()
            .fill(Color.accentColor.opacity(opacity))
    }

    private func pillSummary(for binding: EdgeBindingConfig) -> (icon: String, label: String, badge: String?) {
        let one = binding.oneFinger.isEnabled
        let two = binding.twoFinger.isEnabled
        if one && two {
            return (
                binding.oneFinger.preset.systemImage,
                "\(binding.oneFinger.preset.shortName(lang: lang)) / \(binding.twoFinger.preset.shortName(lang: lang))",
                "1F · 2F"
            )
        } else if one {
            return (binding.oneFinger.preset.systemImage, binding.oneFinger.preset.shortName(lang: lang), "1F")
        } else if two {
            return (binding.twoFinger.preset.systemImage, binding.twoFinger.preset.shortName(lang: lang), "2F")
        } else {
            return ("nosign", L10n.t("ปิด", "Off", lang: lang), nil)
        }
    }

    @ViewBuilder
    private func edgeButton(_ edge: TrackpadEdge) -> some View {
        let binding = config.binding(for: edge)
        let summary = pillSummary(for: binding)
        let isSelected = selectedEdge == edge

        Button {
            withAnimation(.easeInOut(duration: 0.16)) {
                selectedEdge = edge
            }
        } label: {
            Group {
                if edge.isVertical {
                    VStack(spacing: 1.5) {
                        Image(systemName: summary.icon)
                            .font(.caption2)
                        Text(summary.label)
                            .font(.system(size: 8.5, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let badge = summary.badge {
                            Text(badge)
                                .font(.system(size: 7.5, weight: .semibold, design: .rounded))
                                .foregroundColor(isSelected ? .white.opacity(0.9) : .secondary)
                        }
                    }
                    .padding(.horizontal, 3)
                } else {
                    HStack(spacing: 4) {
                        Image(systemName: summary.icon)
                            .font(.caption2)
                        Text(summary.label)
                            .font(.system(size: 8.5, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                        if let badge = summary.badge {
                            Text(badge)
                                .font(.system(size: 7.5, weight: .semibold, design: .rounded))
                                .foregroundColor(isSelected ? .white.opacity(0.9) : .secondary)
                        }
                    }
                    .padding(.horizontal, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundColor(isSelected ? .white : (binding.hasAnyEnabled ? .primary : .secondary))
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.92)
                            : Color(nsColor: .windowBackgroundColor).opacity(0.84)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(isSelected ? Color.accentColor : Color.secondary.opacity(0.28), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
