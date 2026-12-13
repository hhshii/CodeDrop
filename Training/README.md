# CodeDrop 验证码模型训练

在仓库根目录运行 `python3 Training/train.py`。脚本使用 Python 3.9+ 标准库，打印各轮评估结果，并把通用实验模型写入 `Training/model.json`。运行 `python3 Training/train.py --model format-33` 导出训练过括号标签格式的实验模型到 `Training/model-format.json`。可以通过 `--output` 指定其他输出路径。

## 添加样本

在 `templates.json` 对应训练批次中加入新的脱敏模板。用 `{code}`、`{code4}` 或 `{code8}` 标注期望提取的位置。用 `{id}`、`{parcel}`、`{amount}` 等保留干扰数字的位置。含 `{first}` 和 `{second}` 的模板用于验证应当放弃选择的场景。

同一来源或措辞相近的模板放在同一个模板组。训练批次用于拟合权重，`validation` 用来选模型及门槛，其他留出组用来检查选出的模型。脚本会拒绝重复组名和归一化后重复的模板。同一模板生成的多条短信只能体现数字、格式等变体，评估时应同时看模板数和短信数。

## 看评估结果

`correct` 是返回正确数字的短信数，`missed` 是含目标码却没有返回正确数字的短信数。`false_accepts` 统计输出错误数字的情况，包括从含验证码的短信里挑错数字，以及对没有目标码的短信给出了结果。错选同时计入 `missed` 和 `false_accepts`。

当前样本均为合成短信。`model.json` 和 `model-format.json` 保存的是 Python 实验权重。App 使用下面的实体标注模型，并优先保留明确的格式匹配。新增样本时，用未参与调参的真实脱敏模板另做一轮验证。

## 短信格式参考

训练中的 `formatTrain` 覆盖数字和标签的前后顺序、带用途的括号标签、订单号混入和只有安全提示的短信。`formatHoldout` 使用另一批模拟服务和文本检查这些格式。公开模板只用于参考措辞，验证数字、账号和品牌均使用合成内容。 [腾讯云短信模板示例](https://cloud.tencent.com/document/product/382/39031) · [个推短信格式说明](https://docs.getui.com/sms/word/)

App 的解析器回归可在仓库根目录运行。

```sh
Tests/OTPParser/run.sh
```

该脚本验证数字规范化、验证码与服务商、干扰数字和冲突拒绝。命令行测试包没有内置 App 模型。要比较规则和当前模型，请用下方的 `--evaluate` 命令。

## 训练 App 使用的实体模型

模型用 Create ML 的 `MLWordTagger` 训练。训练和推理前会对数字做等长掩码。App 通过 Natural Language 的 `NLTagger` 执行 Core ML 模型，再用验证码上下文筛选候选。训练脚本用独立留出的短信模板比较规则和实际模型组合。

```sh
codedrop_tag_train=$(mktemp -d)
swiftc -swift-version 6 -parse-as-library -module-cache-path "$codedrop_tag_train/cache" \
  Shared/OTPText.swift CodeDrop/OTPParser.swift CodeDrop/OTPContextRanker.swift \
  CodeDrop/OTPEntityTagger.swift CodeDrop/CodeHistory.swift Training/TrainWordTagger.swift -o "$codedrop_tag_train/train"
"$codedrop_tag_train/train" --evaluate Training/templates.json CodeDrop/OTPEntities.mlmodel
```

`--evaluate` 只读取已有模型，评估全部合成模板，包括训练样本。结果用于回归对比，不能估计真实短信的识别率。需要重新训练时，去掉 `--evaluate` 并指定新模型的输出路径。

```sh
"$codedrop_tag_train/train" Training/templates.json "$codedrop_tag_train/OTPEntities.mlmodel"
```
