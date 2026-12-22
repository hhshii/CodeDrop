# CodeDrop Build 16 独立 Benchmark 与三阶段引擎验证报告

- **Git Commit**: `909b0122a4b8ea44a34a265b3236c8bc716f1ac0`
- **Corpus**: `Benchmark/corpus.jsonl` (`257` 条合成脱敏样本：`144` 正样本 / `113` 负样本，覆盖 `30` 种语言，SHA-256 `e418c261ac8d`)
- **防泄漏校验**: `training_fingerprint_overlap = 0`, `swift_fixture_overlap = 0`, `domain_violations = 0`
- **Python ↔ Swift 逐字节一致性**: `total_mismatches = 0` (max feature Δ = `2.95e-08`, max prob Δ = `2.85e-08`)

## 1. 现有文档宣称 vs 独立验证总览

| 评测集 / 评估模式 | False Accepts (FA) | Direct Recall | Stage 3 灰区可达上限 | 负样本灰区泄漏 (`grayNeg`) |
|---|---:|---:|---:|---:|
| 原仓库留出集 (`templates.json` 4 splits · Stage 2 GBDT 独立) | **0** | **160/164 (97.6%)** | 97.6% | 0/194 (0.0%) |
| 原仓库留出集 (`templates.json` 4 splits · Swift 完整三阶段) | **0** | **160/164 (97.6%)** | 97.6% | 0/194 (0.0%) |
| **独立 Benchmark (Swift 完整三阶段生产管线)** | **2** | **129/144 (89.6%)** | 92.4% | 0/113 (0.0%) |
| **独立 Benchmark (Stage 2 Aho-Corasick + GBDT 独立)** | **5** | **118/144 (81.9%)** | 86.1% | 0/113 (0.0%) |

## 2. 独立 Benchmark 分层指标（Swift 完整三阶段管线）

| 切片 | 样本数 | FA | Direct Recall | Stage 1 命中 | Stage 2 救回 | 灰区正样本 (`grayPos`) | 灰区负样本 (`grayNeg`) |
|---|---:|---:|---:|---:|---:|---:|---:|
| `complex_distractor_otp` | 40 | 0 | 39/40 (97.5%) | 39 | 0 | 1 | 0/0 |
| `gray_zone_probe` | 20 | 0 | 3/6 (50.0%) | 0 | 3 | 1 | 0/14 (0.0%) |
| `multilingual_otp` | 98 | 0 | 87/98 (88.8%) | 80 | 7 | 2 | 0/0 |
| `non_otp_negative` | 99 | 2 | N/A | 0 | 0 | 0 | 0/99 (0.0%) |

### 中英 vs 非中英多语言对比

| 语言组 | 模式 | FA | Direct Recall | 灰区正样本 | 灰区负样本 |
|---|---|---:|---:|---:|---:|
| `zh_en` | 完整三阶段 | 2 | 53/57 (93.0%) | 1 | 0/80 (0.0%) |
| `non_zh_en` | 完整三阶段 | 0 | 76/87 (87.4%) | 3 | 0/33 (0.0%) |
| `zh_en` | Stage 2 独立 | 5 | 45/57 (79.0%) | 3 | 0/80 (0.0%) |
| `non_zh_en` | Stage 2 独立 | 0 | 73/87 (83.9%) | 3 | 0/33 (0.0%) |

## 3. 延迟统计（`swiftc -O -whole-module-optimization`，冷缓存）

| 组件 | p50 (µs) | p95 (µs) | p99 (µs) |
|---|---:|---:|---:|
| `automaton_us` | 0.34 | 0.56 | 0.71 |
| `scorer_us` | 1.51 | 4.39 | 6.71 |
| `stage1_us` | 131.97 | 338.91 | 461.48 |
| `pipeline_us` | 133.05 | 340.10 | 460.82 |

## 4. 关键错误与灰区样本诊断

### 4.1 完整三阶段管线 False Accepts (2)
- `neg-phy-010` (`en` / `physical_misc`, `stage1_found`): chosen=`1389`, expected=`None` — `Building lobby door code is 1389 for deliveries today.`
- `neg-dst-005` (`en` / `destination_shortcode`, `stage2_accept`): chosen=`16410`, expected=`None` — `Text 16410 to confirm your dentist appointment on Tuesday.`

### 4.2 完整三阶段管线 Missed Positives (15)
- `ml-de-004` (`de` / `implicit_action`, `stage3_gray_zone`, s1=`unresolved`, s2=`grayZone`@0.2653): expected=`741161`, top2=`[{'code': '741161', 'prob': 0.2653}]` — `Geben Sie 741161 ein, um Ihre Anmeldung bei CloudDesk zu bestätigen.`
- `ml-es-004` (`es` / `implicit_action`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`862544`, top2=`[{'code': '862544', 'prob': 0.0349}]` — `Ingresa 862544 para confirmar el inicio de sesión en tu cuenta EstrellaPay.`
- `ml-pt-003` (`pt` / `implicit_action`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`493716`, top2=`[{'code': '493716', 'prob': 0.0349}]` — `Digite 493716 no aplicativo para confirmar seu acesso à conta EstrelaBanco.`
- `ml-tr-002` (`tr` / `turkish_dotted_I`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`141614`, top2=`[{'code': '141614', 'prob': 0.0376}]` — `YILDIZBANK GİRİŞ KODUNUZ: 141614. 5 dakika geçerlidir.`
- `ml-tr-003` (`tr` / `implicit_action`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`369628`, top2=`[{'code': '369628', 'prob': 0.1305}]` — `YıldızBank hesabınıza girişi onaylamak için 369628 girin.`
- `ml-th-002` (`th` / `thai_digits`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`819881`, top2=`[{'code': '819881', 'prob': 0.0376}]` — `รหัส OTP สำหรับเข้าสู่ระบบดาราเพย์คือ ๘๑๙๘๘๑`
- `ml-ar-004` (`ar` / `implicit_action`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`238568`, top2=`[{'code': '238568', 'prob': 0.0349}]` — `أدخل 238568 للتحقق من تسجيل الدخول إلى حسابك في بنك النجمة.`
- `ml-gbdt-001` (`en` / `gbdt_implicit_en`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`272127`, top2=`[{'code': '272127', 'prob': 0.0094}]` — `Northstar sign-in alert. To continue on your new laptop, supply 272127 within 5 minutes. Never disclose it.`
- `ml-gbdt-003` (`fr` / `gbdt_implicit_fr`, `stage3_gray_zone`, s1=`unresolved`, s2=`grayZone`@0.4471): expected=`113213`, top2=`[{'code': '113213', 'prob': 0.4471}]` — `ÉtoileBanque : pour valider votre authentification, tapez 113213. Valable 5 minutes, ne partagez jamais.`
- `ml-gbdt-005` (`es` / `gbdt_implicit_es`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`201704`, top2=`[{'code': '201704', 'prob': 0.0376}]` — `EstrellaPay: para verificar tu identidad, escribe 201704. Válido por 5 minutos, no lo compartas.`
- `ml-gbdt-007` (`ko` / `gbdt_implicit_ko`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`371716`, top2=`[{'code': '371716', 'prob': 0.0958}]` — `별빛페이: 본인 확인을 위해 371716 를 입력해 주세요. 5분간 유효하며 타인에게 알리지 마세요.`
- `dist-038` (`en` / `multilingual_order_then_implicit_gbdt`, `stage3_gray_zone`, s1=`unresolved`, s2=`grayZone`@0.2548): expected=`578351`, top2=`[{'code': '578351', 'prob': 0.2548}, {'code': '648638', 'prob': 0.0154}]` — `Transaction 648638 for $2,350.00. To authorize this transfer on your phone, type 578351 within 5 minutes.`
- `gz-pos-001` (`en` / `borderline_positive`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`794335`, top2=`[{'code': '794335', 'prob': 0.0349}]` — `Northstar: Use 794335 on the security screen. Valid for 5 minutes. Keep private.`
- `gz-pos-003` (`en` / `borderline_positive`, `rejected_stage2`, s1=`unresolved`, s2=`reject`@0.0): expected=`786776`, top2=`[{'code': '786776', 'prob': 0.0066}]` — `CloudDesk account check: 786776 expires in 3 minutes. Do not share with anyone.`
- `gz-pos-006` (`fr` / `borderline_positive`, `stage3_gray_zone`, s1=`unresolved`, s2=`grayZone`@0.4471): expected=`852662`, top2=`[{'code': '852662', 'prob': 0.4471}]` — `ÉtoileBanque contrôle de sécurité : tapez 852662. Valable 5 minutes, ne partagez jamais.`

### 4.3 完整三阶段管线 负样本灰区泄漏 (0)
- 无

### 4.4 Stage 2 (Aho-Corasick + GBDT) 独立 False Accepts (5)
- `neg-dst-003` (`en` / `destination_shortcode`, conf=`0.8755`): chosen=`88421`, expected=`None` — `To verify your carrier, send this OTP to 88421 from your registered phone.`
- `neg-dst-004` (`en` / `destination_shortcode`, conf=`0.9854`): chosen=`99412`, expected=`None` — `Never forward your verification code to 99412 or any unknown number.`
- `neg-dst-005` (`en` / `destination_shortcode`, conf=`0.9577`): chosen=`16410`, expected=`None` — `Text 16410 to confirm your dentist appointment on Tuesday.`
- `neg-amb-005` (`en` / `ambiguous_conflict`, conf=`0.9871`): chosen=`179674`, expected=`None` — `Your verification code is 179674.
@auth.northstar.example #840958`
- `neg-amb-008` (`en` / `ambiguous_conflict`, conf=`0.9871`): chosen=`547491`, expected=`None` — `Your 2FA backup recovery codes: 547491, 648200, 189887. Store safely.`

### 4.5 Stage 2 (Aho-Corasick + GBDT) 独立 负样本灰区泄漏 (0)
- 无

## 5. Apple Intelligence Stage 3 灰区契约检查

- 未脱敏非零数字残留 (`unmasked_nonzero_digit_cases`): `[]`
- 原始短信含 `[C1]` 占位符冲突 (`placeholder_collision_cases`): `['gz-adv-004']`
- 候选数 > 8 正确拒绝 (`overflow_gt8_rejected`): `True`
- 纯数字无字母正确拒绝 (`no_letter_rejected`): `True`

