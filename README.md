# 待会办（LaterDo）

一个轻量的 macOS 悬浮待办入口：输入后按回车，任务会保存在本机；点击任务可复制，悬停后可完成。

## 运行要求

- macOS 26 Tahoe 或更高版本
- Xcode Command Line Tools（提供 Swift Package Manager）
- 当前项目按 Apple Silicon macOS 26 验证；Intel Mac 需要自行验证构建

## 从源码运行

```bash
git clone https://github.com/zhaoqingxia06/later-do.git
cd later-do
zsh scripts/package-app.sh release
open "build/待会办.app"
```

也可以直接运行调试版本：

```bash
swift run
```

首次打开如果 macOS 提示来源未验证，请在“系统设置 → 隐私与安全性”中允许打开。脚本使用 ad-hoc 签名，适合本机运行；公开分发前仍需要 Apple Developer 签名与公证。

## 使用方式

- 点击蒲公英展开输入框，输入后按回车添加任务。
- 点击任务文字复制到剪贴板。
- 悬停任务并点击火焰按钮完成任务。
- 长按蒲公英可拖动窗口；点击输入框左侧箭头可收起。
- `⌘⇧Space` 隐藏或显示入口。
- 遵循系统“减少动态效果”设置。

## 数据与权限

任务只保存在本机，不需要账号、网络或后端服务。主要数据文件位于：

```text
~/Library/Application Support/LaterDo/todos.json
```

应用还会保留旧版本的 UserDefaults 数据，用于首次升级迁移。项目不会主动上传任务内容。

## 开发与验证

```bash
swift test
swift build -c release
zsh scripts/package-app.sh release
codesign --verify --deep --strict --verbose=2 "build/待会办.app"
```

GitHub Actions 会在 macOS 14 上执行测试、Release 构建、打包和签名校验。

## 当前边界

这是一个本地开源工具，不包含自动更新、开机启动、云同步、跨设备数据同步或正式安装器。构建产物使用 ad-hoc 签名，不等同于面向大众分发的 notarized 安装包。

## License

MIT，见 [LICENSE](LICENSE)。
