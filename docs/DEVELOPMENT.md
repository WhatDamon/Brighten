# Brighten 开发指南

## 构建与测试

用 Xcode 打开 `Brighten.xcodeproj`，选 `Brighten` scheme 和 `My Mac`。以下命令从仓库根目录运行。本机验证使用 Xcode 27.2，应用的最低部署目标是 macOS 14.0。

```sh
xcodebuild -project Brighten.xcodeproj -scheme Brighten \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath DerivedData build

open DerivedData/Build/Products/Debug/Brighten.app
```

`Brighten` scheme 包含 `BrightenCoreTests`、`BrightenHardwareTests` 和 `BrightenTests`。跑全量时用下面的命令。只查键盘授权和事件处理时，在末尾的 `test` 前加 `-only-testing:BrightenTests/BrightnessKeyServiceTests`。

```sh
xcodebuild -project Brighten.xcodeproj -scheme Brighten \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath DerivedData test
```

## 从哪里开始查

| 现象 | 入口 |
| --- | --- |
| 亮度曲线不对，低亮度或超过 100% 时变化异常 | [`BrightnessPipeline`](../BrightenCore/Brightness/BrightnessPipeline.swift) 把逻辑亮度拆成硬件和软件输出。[`DisplayEffectsController`](../BrightenUI/DisplayEffects/DisplayEffectsController.swift) 应用软件效果并负责恢复。 |
| 滑块数值变了，屏幕没变或读数跳回 | [`BrightnessController`](../BrightenUI/Brightness/BrightnessController.swift) 管理每屏的写入队列和已确认值。[`DisplayHardware`](../BrightenHardware/DisplayHardware.swift) 选择亮度后端。[`DDCChannel`](../BrightenCore/DDC/DDCChannel.swift) 用回读值确认 DDC 写入。 |
| F1/F2 无效、调错屏幕，或外屏未跟随内屏 | [`BrightnessKeyService`](../BrightenUI/Input/BrightnessKeyService.swift) 处理授权、按键和目标屏幕。[`AutoBrightnessService`](../BrightenUI/Input/AutoBrightnessService.swift) 根据内屏亮度变化调整外屏。 |
| 亮度提示位置或材质异常 | [`OSDController`](../BrightenUI/OSD/OSDController.swift) 管理弹出和关闭，[`OSDFullScreenPlacement`](../BrightenUI/OSD/OSDFullScreenPlacement.swift) 处理全屏定位，[`SystemOSDGlass`](../BrightenUI/OSD/SystemOSDGlass.swift) 选择玻璃材质。 |

复现后到「设置 → 关于 → 复制诊断信息」，查看键盘监听状态、自动亮度状态、每块显示器使用的后端和错误。排查玻璃材质时，可在 Xcode 的 `Brighten` scheme 的 Run 环境变量中设置 `BRIGHTEN_DISABLE_PRIVATE_OSD_GLASS=1`，重新启动后比较回退样式。

## 外屏 DDC 实机验证

构建并运行探针。默认运行会列出显示器 ID、后端和亮度读数。请将探针留在构建目录，运行时需要同目录下的框架。

```sh
xcodebuild -project Brighten.xcodeproj -scheme BrightenDDCProbe \
  -configuration Debug -destination 'platform=macOS' \
  -derivedDataPath DerivedData build

./DerivedData/Build/Products/Debug/BrightenDDCProbe
```

要验证写入，先退出 Brighten，再给探针加 `--verify-write`，后面跟本次扫描得到的 DDC 显示器 ID。探针会把硬件亮度原始值改动 1，独立回读，再尝试恢复原值。确认输出的 `FINAL READBACK` 和 `original` 一致。若探针中途退出或恢复失败，用显示器的实体按键恢复亮度。外屏的 DDC 路径目前只在 Apple Silicon 上启用。

## Ad Hoc 签名与辅助功能

[`Configuration/Shared.xcconfig`](../Configuration/Shared.xcconfig) 将本地签名身份设为 `-`，对应 Xcode 的 **Sign to Run Locally**。Ad Hoc 签名的指定要求绑定到该构建的 `CDHash`。新版的 `CDHash` 变化后，macOS 可能不再认可旧的辅助功能授权，即使应用名称和 Bundle ID 相同。更新后按 [README 中的步骤](../README.md#ad-hoc-签名与更新后授权)手动授权一次。签名要求见 [Apple TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements)。

可以检查当前运行的那份 `.app`。如果从 Xcode 启动，就用对应的构建路径替换下面的路径。

```sh
app='/Applications/Brighten.app'
codesign --display --verbose=4 "$app"
codesign --display -r- "$app"
codesign --verify --deep --strict --verbose=2 "$app"
```

第一条输出里的 `Signature=adhoc` 确认签名方式。第二条显示指定要求。第三条验证应用包和内部代码的签名。

如果系统设置里找不到旧条目，或重加后键盘仍不生效，退出 Brighten，在终端只重置它的辅助功能授权记录。重新打开新版，从「设置 → 通用」点「授权键盘亮度控制…」，再到系统设置打开对应开关。用「关于 → 复制诊断信息」确认 `Keyboard` 行显示 `active=true` 和 `needsPermission=false`。系统授权的位置见 [Apple 的辅助功能说明](https://support.apple.com/zh-cn/guide/mac-help/mh43185/mac)。

```sh
tccutil reset Accessibility org.damon233.brighten
```
