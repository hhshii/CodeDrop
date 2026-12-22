# CodeDrop Independent OTP Benchmark

独立于 `Training/templates.json` 与 `Tests/OTPParser/` 的合成脱敏评测基准，用于验证 CodeDrop 三阶段端侧识别管线（`OTPParser` → `OTPLexiconAutomaton + OTPGBDTModel` → `AppleIntelligenceOTP` 灰区契约）。

## 目录结构

| 路径 | 作用 |
|---|---|
| `Benchmark/generate_corpus.py` | 确定性合成脱敏语料生成器 + 防泄漏/域名卫生校验器（仅 Python 3.9+ stdlib） |
| `Benchmark/corpus.jsonl` | 257 条独立合成脱敏样本（144 正样本 / 113 负样本，覆盖 30 种语言） |
| `Benchmark/SwiftEval/main.swift` | 直接链接 `Shared/` 与 `CodeDrop/` 生产源码的 Swift 6 评测器 |
| `Benchmark/run_benchmark.py` | 一键编译运行 Swift 评测、Python↔Swift 逐字节一致性校验、原留出集复验与报告生成 |
| `Benchmark/quality_gates.json` | 机器可读质量门槛（`ci_regression` 不退化棘轮 + `release_target` 发布毕业门槛） |
| `Benchmark/check_gates.py` | 质量门槛检查器（返回退出码 0/1） |
| `Benchmark/AGENT_QUALITY_GATES.md` | Agent 自迭代闭环规范与 Build 16 问题修复清单 |
| `Benchmark/reports/baseline_build16.{json,md}` | Build 16 (`909b0122`) 独立评测基线快照 |
| `Tests/OTPBenchmark/{main.swift,run.sh}` | Swift 6 回归测试套件（覆盖 Aho-Corasick、GBDT、Stage 3 灰区契约及独立语料棘轮） |

## 快速运行

```sh
# 1. 校验语料卫生与防泄漏
python3 Benchmark/generate_corpus.py --check

# 2. 运行 Swift 6 回归测试
./Tests/OTPParser/run.sh
./Tests/OTPBenchmark/run.sh

# 3. 运行独立 Benchmark 并生成报告
python3 Benchmark/run_benchmark.py --json-out Benchmark/reports/latest.json --md-out Benchmark/reports/latest.md

# 4. 运行质量门槛校验
python3 Benchmark/check_gates.py --report Benchmark/reports/latest.json --profile ci_regression
```

## Build 16 (`909b0122`) 独立验证摘要

- **原仓库 4 留出集复验**（Swift 实测）：Stage 2 独立与完整三阶段均为 **`FA = 0`、`160/164 (97.6%)`、`grayNeg = 0/194`**（文档中的 `0/250` 为 4 留出集 194 条 + 2 验证集 56 条合计）；但 `templates.json` 100% 仅含中英文，且 4 条漏检均为与 `CodeFixtures.swift:99` 标签矛盾的 `"本次操作请用 {code}。"`。
- **独立 Benchmark 实测（257 条、30 语言、0 模板重叠）**：
  - Python ↔ Swift 逐字节一致性：**0 偏差**（max feature Δ `2.95e-8`，max prob Δ `2.85e-8`）。
  - 完整三阶段管线：**`FA = 2`**、Direct Recall **`129/144 (89.6%)`**（非中英 `87.4%`，复杂数字干扰 `97.5%`）、`grayPos = 4`、`grayNeg = 0/113`。
  - Stage 2 (Aho-Corasick + GBDT) 独立：**`FA = 5`**、Direct Recall **`118/144 (81.9%)`**、`grayPos = 6`、`grayNeg = 0/113`。
  - 详见 [`Benchmark/reports/baseline_build16.md`](reports/baseline_build16.md) 与 [`Benchmark/AGENT_QUALITY_GATES.md`](AGENT_QUALITY_GATES.md)。
