<p align="center">
  <img src="BlackHoleTrash/Assets.xcassets/AppIcon.appiconset/icon_256x256.png" width="160" alt="BlackHole Trash icon">
</p>

<h1 align="center">BlackHole Trash</h1>

<p align="center">
  把 macOS 废纸篓变成覆盖在真实桌面上的、可交互的引力透镜黑洞。
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?logo=apple">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-native-F05138?logo=swift&logoColor=white">
  <img alt="Metal" src="https://img.shields.io/badge/renderer-Metal-6E6E6E">
  <img alt="License" src="https://img.shields.io/badge/license-Apache--2.0-blue">
</p>

BlackHole Trash 是一款原生 macOS 菜单栏应用。它通过 ScreenCaptureKit
取得当前显示器画面，在透明窗口中用 Metal 执行 Schwarzschild
测地线追踪、吸积盘渲染和实时桌面扭曲；拖入黑洞并释放的 Finder
文件会通过系统废纸篓 API 安全移动到废纸篓。

> BlackHole Trash is a native macOS menu-bar utility that turns the Trash into
> an interactive, Metal-rendered black hole with live-desktop gravitational
> lensing.

## 功能

- **真实桌面引力透镜**：扭曲窗口、文字、壁纸等当前屏幕内容，不使用预生成背景冒充实时桌面。
- **统一 Metal 光学管线**：桌面、文件代理、光标像和粒子进入同一局部场景，再经过统一黑洞变换。
- **物理风格黑洞**：Schwarzschild 光线、事件视界、光子环、多次吸积盘穿越、相对论性频移与增亮。
- **安全的拖放废纸篓**：只有 Finder 接受鼠标释放后才调用 `FileManager.trashItem`；靠近和悬停只播放视觉反馈。
- **文件吸收动画**：成功移入废纸篓后，文件图标会被潮汐拉伸、碎裂并落入事件视界；失败项目不会播放成功动画。
- **可移动、可配置**：右键黑洞打开设置；可以锁定位置、选择显示层级、调整外观和性能档位。
- **中英文界面**：设置中可即时切换 English / 简体中文。
- **按性能选择质量**：Low、Medium、High、Ultra 与 Original Ghostty Match 档位控制帧率和测地线步数。
- **透明桌面覆盖**：影响范围之外严格透明，不绘制定位边框或背景面板。

## 效果验证

仓库包含一张从最终 Metal drawable 读取的光标透镜诊断图：

![Metal cursor lensing diagnostic](Documentation/ShaderComparisons/metal-cursor-optics-aligned.png)

它用于验证光标光学采样路径，不代表固定壁纸，也不替代真实桌面运行检查。
复现说明见 [Documentation/ShaderComparisons](Documentation/ShaderComparisons/README.md)。

## 系统要求

- macOS 14 Sonoma 或更高版本
- Apple Silicon Mac（推荐）
- Xcode 16 或更高版本
- Xcode Metal Toolchain

实时桌面扭曲需要用户授予 **屏幕与系统音频录制 / Screen Recording**
权限。普通文件拖放、废纸篓监控和选定图片模式不需要辅助功能权限。

## 构建

```sh
git clone https://github.com/yamakawanin/mac_blackhole_trash.git
cd mac_blackhole_trash

xcodebuild -downloadComponent MetalToolchain
xcodebuild \
  -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" \
  -configuration Debug \
  -destination "platform=macOS" \
  build
```

也可以直接用 Xcode 打开 `BlackHoleTrash.xcodeproj`，选择
**BlackHole Trash** scheme 后运行。

仓库不提交本地 `dist/` 应用包、DerivedData、Xcode 用户状态或上游参考
仓库。自行构建的应用默认不是 Developer ID 签名版本，也未经过 Apple
公证，不应当作正式发行包重新分发。

## 使用

1. 启动应用；它会常驻菜单栏。
2. 右键黑洞或光子环打开设置。
3. 在 **Permissions / 权限** 中选择 **Live Desktop / 实时桌面**。
4. 按提示授予 Screen Recording 权限；macOS 要求时退出并重新打开应用。
5. 将 Finder 文件或文件夹拖入黑洞并释放，即可移入系统废纸篓。

关闭 **Lock black-hole position / 锁定黑洞位置** 后，可以直接拖动黑洞。
解除锁定不会显示黄色圆圈或定位边框。

## 安全边界

- 不隐藏、移动或替换系统鼠标指针。
- 不安装全局事件监听，不注入 Finder 或 Dock。
- 不调用 shell 删除命令，不使用私有废纸篓 API。
- 文件只有在被接受的释放事件发生后才会移动。
- 实时桌面帧只保留最新一帧供本机 GPU 使用，不保存、不上传。
- ScreenCaptureKit 会排除本应用窗口和采集光标。
- 权限被拒绝或采集失败时，不会用程序化星空伪装成实时桌面。

更完整的权限说明见 [PERMISSIONS.md](PERMISSIONS.md)，拖放事务说明见
[DRAG_AND_DROP.md](DRAG_AND_DROP.md)。

## 渲染架构

```text
ScreenCaptureKit / Selected Image
                │
                ▼
      Unified Scene Assembly
      ├─ desktop pixels
      ├─ cursor optical source
      └─ failed-item proxies
                │
                ▼
   Schwarzschild Lensing + Horizon
                │
                ▼
 Post-lensing File Matter / Particles
                │
                ▼
       Bloom + Temporal Resolve
                │
                ▼
 Premultiplied Transparent Composite
                │
                ▼
        Real macOS desktop surface
```

每个显示器拥有一个全屏、鼠标穿透的透明视觉窗口，以及一个较小的 Finder
拖放目标窗口。Metal 只处理黑洞附近的动态活动区域，影响范围之外保持透明。
详细设计见 [ARCHITECTURE.md](ARCHITECTURE.md) 和
[RENDERING.md](RENDERING.md)。

## 测试

```sh
xcodebuild test \
  -project BlackHoleTrash.xcodeproj \
  -scheme "BlackHole Trash" \
  -destination "platform=macOS" \
  CODE_SIGNING_ALLOWED=NO
```

测试覆盖拖放事务安全、废纸篓移动、权限回退、质量档位、质量/ABI
布局、统一透镜衰减、事件视界规则、图标资源和渲染阶段顺序。

## 来源与许可证

BlackHole Trash 自有代码使用
[Apache License 2.0](LICENSE)。

Metal 黑洞渲染器移植并改编自
[s0xDk/ghostty-blackhole](https://github.com/s0xDk/ghostty-blackhole)。
这些明确标注的派生文件继续遵循原项目的 MIT License 和版权声明；
Apache-2.0 不覆盖或移除第三方 MIT 权利与义务。完整归属信息见
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 和
[PORTING_NOTES.md](PORTING_NOTES.md)。

## 贡献

欢迎提交 Issue 和 Pull Request。修改渲染器前请阅读
[CONTRIBUTING.md](CONTRIBUTING.md)，并保留所有第三方来源说明。
