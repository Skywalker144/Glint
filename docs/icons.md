# 图标索引

- [应用图标母版](../build/icon.png)：1024×1024 透明边距连续圆角白瓷气泡星芒图标。
- [单色符号母版](../build/menubar-icon.svg)：气泡镂空四芒星矢量模板。
- [生成入口](../scripts/icons.sh)、[渲染脚本](../scripts/render-icons.swift)：`bash scripts/icons.sh` 生成 [macOS 图标](../build/icon.icns)、[应用内 PNG](../Sources/Glint/Resources/AppIcon.png) 和[菜单栏 PDF](../Sources/Glint/Resources/MenuBarIcon.pdf)。
- [完整应用图标](../Sources/Glint/AppIcon.swift)：[设置侧栏与关于页](../Sources/Glint/SettingsView.swift)。
- [单色矢量模板](../Sources/Glint/MenuBarIcon.swift)：菜单栏与[翻译面板](../Sources/Glint/TranslatorView.swift)；[屏幕倍率渲染测试](../Tests/GlintTests/NativeTests.swift)。
- [应用元数据](../build/Info.plist)、[资源打包](../scripts/build.sh)

Glint 最低支持 macOS 14；ICNS 自带透明边距与连续圆角底板。macOS Tahoe 26 对已有 Mac 图标自动裁切或适配到系统形状，见 [Apple 的图标设计说明](https://developer.apple.com/videos/play/wwdc2025/220/)。
