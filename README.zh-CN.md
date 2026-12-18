<p align="center">
  <img src="site/public/favicon.svg" width="112" height="112" alt="CodeDrop 应用图标">
</p>

<h1 align="center">CodeDrop</h1>

<p align="center">
  <strong>适用于 iPhone 和 iPad 的端侧验证码捕获与填充工具。</strong><br>
  1 条全能快捷指令 · 灵动岛与锁屏隐私 · 无剪贴板系统自动填充 · 微秒级纯 Swift 识别引擎
</p>

<p align="center">
  <a href="README.md" lang="en">English</a> · <strong>简体中文</strong>
</p>

<p align="center">
  <a href="https://codedrop-app.pages.dev"><strong>官方网站</strong></a> ·
  <a href="https://codedrop-app.pages.dev/support/"><strong>配置指南与常见问题</strong></a> ·
  <a href="https://codedrop-app.pages.dev/privacy/"><strong>隐私政策</strong></a>
</p>

<p align="center">
  <code>iOS 26+ &amp; iPadOS 26+</code> · <code>Swift 6</code> · <code>100% 端侧运行</code> · <code>零网络请求</code> · <code>无需 Apple 智能</code>
</p>

---

## 简介

CodeDrop 仅通过**一条 Apple「快捷指令」通知自动化**，在本机实时提取短信、邮件（Apple 邮件 / Gmail / Outlook）、银行与社交 App 通知中的验证码。验证码会即时呈现在灵动岛、锁屏实时活动与主屏幕小组件中，支持收码自动复制、点按免跳转复制，或通过 iOS 系统自动填充直接从键盘栏一键填入，全程不打断当前操作。

## 三种零打扰填码方式

| 方式 | 工作方式 | 剪贴板占用 | 默认状态 |
|---|---|---|---|
| **收码自动复制** | 收到验证码即自动写入剪贴板，45 秒后自动清除 | 仅限本机（45 秒过期） | 默认开启（设置可关） |
| **灵动岛与小组件** | 在灵动岛或主屏幕小组件上点按「复制」，原地写入无需切换 App | 仅限本机（45 秒过期） | 1 条自动化自动就绪 |
| **系统自动填充** | 内置 `CodeDropAutoFill` 扩展，在键盘栏直接填入标准验证码框，与 Apple 密码 / 1Password 并存 | **全程不经过剪贴板** | 在系统设置开启 |

> **通用剪贴板（跨设备粘贴）默认关闭**（`localOnly`）。如需将验证码同步粘贴到附近的 Mac 或 iPad，可在「设置 → 剪贴板」中按需开启「允许跨设备粘贴」。

## 核心亮点

- **统一 1 条全能自动化**。仅需配置 1 条「通知」自动化，即可一次搞定自动收码、45 秒自动复制、灵动岛/小组件点按免跳转复制与到期自动收起；联合读取通知标题、副标题与正文（适配 Gmail 与 Apple 邮件），同时保留 12 语言短信关键词模板与手动粘贴入口。
- **无剪贴板系统自动填充**。在「设置 → 通用 → 自动填充与密码」开启 CodeDrop 后，支持域名匹配、过期自动校验与可搜索选择器，验证码存储于显式访问组隔离的硬件加密本机共享钥匙串，可与现有密码管理器无缝共存。
- **灵动岛与锁屏隐私保护**。4–8 位验证码在灵动岛按位分组展示，锁屏实时活动默认隐匿数字直至解锁；支持卡包式切换最近记录、最多 200 条本地历史检索与 30 秒–60 分钟停留时长自定义。

## 三阶段端侧识别引擎

面向 iOS 后台 `AppIntent` 严苛冷启动与内存约束设计：**零 Core ML 运行时初始化开销**、严格 $O(n)$ UTF-8 单遍扫描、留出集零误报，在不具备 Apple 智能的 iPhone 上同样完整可用。

```text
传入通知 / 短信文本
  ├─ Stage 1: 确定性规则解析器（OTPParser.swift）
  │           Unicode 脚本掩码分流 · WebOTP（@域名 #码）· 智能冒号子句边界
  │           前导零保留 · 订单/金额/卡尾号/并列冲突码严格拦截
  ├─ Stage 2: UTF-8 Aho-Corasick 自动机 + 纯 Swift GBDT（OTPCandidateScorer.swift）
  │           覆盖 28+ 语种 1,470 条语义词条 · 34 维无分词依赖候选跨度特征
  │           48 棵纯 Swift 梯度提升树（24.5 KB）-> 校准概率输出 .accept / .grayZone / .reject
  └─ Stage 3: 可选 Apple 智能灰区兜底（AppleIntelligenceOTP.swift）
              仅在用户开启且落入 .grayZone 灰区时触发 · 候选数字替换为 [C1]/[C2] 脱敏占位
              FoundationModels 结构化 Schema 约束输出 · 5 秒超时 · 不可用时静默降级
```

### 实测性能与精度基准（`swiftc -O -whole-module-optimization`，Swift 6）

| 指标 | 实测结果 | 说明 |
|---|---:|---|
| 脚本掩码分流（`OTPLexiconAutomaton.scriptMask`） | **0.04 µs / 条** | 单遍 UTF-8 位掩码检测 |
| 多模式自动机扫描（`OTPLexiconAutomaton.scan`） | **0.27 µs / 条** | 28+ 语种 1,470 词条，严格 $O(n)$ |
| 完整 GBDT 候选打分（`OTPCandidateScorer.evaluate`） | **1.86 µs / 条** | 34 维特征 + 48 棵树，零 Core ML 冷启动 |
| 规则冷识别（`mixed` / `fresh`） | **67.6 – 93.6 µs** | 模板缓存命中仅 **0.75 µs** |
| 纯 Swift 模型体积（`OTPGBDTModel.swift`） | **24.5 KB** | 较旧版 442 KB `.mlmodel` 缩小 18 倍 |
| 留出集评估（`test` + `audit` + `challenge` + `formatHoldout`） | **0 误报 · 97.6% 召回** | 回收 `160/164`，负样本零落入灰区（`0/250`） |
| 自动回归套件（`./Tests/OTPParser/run.sh`） | **323 / 323 全部通过** | 验证码、服务商、跨文字数字、强负例护栏 |

## 架构级隐私

CodeDrop 不会扫描您的信息或邮件收件箱，也不会将通知或短信正文写入历史记录或持久化存储。全部识别、硬件加密仅限本机的共享钥匙串与系统自动填充均在设备端运行，**零网络请求**、**无需账号**、**无任何第三方 SDK**。详见[隐私政策](https://codedrop-app.pages.dev/privacy/)。

## 项目结构

| 路径 | 说明 |
|---|---|
| `CodeDrop/` | 主 SwiftUI 应用、三阶段识别引擎（`OTPParser.swift`、`OTPLexiconAutomaton.swift`、`OTPCandidateScorer.swift`、`OTPGBDTModel.swift`、`AppleIntelligenceOTP.swift`）、快捷指令 Intent 与引导/设置界面 |
| `CodeDropActivity/` | 实时活动、灵动岛与主屏幕小组件扩展 |
| `CodeDropAutoFill/` | 无剪贴板系统自动填充扩展（[CredentialProviderViewController.swift](CodeDropAutoFill/CredentialProviderViewController.swift)） |
| `Shared/` | UTF-8 文本归一化、服务域名目录与显式访问组共享钥匙串封装 |
| `Shortcuts/` | 统一及 12 语种快捷指令定义与 macOS 签名脚本（`build_shortcuts.py`） |
| `Training/` | 单一事实词典（`lexicon.json`）、自动机生成器（`generate_automaton.py`）、纯 Python GBDT 训练器（`train_gbdt.py`）与合成模板集（`templates.json`） |
| `Tests/` | 323 项解析回归、模拟器生命周期测试、色彩对比度校验与性能基准 |
| `site/` | 中英双语产品官网、三界面交互演示、配置指南与隐私/条款页面 |

## 本地开发

在 Xcode 中打开 `CodeDrop.xcodeproj`，选择 `CodeDrop` 方案及 iPhone/iPad 模拟器。真机运行时请为 `CodeDrop`、`CodeDropActivity` 和 `CodeDropAutoFill` 指定同一签名团队。

```sh
# 构建全部 3 个目标（如未安装 xcodebuild-cached，可替换为原生 xcodebuild）
xcodebuild-cached -project CodeDrop.xcodeproj -scheme CodeDrop \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

# 运行全部 323 项解析与方案三专项回归
./Tests/OTPParser/run.sh

# 重新生成 UTF-8 自动机表与纯 Swift GBDT 模型（仅依赖 Python 3.9+ 标准库）
python3 Training/generate_automaton.py
python3 Training/train_gbdt.py
```

其他检查与工具：

- `./Tests/CopyLifecycle/run.sh <UDID>` — 在已启动的 iPhone 模拟器上验证收码与复制生命周期。
- `python3 Tests/Design/contrast.py` — 对照 [DESIGN.md](DESIGN.md) 校验浅色/深色模式对比度。
- `python3 Shortcuts/build_shortcuts.py` — 在 macOS 上重新生成并签名内置 `.shortcut` 模板。
- [Training/README.md](Training/README.md) — 词典自动机与纯 Python GBDT 训练说明。
- [site/README.md](site/README.md) — 官网本地开发、校验与 Cloudflare Pages 部署指南。

## 支持与反馈

配置说明见[帮助与常见问题](https://codedrop-app.pages.dev/support/)；欢迎提交 [GitHub Issue](https://github.com/hhshii/CodeDrop/issues) 或[邮件联系支持](mailto:sngfw123@gmail.com)。
