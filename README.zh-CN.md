<p align="center">
  <img src="site/public/favicon.svg" width="112" height="112" alt="CodeDrop 应用图标">
</p>

<h1 align="center">CodeDrop</h1>

<p align="center">适用于 iPhone 和 iPad 的端侧验证码捕获与复制工具。</p>

<p align="center">
  <a href="README.md" lang="en">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <a href="https://codedrop-app.pages.dev"><strong>官网与配置指南</strong></a><br>
  支持 iOS 26 及 iPadOS 26 或更高版本
</p>

## 关于 CodeDrop

CodeDrop 通过 Apple「快捷指令」自动化在本机提取短信、邮件与各类 App 通知中的验证码，并呈现在灵动岛、实时活动和主屏幕小组件中，日常收码无需打开 App。

## 主要功能

- **通知与短信自动化**。一条「通知」自动化即可同时覆盖信息、Apple 邮件、Gmail、Outlook、银行与社交 App，也支持 12 种语言的短信关键词模板及手动粘贴识别。
- **灵动岛与锁屏**。验证码在灵动岛按位分组展示，点按即可免跳转复制；锁屏实时活动默认隐藏数字，解锁后才可复制。
- **卡片概览、小组件与历史**。在卡片栈或主屏幕小组件中快速切换和复制近期验证码，在历史记录中搜索与筛选最多 200 条本地记录，并自定义灵动岛停留时长。
- **端侧识别与剪贴板保护**。结合规则引擎、Core ML 与可选端侧 Apple 智能识别，保留前导零并主动避开歧义数字；复制后最长 45 秒自动过期，跨设备复制默认关闭。

## 隐私

CodeDrop 不会扫描信息或邮件收件箱，也不会将通知或短信正文写入历史记录。全部识别均在本机完成，无网络请求、无需账号，也不含任何第三方分析 SDK。详见[隐私政策](https://codedrop-app.pages.dev/privacy/)。

## 本地开发

在 Xcode 中打开 `CodeDrop.xcodeproj`，选择 `CodeDrop` 方案及 iPhone 或 iPad 模拟器。真机运行时，需为 `CodeDrop` 和 `CodeDropActivity` 选择同一签名团队。在仓库根目录运行解析器回归测试。

```sh
./Tests/OTPParser/run.sh
```

仓库还包含以下检查与构建工具：

- `./Tests/CopyLifecycle/run.sh <UDID>` 在已启动的 iPhone 模拟器上运行收码与复制生命周期测试。
- `python3 Tests/Design/contrast.py` 对照 [DESIGN.md](DESIGN.md) 校验浅色与深色模式对比度。
- `python3 Shortcuts/build_shortcuts.py` 在 macOS 上重新生成并签名内置快捷指令模板。
- 模型训练与评估见 [Training/README.md](Training/README.md)，`site/` 官网项目的构建方式见 [site/README.md](site/README.md)。

## 支持与反馈

快捷指令配置说明见[支持与常见问题](https://codedrop-app.pages.dev/support/)。如有问题或建议，欢迎提交 [GitHub Issue](https://github.com/hhshii/CodeDrop/issues) 或[通过邮件联系 CodeDrop](mailto:sngfw123@gmail.com)。
