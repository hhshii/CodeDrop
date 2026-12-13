# 从 Google Design 到 CodeDrop

## 原文在站点里的位置

[Google in the AI Era](https://design.google/library/google-ai-era-visual-identity) 是 [Google Design 文库](https://design.google/library) 的品牌案例。文章按智能提示、色彩、图标、字标和整体演进分节。正文里的字体链接直接通向 [Making Google Sans Flex](https://design.google/library/google-sans-flex-font)。页面还配置了按主题推荐的 Related 区域。下文把同站专题、Material 实现资料和 iOS 指南分别列出，便于以后从原始资料复查。

## 五段嵌入演示

按原文顺序对每段影片等距抽取 15 帧，观察注意力的落点。时间为视频总长，不能直接用作按钮或转场时长。下表是观察和本项目的取舍。

| 片段 | 画面发生的变化 | 对 CodeDrop 的决定 |
|---|---|---|
| 总览，约 50 秒 | 细光线出现在输入或操作附近，随后让位给答案 | 在同一页编辑和校对。出现候选时，数字取代输入提示 |
| Energy，7.75 秒 | 轮廓从局部边缘扩展成完整曲面，色彩随形状聚拢 | 水滴落下时涟漪短暂扩散，收到验证码后同一位置显示倒计时环。静止时不循环 |
| 产品示例，5 秒 | 搜索、输入和图片操作保留各自的外壳，共享局部颜色变化 | 手动输入、收码、历史页共用反馈语义，保留各自的 iOS 控件 |
| 图标组，9.5 秒 | 主色区分不同工具，图形叠合后显出识别细节 | 共用水滴轮廓和三个消息点。灵动岛小尺寸去除细碎的高光 |
| 字标演进，约 8 秒 | 展示用字标历经字形调整，仍有稳定轮廓 | 标题、验证码和说明分工。只有验证码与计时需要等宽数字 |

## 延伸阅读与取舍

| 资料 | 可复用的设计判断 | 在本项目中的检验 |
|---|---|---|
| 直链 · [Making Google Sans Flex](https://design.google/library/google-sans-flex-font) | 小字号、不同文字系统和易混字符要分开解决 | 系统正文字体随字号变化。4、6、8 位数字不截断，前导零保留，字标不挤导航 |
| 同站 · [Illustrating the Gemini App](https://design.google/library/gemini-ai-visual-design) | 清晰的前缘与逐渐变淡的尾部可以指示方向，动效需要起点和终点 | 后台识别无需打开页面，真实收码后直接展示来源与分组数字 |
| 同站 · [Making Motion Meaningful](https://design.google/library/making-motion-meaningful) | 共享元素帮助追踪位置，多个交叉位移会混淆注意力 | 轻扫时来源和数字在固定位置更新。计时随记录切换，过期提示跟随屏幕中的记录 |
| 同站 · [Material 3 Expressive 研究](https://design.google/library/expressive-material-design-google-research) | 视觉层级应缩短寻找关键动作的过程。去掉文字、打乱熟悉的列表结构可能降低可用性 | 首次突出设置，日常展示最近自动收码与提醒状态，收到后突出复制。历史仍是原生纵向搜索列表 |
| 同站 · [Colors Change](https://design.google/library/colors-change) 与 [品牌在 Material 中的落地](https://design.google/library/staying-true-to-your-identity-material-branding) | 前景与背景成对校验，品牌延伸到措辞和触感 | 靛蓝色用于主动作，选择用淡蓝紫色承托。复制成功伴随勾号、文字和触感，报错时说明如何修改 |
| 同站 · [AI 图标研究](https://design.google/library/ai-sparkle-icon-research-pozos-schmidt) | 图标可能让人联想到 AI，却无法准确说明操作结果 | 不用星光图标暗示模型运行。按钮写清「只识别」「复制验证码」，只展示真实收码结果 |
| 同站 · [全球无障碍设计](https://design.google/library/designing-global-accessibility-part-1) 与 [无障碍研究方法](https://design.google/library/designers-guide-accessibility-research) | 阅读方向、触摸精度、弱视和旁观者都会改变使用风险 | 检查双向文字、辅助字号、图标和可听反馈。主动播报不包含数字，锁屏不显示验证码 |
| Material 实现 · [交互处理](https://developer.android.com/develop/ui/compose/touch-input/user-interactions/handling-interactions) 与 [语义](https://developer.android.com/develop/ui/compose/accessibility/semantics) | 按下、松手、取消和任务完成是不同事件 | 按压可撤销。成功态由写入结果触发，按钮和装饰不重复朗读 |
| iOS 核对 · [动效](https://developer.apple.com/design/human-interface-guidelines/motion)、[无障碍](https://developer.apple.com/design/human-interface-guidelines/accessibility)、[实时活动](https://developer.apple.com/design/human-interface-guidelines/live-activities) | 动效可中断，关掉动画仍能理解状态。系统表面只保留必要信息 | 轻点与长按有明确结果。用系统粘贴控件，保留解锁限制。模拟器预览与真机活动分别验收 |

Google 的眼动数据、品牌识别率和 Android 组件参数不能代替本 App 的测量。这里采用的是可检验的设计判断。颜色、时长和布局均为 CodeDrop 的选择。公开参考片只用于研究，没有作为资源引入工程。

## 交互验收

按是否有自动收码记录以及当前码是否有效分别检查概览。验证实际收码与权限状态相互独立，清空历史后不再显示已删除的来源和时间。

- 使用独立测试副本和合成短信，检查首次设置、自动化记录、手动输入、连续收码、前导零、八位码、轻扫切换、历史筛选和灵动岛样式切换。
- 在深浅色和辅助字号下检查关键状态。辅助字号隐藏装饰环，保留数字、来源、剩余时间和可操作的按钮。
- `python3 Tests/Design/contrast.py` 对照设计规范、颜色资源和 Swift 实现。靛蓝主题的 24 组静态配色最低为 6.04∶1。此测试不覆盖系统禁用态、渐变背景和全部合成像素。
- 解析、历史和复制生命周期分别由 `Tests/OTPParser/run.sh`、`Tests/HistoryPerformance/run.sh` 和 `Tests/CopyLifecycle/run.sh` 覆盖。模拟器无法替代真机短信触发、锁屏复制和完整旁白听读。
