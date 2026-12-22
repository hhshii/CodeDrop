# Agent 自迭代质量门槛（CodeDrop OTP 识别引擎）

本文档定义面向 Agent 自动迭代优化 `OTPParser`、`OTPLexiconAutomaton`、`OTPCandidateScorer`、`OTPGBDTModel` 与 `AppleIntelligenceOTP` 的硬性质量门槛与防过拟合纪律。

---

## 1. 铁律（硬约束，违反即终止）

1. **禁止真实验证码与真实个人信息**：所有新增样本、测试和日志必须为合成脱敏文本。域名仅允许 RFC 2606 保留后缀（`.example` / `.invalid` / `.test` / `.localhost`），号码仅允许合成占位数字。
2. **禁止训练集污染（Zero Benchmark Leakage）**：
   - 严禁把 `Benchmark/corpus.jsonl` 中的句子直接抄进 `Training/templates.json`。
   - 必须通过根因修复（通用词形/边界规则、语言无关结构特征、独立的新合成模板）提升指标，且保持 `training_fingerprint_overlap == 0`、`swift_fixture_overlap == 0`。
3. **禁止跳过端侧一致性校验**：修改 `Training/lexicon.json` 或特征提取逻辑后，必须重新运行 `generate_automaton.py` 与 `train_gbdt.py`，并在独立 Benchmark 上验证 Python ↔ Swift 逐字节一致性 `total_mismatches == 0`（特征与概率误差 `<= 1e-5`）。
4. **严禁单向放宽安全门槛**：误报数（`FA`）与负样本灰区泄漏（`grayNeg`）只允许持平或下降，不得为了换取召回率而放宽。

---

## 2. 两级质量门槛配置（`Benchmark/quality_gates.json`）

| 维度 | `ci_regression`（不退化棘轮） | `release_target`（发布毕业门槛） |
|---|---|---|
| 语料防泄漏与脱敏 | `train_overlap == 0`, `swift_overlap == 0`, `domain_violations == 0` | 同左 |
| Python ↔ Swift 一致性 | `mismatches == 0`, `max_feat_diff <= 1e-5`, `max_prob_diff <= 1e-5` | 同左 |
| 原 4 留出集 Swift 复验 | Pipeline & Stage2 `FA == 0`, `Recall >= 97.5%`, `grayNeg == 0` | 同左 |
| 独立 Benchmark 完整三阶段 `FA` | `<= 2`（Build 16 基线）且不得高于 baseline | **`== 0`** |
| 独立 Benchmark Stage 1 负样本 `FA` | `<= 1` | **`== 0`** |
| 独立 Benchmark 完整三阶段 Direct Recall | `>= 89.5%`（`multilingual >= 88.5%`, `distractor >= 97.0%`, `non_zh_en >= 87.0%`） | **`>= 95.0%`**（`multilingual >= 95.0%`, `distractor >= 97.5%`, `non_zh_en >= 94.0%`） |
| 独立 Benchmark 负样本灰区泄漏 (`grayNeg_rate`) | `<= 0.0%` | `<= 1.0%`（Stage 2 独立 `<= 2.0%`） |
| 独立 Benchmark Stage 2 独立 `FA` / Recall | `FA <= 5`, `Recall >= 81.5%` | **`FA == 0`**, **`Recall >= 92.0%`** |
| Stage 3 `AppleIntelligenceOTP` 契约 | 非零数字泄露 `== 0`, `>8` 候选拒绝, 无字母拒绝, `[C1]` 碰撞 `<= 1` | 非零数字泄露 `== 0`, `>8` 候选拒绝, 无字母拒绝, **`[C1]` 碰撞 `== 0`** |
| 冷缓存延迟 p99 (`swiftc -O -wmo`) | `automaton <= 5 µs`, `scorer <= 25 µs`, `pipeline <= 1000 µs` | `automaton <= 2 µs`, `scorer <= 15 µs`, `pipeline <= 600 µs` |
| 棘轮规则（对比 baseline） | 禁止 FA / grayNeg 上升；Recall 降幅 `<= 0.5%`；scorer p50 增幅 `<= 35%` | 禁止 FA / grayNeg 上升；Recall 降幅 `== 0.0%`；scorer p50 增幅 `<= 25%` |

---

## 3. Agent 自迭代闭环命令

每次迭代修改代码、词典或训练模板后，必须按顺序执行以下 6 步，任一步非零退出即回滚或修正：

```sh
# 1. 校验语料未漂移且满足脱敏/防泄漏约束
python3 Benchmark/generate_corpus.py --check

# 2. 若修改了 Training/lexicon.json 或 Training/templates.json，重新生成自动机与 GBDT
python3 Training/generate_automaton.py
python3 Training/train_gbdt.py

# 3. 运行原有 323 项解析器与服务商回归测试
./Tests/OTPParser/run.sh

# 4. 运行新增 Swift 6 三阶段与灰区契约回归测试
./Tests/OTPBenchmark/run.sh

# 5. 运行独立 Benchmark（Swift 编译执行 + Python 一致性校验 + 原留出集复验）
python3 Benchmark/run_benchmark.py --json-out Benchmark/reports/latest.json --md-out Benchmark/reports/latest.md

# 6. 运行质量门槛判定（日常不退化用 ci_regression；发版验收用 release_target）
python3 Benchmark/check_gates.py --report Benchmark/reports/latest.json --profile ci_regression
python3 Benchmark/check_gates.py --report Benchmark/reports/latest.json --profile release_target
```

当一次迭代把 `FA` 压低或把 `Recall` 稳定抬高并合并主干后，同步更新：
1. 新的 baseline 快照（如 `Benchmark/reports/baseline_build17.json`）；
2. 收紧 `Benchmark/quality_gates.json` 中 `ci_regression` 的上限/下限；
3. 收紧 `Tests/OTPBenchmark/main.swift` 中 `runCorpusRatchetCheck` 的棘轮断言，确保已修复缺陷永不回退。

---

## 4. Build 16 独立审计暴露的优先修复清单（迈向 `release_target`）

以下 8 项问题均已在 `Benchmark/reports/baseline_build16.json` 中复现，可按安全优先顺序逐项闭环：

1. **[P0 · Stage 1 FA]** `CodeDrop/OTPParser.swift` `shortBefore` / `otherPurpose`：`"Building lobby door code is 1389 ..."` 被 `shortBefore` 直接接受；应补充 `door|gate|room|wifi|wi-fi|building|lobby|entry|garage|alarm|safe|pin-pad` 到 `otherPurpose`（或限制 `shortBefore` 要求上下文出现服务名/安全语境）。
2. **[P0 · Stage 2 + Pipeline FA]** `CodeDrop/OTPCandidateScorer.swift` / `Training/lexicon.json`：`"Text 39970 to confirm your dentist appointment"` 因 `confirm` 命中 `authPurpose`（模型中 `same_authPurpose_R` 占 51/311 次分裂）在 Stage 2 以 `0.9577` 误报；应将 `"text <digits> to"` / `"reply <digits> to"` 纳入发送指令拒识，并收紧泛动词 `confirm` 在无账号/登录/支付/身份语义时的权重。
3. **[P0 · Stage 2 FA]** `CodeDrop/OTPCandidateScorer.swift` 三个结构性缺口：
   - `alternativeTokens` 缺失 `,` 与 `、`（对比 `OTPParser.swift:248`），导致 `"Your 2FA backup recovery codes: 547491, 648200, 189887"` 在 Stage 2 单独运行时误报（`0.9871`）。
   - `copulaLiterals` 包含波兰语 `"to"`，在英文 `"send this OTP to 88421"` / `"forward your verification code to 99412"` 中反被误判为直连系动词（`hasImmediateSeparatorLeft = 1.0`），且 `destination` 固定短语无法匹配中间夹词的 `send ... to`。
   - Stage 2 未感知 WebOTP 冲突行（`@host #code`），目前仅依赖 Stage 1 拦截。
4. **[P1 · Stage 2 潜在 Bug]** `CodeDrop/OTPCandidateScorer.swift:268-276, 333-344` 与 `Training/train_gbdt.py:648-655, 717-729`：右侧阻断器记录 `minRightBlockerEnd` 并用 `h.startUTF8 < minRightBlockerEnd` 判断，导致多词 `otherPurpose`（如 `"country code"` `[15..27]`）无法屏蔽其后缀词（`"code"` `[23..27]`），使 `same_shortLabel_R` 泄露。应改为记录 `minRightBlockerStart` 并检查 `h.endUTF8 <= minRightBlockerStart`。
5. **[P1 · Aho-Corasick 国际化]** `Training/generate_automaton.py` 与 `CodeDrop/OTPLexiconAutomaton.swift`：
   - 土耳其语大写带点 `İ`（U+0130）未被 Python `'i'.upper()` 展开，导致 `"GİRİŞ KODUNUZ"` 漏检；
   - `_expand_non_ascii_case_variants` 未展开多词非 ASCII 短语的词首大写（如俄语 `"Код Подтверждения"`）；
   - `wordBoundary` 仅检查 ASCII 字母（`isASCIILetter`），对西里尔/拉丁扩展复合词（如 `"штрихкод"`、`"промокод"`）无效；
   - `sameClauseMaxBytes = 64` 按 UTF-8 字节截断，在泰语/CJK/天城文等 3 字节脚本下仅约 21 字符，导致 `"รหัส OTP สำหรับเข้าสู่ระบบดาราเพย์คือ ๘๑๙๘๘๑"` 的强标签被挤出同子句窗口。
6. **[P1 · 多语言训练覆盖]** `Training/templates.json` 仅含中/英模板，导致 34 维特征中有 **14 维在 48 棵树中分裂次数为 0**（包括 `same_shortLabel_L/R`、`same_expiry_L/R`、`cross_expiry`、`same_secrecy_R`、`hasBracketedLabelRight`、`hasImmediateSeparatorLeft`），同时 `relativePosition` 占 24 次分裂；需补充多语言合成训练模板并修正 `templates.json` 中 `"本次操作请用 {code}。"` 与 `CodeFixtures.swift:99`（期望 `nil`）的标签冲突。
7. **[P1 · Stage 3 灰区安全]** `CodeDrop/AppleIntelligenceOTP.swift`：当原始短信已包含字面量 `[C1]` 时（如 `gz-adv-004`），`Candidates` 直接拼接未转义文本会与占位符冲突；建议在生成占位符前转义或剔除输入中的 `\[C\d+\]` 字面量，并用明确的不可信数据定界符包裹消息。
8. **[P2 · 灰区路由利用]** `CodeDrop/CodeInbox.swift:237` 忽略了 `OTPScoreDecision.grayZone(best:confidence:)` 返回的 `best` 与 `confidence`，且 `AppleIntelligenceOTP.Candidates` 基于 `OTPParser.eligibleRanges` 而非 Stage 2 过滤结果，可在后续迭代中对齐两阶段的候选过滤口径。
