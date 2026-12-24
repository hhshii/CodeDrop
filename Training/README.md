# CodeDrop 验证码识别词典与模型训练

CodeDrop 的线上运行时采用**三阶段纯端侧识别管线**，无需 Core ML 运行时冷启动，在不具备 Apple 智能的设备上同样完整工作：

1. **确定性规则解析**（[`CodeDrop/OTPParser.swift`](../CodeDrop/OTPParser.swift)）：脚本掩码快速路径、WebOTP、前导零保留与明确干扰/冲突排除。
2. **UTF-8 Aho-Corasick 词典自动机 + 纯 Swift GBDT 候选打分器**（[`CodeDrop/OTPLexiconAutomaton.swift`](../CodeDrop/OTPLexiconAutomaton.swift)、[`CodeDrop/OTPCandidateScorer.swift`](../CodeDrop/OTPCandidateScorer.swift)、[`CodeDrop/OTPGBDTModel.swift`](../CodeDrop/OTPGBDTModel.swift)）：单遍 UTF-8 扫描 + 约 24 KB 纯 Swift 梯度提升树（约 1.86 µs/条）。
3. **可选端侧 Apple 智能兜底**（[`CodeDrop/AppleIntelligenceOTP.swift`](../CodeDrop/AppleIntelligenceOTP.swift)）：仅当 GBDT 判定为灰区（`.grayZone`）且用户主动开启开关时，通过 `FoundationModels` 在 `[C1]`/`[C2]` 脱敏占位文本上做受限选择。

---

## 主生产管线（Option 3）

两步构建脚本均仅依赖 **Python 3.9+ 标准库**（零 NumPy / LightGBM 外部依赖），在仓库根目录执行即可产出直接编入 App 的 Swift 源码。

### 1. 生成 UTF-8 Aho-Corasick 词典自动机

```sh
python3 Training/generate_automaton.py
```

- **输入**：[`Training/lexicon.json`](lexicon.json)
  - 统一维护 12 个语义类别：`strongLabel`、`shortLabel`、`authPurpose`、`inputAction`、`expiry`、`secrecy`、`refBefore`、`refAfter`、`otherPurpose`、`destination`、`passiveStatus`、`distraction`。
  - 当前包含 **1,470** 条小写模式（含非 ASCII 大小写变体展开后共 **1,691** 条 UTF-8 条目），覆盖 28+ 种语言；每条配置 `wordBoundary` 以防止 ASCII 短词误命中（例如 `barcode`、`shipping`、`photoshop`）。
- **输出**：[`CodeDrop/OTPLexiconAutomaton.swift`](../CodeDrop/OTPLexiconAutomaton.swift)
  - 生成行位移压缩的扁平 `UInt64` 查表数组（12,241 个状态、12,528 个转移槽位、2,260 条输出）以及脚本掩码快筛 `scriptMask(of:)`。
  - 同时在 `Training/generate_automaton.py` 中暴露与 Swift 字节偏移完全一致的 `scan_lexicon(text)` 和 `script_mask(text)`，确保训练与端侧推理零特征偏差。
- 可选参数：`--lexicon <path>`、`--output <path>`。

### 2. 训练并导出纯 Swift GBDT 候选打分模型

```sh
python3 Training/train_gbdt.py
```

- **训练数据与防泄漏切分**：
  - 严格仅在 `Training/templates.json` 的训练批次（`seed`、`train`、`refine`、`formatTrain`）及其确定性合成增强（分组码 `123-456` / `12 34 56`、冒号子句边界、发件人前缀、URL 与完成态负样本）上拟合。
  - 在 `validation` + `formatValidation` 上以**零误报（FA = 0）**为最高优先级标定三档决策阈值：
    - `acceptThreshold = 0.65`（高置信直接接受）
    - `minMargin = 0.30`（多候选时 Top-1 与 Top-2 的最小概率间隔）
    - `grayZoneFloor = 0.25`（低于此值直接拒绝，介于 `grayZoneFloor` 与 `acceptThreshold` 之间路由至灰区）
  - 在 4 个独立留出集（`test`、`audit`、`challenge`、`formatHoldout`）上评估并打印明细，当前留出集合计 **0 误报**（`FA = 0`，直接接受率 `160/164 = 97.6%`，负样本灰区泄漏 `0/250`）。
- **模型结构与特征**：
  - 默认训练 **48 棵树**（最大深度 4、共 670 个节点，学习率 `0.12`，L2 正则 `2.0`，负样本权重 `1.5`）。
  - **34 维 UTF-8 字节级候选特征**（不依赖分词器，与 [`CodeDrop/OTPCandidateScorer.swift`](../CodeDrop/OTPCandidateScorer.swift) 逐字节一致）：
    - 候选自身属性（0..5）：位数、是否 6 位、是否分组格式、候选数、是否重复出现、相对位置。
    - 同子句左右距离衰减与阻断守卫（6..23）：12 类词典命中在同子句窗口内的距离分数。
    - 跨子句/同段落信号（24..29）：相邻子句的强标签、认证意图（受前句完成态 `passiveStatus` 抑制）、有效期、保密提示等。
    - 结构与关系特征（30..33）：右侧括号标签、左侧直连分隔/系动词、并列选择（`或`/`or`）、URL 上下文。
- **输出**：[`CodeDrop/OTPGBDTModel.swift`](../CodeDrop/OTPGBDTModel.swift)（约 24 KB，纯 Swift 静态数组，零堆分配推理）。
- 可选参数：`--output <path>`、`--trees`、`--depth`、`--lr`、`--reg-lambda`、`--neg-weight`、`--dump-errors`。

### 3. 运行解析器与打分器回归测试

修改 `lexicon.json`、`templates.json` 或重新生成 Swift 文件后，在仓库根目录运行回归测试：

```sh
./Tests/OTPParser/run.sh
```

脚本会直接编译并执行规则解析、词典自动机脚本掩码、GBDT 候选打分器、服务名提取、跨脚本与冲突拒绝等全部回归用例。

---

## 添加模板与查看评估指标

### 添加样本

在 [`Training/templates.json`](templates.json) 对应批次中加入新的脱敏模板：

- 用 `{code}`、`{code4}` 或 `{code8}` 标注期望提取的验证码位置。
- 用 `{id}`、`{parcel}`、`{amount}`、`{phone}`、`{year}` 等保留干扰数字位置。
- 含 `{first}` 和 `{second}` 的模板用于验证存在多个并列码时必须放弃选择。
- 同一来源或措辞相近的模板归入同一模板组，避免切分泄漏。训练脚本会拒绝重复组名与归一化后重复的模板。
- 新增词典词条时，在 [`Training/lexicon.json`](lexicon.json) 中一律使用小写 UTF-8 文本，并根据词形设置 `wordBoundary`，修改后先运行 `python3 Training/generate_automaton.py`，再运行 `python3 Training/train_gbdt.py`。

### 评估指标说明

- `FA` / `false_accepts`：误报数，包括对无验证码短信输出了数字，以及从含验证码短信中挑错了数字。
- `accept` / `correct`：高置信度直接返回正确验证码的短信数。
- `missed`：含目标验证码但未被直接正确返回的短信数（挑错数字会同时计入 `missed` 与 `FA`）。
- `grayPos` / `grayNeg`：落入灰区的正/负样本数（正样本可交给可选端侧 Apple 智能进一步判定；负样本应尽量保持为 0）。

### 短信格式参考

`formatTrain` 与 `formatHoldout` 覆盖数字和标签的前后顺序、带用途的括号标签、订单号混入及纯安全提示等常见版式。公开文档仅用于参考措辞结构，样本中的数字、账号与品牌均为合成脱敏内容：[腾讯云短信模板示例](https://cloud.tencent.com/document/product/382/39031) · [个推短信格式说明](https://docs.getui.com/sms/word/)

---

## 历史与基线对比工具（非运行时主路径）

以下脚本仅作为历史基线与离线对比保留；**当前 App 运行时不再使用 Core ML 进行验证码识别**。

### 1. 纯 Python 线性/规则实验基线（`Training/train.py`）

用于早期特征权重实验对比，仅依赖 Python 3.9+ 标准库：

```sh
python3 Training/train.py
python3 Training/train.py --model format-33
```

分别将实验权重输出到 `Training/model.json` 和 `Training/model-format.json`（可用 `--output` 指定路径）。

### 2. 历史 Core ML `MLWordTagger` 基线评估（`Training/TrainWordTagger.swift`）

早期基于 Create ML `MLWordTagger` + Natural Language `NLTagger` 的实体标注基线工具，保留用于离线对比旧模型 [`Training/OTPEntities.mlmodel`](OTPEntities.mlmodel)（已不随 App 打包） 与当前规则/GBDT 管线的表现：

```sh
codedrop_tag_train=$(mktemp -d)
swiftc -swift-version 6 -parse-as-library -module-cache-path "$codedrop_tag_train/cache" \
  Shared/OTPText.swift \
  CodeDrop/{OTPParser,OTPContextRanker,OTPLexiconAutomaton,OTPGBDTModel,OTPCandidateScorer,CodeHistory}.swift \
  Training/{OTPEntityTagger,TrainWordTagger}.swift -o "$codedrop_tag_train/train"
"$codedrop_tag_train/train" --evaluate Training/templates.json Training/OTPEntities.mlmodel
```

`--evaluate` 仅读取已有 `.mlmodel` 并在全量合成模板上打印对比结果；如需离线重训基线 `.mlmodel`，去掉 `--evaluate` 并指定临时输出路径：

```sh
"$codedrop_tag_train/train" Training/templates.json "$codedrop_tag_train/OTPEntities.mlmodel"
```
