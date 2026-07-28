import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView {
            Form {
                Picker("Language / 语言", selection: $appState.language) {
                    ForEach(AppLanguage.allCases) {
                        Text($0.nativeTitle).tag($0)
                    }
                }
                Picker(t("Display mode", "显示模式"), selection: Binding(
                    get: { appState.displayMode },
                    set: { appState.setDisplayMode($0) }
                )) {
                    ForEach(DisplayMode.allCases) {
                        Text($0.title(language: appState.language)).tag($0)
                    }
                }
                Picker(t("Appearance", "外观"), selection: appearanceBinding) {
                    ForEach(AppearancePreset.allCases) { Text($0.title).tag($0) }
                }
                Picker(
                    t("Performance usage", "性能占用"),
                    selection: qualityBinding
                ) {
                    ForEach(QualityPreset.allCases) {
                        Text($0.title(language: appState.language)).tag($0)
                    }
                }
                Text(t(
                    "Controls frame rate, render resolution, ray steps, particles, and bloom.",
                    "同时控制帧率、渲染分辨率、光线步数、粒子和泛光。"
                ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle(
                    t("Gravitational Lensing", "引力透镜"),
                    isOn: setting(\.lensingEnabled)
                )
                Toggle(
                    t("Reference RK4 (512 steps)", "参考 RK4（512 步）"),
                    isOn: setting(\.referenceRK4Mode)
                )
                Toggle(
                    t("Cursor Gravitational Optics", "鼠标引力透镜像"),
                    isOn: setting(\.cursorAfterimageEnabled)
                )
                Toggle(
                    t("Historical Cursor Delay", "鼠标历史延迟像"),
                    isOn: setting(\.cursorDelayEnabled)
                )
                Toggle(
                    t("Finder Drag Retrolensing", "Finder 拖拽反向透镜像"),
                    isOn: setting(\.dragProxyRetrolensingEnabled)
                )
                Toggle(
                    t("Autonomous Movement", "自主移动"),
                    isOn: setting(\.autonomousMovementEnabled)
                )
                Picker(
                    t("Movement Speed", "移动速度"),
                    selection: setting(\.movementSpeedPreset)
                ) {
                    ForEach(MovementSpeedPreset.allCases) {
                        Text($0.rawValue.capitalized).tag($0)
                    }
                }
                Toggle(
                    t("Local Optical Perturbation", "局部光学扰动"),
                    isOn: setting(\.localPerturbationEnabled)
                )
                Toggle(
                    t("Disk Precession", "吸积结构进动"),
                    isOn: setting(\.precessionEnabled)
                )
                Toggle(
                    t("File absorption animation", "文件吸收动画"),
                    isOn: setting(\.absorptionAnimationEnabled)
                )
                Toggle(
                    t("Lock black-hole position", "锁定黑洞位置"),
                    isOn: Binding(
                        get: { appState.positionLocked },
                        set: { appState.setPositionLocked($0) }
                    )
                )
                Toggle(
                    t("Diagnostics overlay", "诊断信息层"),
                    isOn: setting(\.diagnosticsEnabled)
                )
                Text(appState.positionLocked
                     ? t(
                        "Unlock to drag the transparent drop target to a new position.",
                        "解除锁定后，可拖动黑洞到新位置。"
                     )
                     : t(
                        "Drag the black hole itself; no positioning ring is shown.",
                        "直接拖动黑洞本身；不会显示定位黄圈。"
                     ))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                LabeledContent(t("Optical-image intensity", "透镜像强度")) {
                    Slider(value: setting(\.cursorAfterimageIntensity), in: 0...1)
                        .frame(width: 230)
                }
                LabeledContent(t("Cursor delay strength", "鼠标延迟强度")) {
                    Slider(value: setting(\.cursorDelayStrength), in: 0.25...2)
                        .frame(width: 230)
                }
                Divider()
                LabeledContent(t("Trash", "废纸篓")) {
                    HStack {
                        Button(t("Refresh", "刷新")) { appState.refreshTrash() }
                        Button(t("Empty Trash…", "清空废纸篓…"), role: .destructive) {
                            appState.emptyTrash()
                        }
                        .disabled(appState.statistics.itemCount == 0)
                    }
                }
            }
            .padding()
            .tabItem { Label(t("General", "通用"), systemImage: "gear") }

            ScrollView {
                Form {
                    settingSlider(
                        t("Black-hole radius", "黑洞半径"),
                        \.holeRadius,
                        0.005...0.16
                    )
                    settingSlider(t("Lens depth", "透镜深度"), \.lensDepth, 0...20)
                    settingSlider(t("Star gain", "星光增益"), \.starGain, 0...2)
                    settingSlider(t("Disk inner radius", "吸积盘内半径"), \.diskInner, 1.6...8)
                    settingSlider(t("Disk outer radius", "吸积盘外半径"), \.diskOuter, 4...20)
                    settingSlider(t("Disk inclination", "吸积盘倾角"), \.diskInclination, 0...1.5707)
                    settingSlider(t("Disk roll", "吸积盘旋转角"), \.diskRoll, -3.1416...3.1416)
                    settingSlider(t("Disk tilt", "吸积结构倾角"), \.diskTiltDegrees, 0...6)
                    settingSlider(t("Precession speed", "进动速度"), \.precessionSpeed, 0...0.5)
                    settingSlider(t("Nutation", "章动幅度"), \.nutationDegrees, 0...1.25)
                    settingSlider(t("Disk emission", "吸积盘发光强度"), \.diskEmission, 0...4)
                    settingSlider(t("Disk opacity", "吸积盘不透明度"), \.diskOpacity, 0...1)
                    settingSlider(t("Disk temperature", "吸积盘温度"), \.diskTemperature, 2000...20000)
                    settingSlider(t("Doppler mix", "多普勒混合"), \.dopplerMix, 0...1)
                    settingSlider(t("Beaming exponent", "相对论束射指数"), \.beamingExponent, 0...6)
                    settingSlider(t("Disk speed", "吸积盘速度"), \.diskSpeed, -10...10)
                    settingSlider(t("Disk winding", "吸积盘缠绕"), \.diskWinding, 0...15)
                    settingSlider(t("Disk contrast", "吸积盘对比度"), \.diskContrast, 0...2)
                    settingSlider(t("Exposure", "曝光"), \.exposure, 0.05...5)
                    settingSlider(t("Bloom threshold", "泛光阈值"), \.bloomThreshold, 0...3)
                    settingSlider(t("Bloom intensity", "泛光强度"), \.bloomIntensity, 0...1.5)
                    settingSlider(t("Bloom radius", "泛光半径"), \.bloomRadius, 0...24)
                    settingSlider(t("Internal render scale", "内部渲染比例"), \.internalRenderScale, 0.5...1.25)
                    Divider()
                    settingSlider(
                        t("Absorption capture strength", "吸收捕获强度"),
                        \.absorptionCaptureStrength,
                        0...2
                    )
                    Picker(
                        t("Absorption quality", "吸积质量"),
                        selection: setting(\.absorptionQualityPreset)
                    ) {
                        ForEach(QualityPreset.allCases) {
                            Text($0.title).tag($0)
                        }
                    }
                    settingSlider(
                        t("Tidal deformation", "潮汐形变强度"),
                        \.tidalDeformationStrength,
                        0...2
                    )
                    settingSlider(
                        t("Fragmentation amount", "碎裂程度"),
                        \.fragmentationAmount,
                        0...2
                    )
                    settingSlider(
                        t("Absorption particles", "吸收粒子数量"),
                        \.absorptionParticleAmount,
                        0...1.5
                    )
                    settingSlider(
                        t("Absorption redshift", "吸收红移强度"),
                        \.absorptionRedshiftStrength,
                        0...2
                    )
                    settingSlider(
                        t("Near-horizon slowing", "近视界减速强度"),
                        \.absorptionTimeSlowingStrength,
                        0...2
                    )
                    settingSlider(
                        t("Absorption duration", "吸收持续时间"),
                        \.absorptionDurationMultiplier,
                        0.6...2
                    )
                    settingSlider(
                        t("Black-hole response", "黑洞响应强度"),
                        \.absorptionResponseStrength,
                        0...2
                    )
                    Stepper(
                        "\(t("Geodesic steps", "测地线步数")): \(appState.rendererSettings.geodesicSteps)",
                        value: setting(\.geodesicSteps),
                        in: 48...512,
                        step: 16
                    )
                    Stepper(
                        "\(t("Particle count", "粒子数量")): \(appState.rendererSettings.particleCount)",
                        value: setting(\.particleCount),
                        in: 0...2048,
                        step: 64
                    )
                }
                .padding()
            }
            .tabItem { Label(t("Renderer", "渲染器"), systemImage: "camera.filters") }

            Form {
                Picker(
                    t("Background", "背景"),
                    selection: Binding(
                        get: { appState.backgroundMode },
                        set: { appState.setBackgroundMode($0) }
                    )
                ) {
                    ForEach(BackgroundMode.allCases) { mode in
                        Text(mode.title(language: appState.language)).tag(mode)
                    }
                }
                Button(t("Choose Image…", "选择图片…")) {
                    appState.chooseBackgroundImage()
                }
                    .disabled(appState.backgroundMode != .selectedImage)
                if let image = appState.selectedImageURL,
                   appState.backgroundMode == .selectedImage {
                    Text(image.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(appState.desktopCaptureState.description(language: appState.language))
                    .foregroundStyle(
                        appState.desktopCaptureState == .active
                            ? Color.green : Color.secondary
                    )
                if appState.desktopCaptureState != .active {
                    Button(t(
                        appState.desktopCaptureState == .disabled
                            ? "Enable Live Desktop Lensing…"
                            : "Recheck permission and enable",
                        appState.desktopCaptureState == .disabled
                            ? "启用实时桌面引力透镜…"
                            : "重新检测权限并启用"
                    )) {
                        if appState.desktopCaptureState == .disabled {
                            appState.setDesktopCaptureEnabled(true)
                        } else {
                            appState.recheckDesktopCapturePermission()
                        }
                    }
                    Button(t(
                        "Open Screen Recording Settings…",
                        "打开屏幕录制设置…"
                    )) {
                        appState.openScreenRecordingSettings()
                    }
                }
                if appState.desktopCaptureState == .restartRequired {
                    Text(t(
                        "macOS applies a newly granted Screen Recording permission after the app is relaunched. This app will remember Live Desktop and retry automatically next launch.",
                        "macOS 会在程序重新启动后应用新授予的屏幕录制权限。本程序会记住“实时桌面”，下次启动时自动重新检测并启用。"
                    ))
                        .foregroundStyle(.orange)
                    Button(t(
                        "Quit now to apply permission",
                        "立即退出以应用权限"
                    )) {
                        appState.quitToApplyScreenRecordingPermission()
                    }
                }
                Text(t(
                    "When enabled, ScreenCaptureKit supplies real desktop pixels to the geodesic pass. The system cursor stays separate while its optical images use the same ray result. Capture remains local and in memory.",
                    "启用后，ScreenCaptureKit 会把真实桌面像素送入测地线渲染。系统鼠标保持独立，其透镜像使用同一条光线路径；捕获只在本机内存中处理。"
                ))
                    .foregroundStyle(.secondary)
                Text(t(
                    "The real macOS pointer and Finder drag image remain controlled by macOS.",
                    "真实 macOS 鼠标和 Finder 拖拽图像仍由系统控制。"
                ))
                    .foregroundStyle(.secondary)
            }
            .padding()
            .tabItem { Label(t("Permissions", "权限"), systemImage: "lock.shield") }

            #if DEBUG
            Form {
                Picker(t("Simulated Trash mass", "模拟废纸篓质量"), selection: $appState.demoMass) {
                    ForEach(DemoMass.allCases) { Text($0.title).tag($0) }
                }
                .onChange(of: appState.demoMass) {
                    appState.windowController?.updateRenderState()
                }
                Text(t(
                    "These controls never move, delete, or create real files.",
                    "这些控制不会移动、删除或创建真实文件。"
                ))
                    .foregroundStyle(.secondary)
                ForEach(DebugSimulation.allCases) { simulation in
                    Button(simulation.title) {
                        appState.runDebugSimulation(simulation)
                    }
                }
                Divider()
                Picker(t("Quality preset", "质量预设"), selection: qualityBinding) {
                    ForEach(QualityPreset.allCases) {
                        Text($0.title).tag($0)
                    }
                }
                Picker(
                    t("Renderer debug view", "渲染调试视图"),
                    selection: setting(\.debugMode)
                ) {
                    ForEach(RenderDebugMode.allCases) {
                        Text($0.rawValue).tag($0)
                    }
                }
            }
            .padding()
            .tabItem { Label(t("Debug", "调试"), systemImage: "ladybug") }
            #endif
        }
        .frame(width: 620, height: 620)
    }

    private func t(_ english: String, _ chinese: String) -> String {
        appState.text(english, chinese)
    }

    private var appearanceBinding: Binding<AppearancePreset> {
        Binding {
            appState.rendererSettings.appearancePreset
        } set: { preset in
            appState.rendererSettings.apply(preset)
            appState.persistSettings()
        }
    }

    private var qualityBinding: Binding<QualityPreset> {
        Binding {
            appState.rendererSettings.qualityPreset
        } set: { preset in
            appState.rendererSettings.applyQuality(preset)
            appState.persistSettings()
        }
    }

    private func setting<T>(_ keyPath: WritableKeyPath<RenderSettings, T>) -> Binding<T> {
        Binding {
            appState.rendererSettings[keyPath: keyPath]
        } set: { value in
            appState.rendererSettings[keyPath: keyPath] = value
            appState.persistSettings()
        }
    }

    private func settingSlider(
        _ title: String,
        _ keyPath: WritableKeyPath<RenderSettings, Float>,
        _ range: ClosedRange<Float>
    ) -> some View {
        let boundedValue = Binding<Float> {
            appState.rendererSettings[keyPath: keyPath]
        } set: { value in
            appState.rendererSettings[keyPath: keyPath] =
                min(max(value, range.lowerBound), range.upperBound)
            appState.persistSettings()
        }
        return LabeledContent(title) {
            HStack {
                Slider(value: boundedValue, in: range)
                TextField(
                    "",
                    value: boundedValue,
                    format: .number.precision(.fractionLength(0...3))
                )
                    .textFieldStyle(.roundedBorder)
                    .monospacedDigit()
                    .frame(width: 76, alignment: .trailing)
            }
            .frame(width: 350)
        }
    }
}
