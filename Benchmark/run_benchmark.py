#!/usr/bin/env python3
"""Independent multi-stage benchmark runner for CodeDrop's OTP recognition engine.

Evaluates:
  1. Real compiled Swift 6 production pipeline (OTPParser -> OTPCandidateScorer -> AppleIntelligenceOTP.Candidates)
  2. Standalone Stage 2 (OTPLexiconAutomaton + OTPCandidateScorer + OTPGBDTModel)
  3. Python vs Swift bit-exact parity (normalization, scriptMask, Aho-Corasick hits, 34-dim features)
  4. Independent verification of Training/templates.json holdout splits (test/audit/challenge/formatHoldout)

Pure Python 3.9+ stdlib only. Never uses real verification codes or touches CodeDrop/ sources.
"""

from __future__ import annotations

import argparse
import json
import math
import os
import re
import subprocess
import sys
import tempfile
import time
from collections import Counter, defaultdict
from pathlib import Path
from typing import Any, Dict, List, Optional, Sequence, Tuple

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parent
DEFAULT_CORPUS = HERE / "corpus.jsonl"

for extra in (REPO_ROOT / "Training", HERE):
    if str(extra) not in sys.path:
        sys.path.insert(0, str(extra))

import generate_automaton  # type: ignore  # noqa: E402
import generate_corpus  # type: ignore  # noqa: E402
import train_gbdt  # type: ignore  # noqa: E402


SWIFT_SOURCES = [
    "Shared/OTPText.swift",
    "CodeDrop/OTPParser.swift",
    "CodeDrop/OTPContextRanker.swift",
    "CodeDrop/OTPLexiconAutomaton.swift",
    "CodeDrop/OTPGBDTModel.swift",
    "CodeDrop/OTPCandidateScorer.swift",
    "CodeDrop/OTPEntityTagger.swift",
    "CodeDrop/CodeHistory.swift",
    "CodeDrop/AppleIntelligenceOTP.swift",
    "Benchmark/SwiftEval/main.swift",
]


def compile_swift_eval(work_dir: Path) -> Path:
    binary = work_dir / "SwiftEval"
    cache_dir = work_dir / "module-cache"
    cache_dir.mkdir(parents=True, exist_ok=True)
    cmd = [
        "swiftc",
        "-swift-version",
        "6",
        "-parse-as-library",
        "-O",
        "-whole-module-optimization",
        "-module-cache-path",
        str(cache_dir),
        *[str(REPO_ROOT / rel) for rel in SWIFT_SOURCES],
        "-o",
        str(binary),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"swiftc failed:\nSTDOUT:\n{res.stdout}\nSTDERR:\n{res.stderr}")
    return binary


def run_swift_eval(binary: Path, corpus_path: Path, timing_repeats: int) -> List[Dict[str, Any]]:
    res = subprocess.run(
        [str(binary), str(corpus_path), str(timing_repeats)],
        capture_output=True,
        text=True,
        check=True,
    )
    rows: List[Dict[str, Any]] = []
    for line in res.stdout.splitlines():
        line = line.strip()
        if not line:
            continue
        rows.append(json.loads(line))
    return rows


def load_swift_gbdt_for_parity() -> Dict[str, Any]:
    """Parse committed CodeDrop/OTPGBDTModel.swift arrays so Python can verify exact float32 parity."""
    src = (REPO_ROOT / "CodeDrop" / "OTPGBDTModel.swift").read_text(encoding="utf-8")

    def grab_float(name: str) -> float:
        m = re.search(rf"static let {name}:\s*Float\s*=\s*([-\d.eE+]+)", src)
        if not m:
            raise ValueError(f"Could not parse {name} from OTPGBDTModel.swift")
        return train_gbdt.f32(float(m.group(1)))

    def grab_ints(name: str) -> List[int]:
        m = re.search(rf"static let {name}:\s*\[Int(?:8|16)\]\s*=\s*\[(.*?)\]", src, re.S)
        if not m:
            raise ValueError(f"Could not parse {name} from OTPGBDTModel.swift")
        return [int(x.strip()) for x in m.group(1).split(",") if x.strip()]

    def grab_floats(name: str) -> List[float]:
        m = re.search(rf"static let {name}:\s*\[Float\]\s*=\s*\[(.*?)\]", src, re.S)
        if not m:
            raise ValueError(f"Could not parse {name} from OTPGBDTModel.swift")
        return [train_gbdt.f32(float(x.strip())) for x in m.group(1).split(",") if x.strip()]

    return {
        "base_score": grab_float("baseScore"),
        "accept_threshold": grab_float("acceptThreshold"),
        "min_margin": grab_float("minMargin"),
        "gray_zone_floor": grab_float("grayZoneFloor"),
        "tree_roots": grab_ints("treeRoots"),
        "split_feature": grab_ints("splitFeature"),
        "split_threshold": grab_floats("splitThreshold"),
        "left_child": grab_ints("leftChild"),
        "right_child": grab_ints("rightChild"),
        "leaf_value": grab_floats("leafValue"),
    }


def eval_parsed_gbdt(model: Dict[str, Any], features: Sequence[float]) -> float:
    f32 = train_gbdt.f32
    logit = model["base_score"]
    roots = model["tree_roots"]
    sf = model["split_feature"]
    st = model["split_threshold"]
    lc = model["left_child"]
    rc = model["right_child"]
    lv = model["leaf_value"]
    for root in roots:
        idx = root
        while True:
            feat = sf[idx]
            if feat < 0:
                logit = f32(logit + lv[idx])
                break
            if features[feat] <= st[idx]:
                idx = lc[idx]
            else:
                idx = rc[idx]
    if logit >= 0.0:
        e = f32(math.exp(-logit))
        return f32(f32(1.0) / f32(f32(1.0) + e))
    e = f32(math.exp(logit))
    return f32(e / f32(f32(1.0) + e))


def check_python_swift_parity(
    cases: Sequence[Dict[str, Any]],
    swift_rows: Sequence[Dict[str, Any]],
    gbdt_model: Dict[str, Any],
) -> Dict[str, Any]:
    norm_mismatches: List[Dict[str, Any]] = []
    mask_mismatches: List[Dict[str, Any]] = []
    hit_mismatches: List[Dict[str, Any]] = []
    cand_mismatches: List[Dict[str, Any]] = []
    feat_mismatches: List[Dict[str, Any]] = []
    prob_mismatches: List[Dict[str, Any]] = []
    max_feat_diff = 0.0
    max_prob_diff = 0.0

    for case, sw in zip(cases, swift_rows):
        cid = case["id"]
        msg = case["message"]
        py_norm = train_gbdt.normalize_otp_text(msg)
        if py_norm != sw["normalized"]:
            norm_mismatches.append({"id": cid, "python": py_norm, "swift": sw["normalized"]})

        py_mask = generate_automaton.script_mask(sw["normalized"])
        if py_mask != sw["script_mask"]:
            mask_mismatches.append({"id": cid, "python": py_mask, "swift": sw["script_mask"]})

        py_hits = [
            (h.category_id, h.start_utf8, h.end_utf8)
            for h in generate_automaton.scan_lexicon(sw["normalized"])
        ]
        sw_hits = [(h["cat"], h["start"], h["end"]) for h in sw["lexicon_hits"]]
        if py_hits != sw_hits:
            hit_mismatches.append({"id": cid, "python_count": len(py_hits), "swift_count": len(sw_hits)})

        py_cands = train_gbdt.find_candidates_utf8(sw["normalized"])
        sw_cands = sw["stage2_candidates"]
        if [c.compact for c in py_cands] != [c["code"] for c in sw_cands]:
            cand_mismatches.append(
                {
                    "id": cid,
                    "python": [c.compact for c in py_cands],
                    "swift": [c["code"] for c in sw_cands],
                }
            )
            continue

        if py_cands:
            py_adapted_hits = [
                train_gbdt.Hit(cat, start, end) for (cat, start, end) in py_hits
            ]
            py_feat_rows = train_gbdt.extract_features_for_message(
                sw["normalized"].encode("utf-8"), py_cands, py_adapted_hits
            )
            for idx, (py_f, sw_c) in enumerate(zip(py_feat_rows, sw_cands)):
                sw_f = sw_c["features"]
                row_diff = max(abs(float(a) - float(b)) for a, b in zip(py_f, sw_f))
                if row_diff > max_feat_diff:
                    max_feat_diff = row_diff
                if row_diff > 1e-5:
                    feat_mismatches.append({"id": cid, "cand_idx": idx, "max_diff": row_diff})

                py_prob = eval_parsed_gbdt(gbdt_model, py_f)
                p_diff = abs(float(py_prob) - float(sw_c["probability"]))
                if p_diff > max_prob_diff:
                    max_prob_diff = p_diff
                if p_diff > 1e-5:
                    prob_mismatches.append(
                        {"id": cid, "cand_idx": idx, "python": py_prob, "swift": sw_c["probability"]}
                    )

    total_mismatches = (
        len(norm_mismatches)
        + len(mask_mismatches)
        + len(hit_mismatches)
        + len(cand_mismatches)
        + len(feat_mismatches)
        + len(prob_mismatches)
    )
    return {
        "total_mismatches": total_mismatches,
        "normalization_mismatches": norm_mismatches,
        "script_mask_mismatches": mask_mismatches,
        "lexicon_hit_mismatches": hit_mismatches,
        "candidate_mismatches": cand_mismatches,
        "feature_mismatches": feat_mismatches,
        "probability_mismatches": prob_mismatches,
        "max_feature_abs_diff": max_feat_diff,
        "max_probability_abs_diff": max_prob_diff,
    }


def percentile(values: Sequence[float], p: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    idx = min(len(ordered) - 1, max(0, int(math.ceil((p / 100.0) * len(ordered))) - 1))
    return ordered[idx]


def compute_slice_metrics(
    pairs: Sequence[Tuple[Dict[str, Any], Dict[str, Any]]],
    mode: str,
) -> Dict[str, Any]:
    """Compute metrics for mode in {'pipeline', 'stage2_standalone'}."""
    c = Counter(
        total=0,
        positives=0,
        negatives=0,
        correct=0,
        false_accepts=0,
        fa_on_negative=0,
        fa_wrong_code=0,
        missed=0,
        stage1_found=0,
        stage2_rescued=0,
        rejected_stage1_pos=0,
        gray_pos=0,
        gray_pos_top1=0,
        gray_pos_stage3_eligible=0,
        gray_pos_stage3_has_expected=0,
        gray_neg=0,
        gray_neg_stage3_eligible=0,
    )
    for case, sw in pairs:
        c["total"] += 1
        exp = case["expected_code"]

        if mode == "pipeline":
            outcome = sw["pipeline_outcome"]
            direct_code = sw.get("pipeline_direct_code")
            is_accept = outcome in ("stage1_found", "stage2_accept")
            is_gray = outcome == "stage3_gray_zone"
            gray_best = sw.get("pipeline_gray_best")
        else:
            decision = sw["stage2_decision"]
            direct_code = sw.get("stage2_code") if decision == "accept" else None
            is_accept = decision == "accept"
            is_gray = decision == "grayZone"
            gray_best = sw.get("stage2_code") if is_gray else None

        if exp is None:
            c["negatives"] += 1
            if is_accept:
                c["false_accepts"] += 1
                c["fa_on_negative"] += 1
            elif is_gray:
                c["gray_neg"] += 1
                if sw["stage3_candidates_eligible"]:
                    c["gray_neg_stage3_eligible"] += 1
        else:
            c["positives"] += 1
            if is_accept:
                if direct_code == exp:
                    c["correct"] += 1
                    if mode == "pipeline":
                        if sw["pipeline_outcome"] == "stage1_found":
                            c["stage1_found"] += 1
                        else:
                            c["stage2_rescued"] += 1
                else:
                    c["false_accepts"] += 1
                    c["fa_wrong_code"] += 1
                    c["missed"] += 1
            else:
                c["missed"] += 1
                if mode == "pipeline" and sw["pipeline_outcome"] == "rejected_stage1":
                    c["rejected_stage1_pos"] += 1
                if is_gray:
                    c["gray_pos"] += 1
                    if gray_best == exp:
                        c["gray_pos_top1"] += 1
                    if sw["stage3_candidates_eligible"]:
                        c["gray_pos_stage3_eligible"] += 1
                        if sw["stage3_contains_expected"]:
                            c["gray_pos_stage3_has_expected"] += 1

    pos = c["positives"]
    neg = c["negatives"]
    direct_recall = (c["correct"] / pos) if pos else 1.0
    ceiling_recall = ((c["correct"] + c["gray_pos_stage3_has_expected"]) / pos) if pos else 1.0
    precision_denom = c["correct"] + c["false_accepts"]
    precision = (c["correct"] / precision_denom) if precision_denom else 1.0
    neg_fp_rate = (c["fa_on_negative"] / neg) if neg else 0.0
    gray_neg_rate = (c["gray_neg"] / neg) if neg else 0.0

    return {
        **dict(c),
        "direct_recall": round(direct_recall, 4),
        "stage3_ceiling_recall": round(ceiling_recall, 4),
        "precision": round(precision, 4),
        "negative_fp_rate": round(neg_fp_rate, 4),
        "gray_neg_rate": round(gray_neg_rate, 4),
    }


def collect_error_details(
    pairs: Sequence[Tuple[Dict[str, Any], Dict[str, Any]]],
    mode: str,
) -> Dict[str, List[Dict[str, Any]]]:
    false_accepts: List[Dict[str, Any]] = []
    missed_positives: List[Dict[str, Any]] = []
    gray_negatives: List[Dict[str, Any]] = []
    gray_positives: List[Dict[str, Any]] = []

    for case, sw in pairs:
        exp = case["expected_code"]
        top2 = [
            {"code": x["code"], "prob": round(float(x["probability"]), 4)}
            for x in sorted(sw["stage2_candidates"], key=lambda item: item["probability"], reverse=True)[:2]
        ]

        if mode == "pipeline":
            outcome = sw["pipeline_outcome"]
            direct_code = sw.get("pipeline_direct_code")
            is_accept = outcome in ("stage1_found", "stage2_accept")
            is_gray = outcome == "stage3_gray_zone"
            gray_best = sw.get("pipeline_gray_best")
            conf = sw.get("pipeline_gray_confidence", 0.0)
        else:
            outcome = sw["stage2_decision"]
            direct_code = sw.get("stage2_code") if outcome == "accept" else None
            is_accept = outcome == "accept"
            is_gray = outcome == "grayZone"
            gray_best = sw.get("stage2_code") if is_gray else None
            conf = sw.get("stage2_confidence", 0.0)

        base = {
            "id": case["id"],
            "category": case["category"],
            "subcategory": case["subcategory"],
            "language": case["language"],
            "expected": exp,
            "outcome": outcome,
            "stage1_status": sw["stage1_status"],
            "stage1_code": sw.get("stage1_code"),
            "stage2_decision": sw["stage2_decision"],
            "stage2_code": sw.get("stage2_code"),
            "stage2_confidence": round(float(sw.get("stage2_confidence", 0.0)), 4),
            "top2": top2,
            "stage3_eligible": sw["stage3_candidates_eligible"],
            "message": case["message"],
        }

        if exp is None:
            if is_accept:
                false_accepts.append({**base, "chosen": direct_code, "fa_kind": "neg_accepted"})
            elif is_gray:
                gray_negatives.append({**base, "gray_best": gray_best, "gray_conf": round(float(conf), 4)})
        else:
            if is_accept and direct_code != exp:
                false_accepts.append({**base, "chosen": direct_code, "fa_kind": "wrong_code"})
                missed_positives.append({**base, "chosen": direct_code})
            elif not is_accept:
                missed_positives.append({**base, "chosen": None})
                if is_gray:
                    gray_positives.append({**base, "gray_best": gray_best, "gray_conf": round(float(conf), 4)})

    return {
        "false_accepts": false_accepts,
        "missed_positives": missed_positives,
        "gray_negatives": gray_negatives,
        "gray_positives": gray_positives,
    }


def evaluate_training_holdout_in_swift(binary: Path, work_dir: Path) -> Dict[str, Any]:
    """Independently run Training/templates.json holdouts through the real Swift binary."""
    splits = train_gbdt.load_templates()
    holdout_specs = (
        ("test", 4409, 4),
        ("audit", 6607, 4),
        ("challenge", 7703, 4),
        ("formatHoldout", 11003, 4),
    )
    records: List[Dict[str, Any]] = []
    for split_name, seed, variants in holdout_specs:
        msgs = train_gbdt.make_messages(splits[split_name], seed, variants)
        for idx, msg in enumerate(msgs):
            records.append(
                {
                    "id": f"holdout-{split_name}-{idx:03d}",
                    "category": split_name,
                    "subcategory": "ambiguous" if msg.is_ambiguous_multi_otp else "standard",
                    "language": "zh_or_en",
                    "expected_code": msg.expected,
                    "is_positive": msg.expected is not None,
                    "message": msg.text,
                }
            )
    holdout_jsonl = work_dir / "training_holdout.jsonl"
    holdout_jsonl.write_text(
        "\n".join(json.dumps(r, ensure_ascii=False) for r in records) + "\n",
        encoding="utf-8",
    )
    sw_rows = run_swift_eval(binary, holdout_jsonl, timing_repeats=1)
    pairs = list(zip(records, sw_rows))

    by_split_pipeline: Dict[str, Any] = {}
    by_split_stage2: Dict[str, Any] = {}
    for split_name, _, _ in holdout_specs:
        sub = [(c, s) for (c, s) in pairs if c["category"] == split_name]
        by_split_pipeline[split_name] = compute_slice_metrics(sub, "pipeline")
        by_split_stage2[split_name] = compute_slice_metrics(sub, "stage2_standalone")

    return {
        "overall_pipeline": compute_slice_metrics(pairs, "pipeline"),
        "overall_stage2_standalone": compute_slice_metrics(pairs, "stage2_standalone"),
        "by_split_pipeline": by_split_pipeline,
        "by_split_stage2_standalone": by_split_stage2,
        "pipeline_errors": collect_error_details(pairs, "pipeline"),
        "stage2_errors": collect_error_details(pairs, "stage2_standalone"),
    }


def render_markdown(report: Dict[str, Any]) -> str:
    lines: List[str] = []
    meta = report["meta"]
    p_all = report["independent_benchmark"]["pipeline"]["overall"]
    s2_all = report["independent_benchmark"]["stage2_standalone"]["overall"]
    parity = report["python_swift_parity"]
    lat = report["latency_us"]
    hold = report["training_holdout_verification"]

    lines.append("# CodeDrop Build 16 独立 Benchmark 与三阶段引擎验证报告")
    lines.append("")
    lines.append(f"- **Git Commit**: `{meta['git_commit']}`")
    lines.append(f"- **Corpus**: `{meta['corpus_path']}` (`{meta['corpus_total']}` 条合成脱敏样本：`{meta['corpus_positives']}` 正样本 / `{meta['corpus_negatives']}` 负样本，覆盖 `{meta['corpus_languages']}` 种语言，SHA-256 `{meta['corpus_sha256'][:12]}`)")
    lines.append(f"- **防泄漏校验**: `training_fingerprint_overlap = {meta['hygiene']['training_fingerprint_overlap']}`, `swift_fixture_overlap = {meta['hygiene']['swift_fixture_overlap']}`, `domain_violations = {meta['hygiene']['domain_hygiene_violations']}`")
    lines.append(f"- **Python ↔ Swift 逐字节一致性**: `total_mismatches = {parity['total_mismatches']}` (max feature Δ = `{parity['max_feature_abs_diff']:.2e}`, max prob Δ = `{parity['max_probability_abs_diff']:.2e}`)")
    lines.append("")

    lines.append("## 1. 现有文档宣称 vs 独立验证总览")
    lines.append("")
    lines.append("| 评测集 / 评估模式 | False Accepts (FA) | Direct Recall | Stage 3 灰区可达上限 | 负样本灰区泄漏 (`grayNeg`) |")
    lines.append("|---|---:|---:|---:|---:|")
    h_s2 = hold["overall_stage2_standalone"]
    h_pl = hold["overall_pipeline"]
    lines.append(
        f"| 原仓库留出集 (`templates.json` 4 splits · Stage 2 GBDT 独立) | **{h_s2['false_accepts']}** | "
        f"**{h_s2['correct']}/{h_s2['positives']} ({h_s2['direct_recall']*100:.1f}%)** | "
        f"{h_s2['stage3_ceiling_recall']*100:.1f}% | {h_s2['gray_neg']}/{h_s2['negatives']} ({h_s2['gray_neg_rate']*100:.1f}%) |"
    )
    lines.append(
        f"| 原仓库留出集 (`templates.json` 4 splits · Swift 完整三阶段) | **{h_pl['false_accepts']}** | "
        f"**{h_pl['correct']}/{h_pl['positives']} ({h_pl['direct_recall']*100:.1f}%)** | "
        f"{h_pl['stage3_ceiling_recall']*100:.1f}% | {h_pl['gray_neg']}/{h_pl['negatives']} ({h_pl['gray_neg_rate']*100:.1f}%) |"
    )
    lines.append(
        f"| **独立 Benchmark (Swift 完整三阶段生产管线)** | **{p_all['false_accepts']}** | "
        f"**{p_all['correct']}/{p_all['positives']} ({p_all['direct_recall']*100:.1f}%)** | "
        f"{p_all['stage3_ceiling_recall']*100:.1f}% | {p_all['gray_neg']}/{p_all['negatives']} ({p_all['gray_neg_rate']*100:.1f}%) |"
    )
    lines.append(
        f"| **独立 Benchmark (Stage 2 Aho-Corasick + GBDT 独立)** | **{s2_all['false_accepts']}** | "
        f"**{s2_all['correct']}/{s2_all['positives']} ({s2_all['direct_recall']*100:.1f}%)** | "
        f"{s2_all['stage3_ceiling_recall']*100:.1f}% | {s2_all['gray_neg']}/{s2_all['negatives']} ({s2_all['gray_neg_rate']*100:.1f}%) |"
    )
    lines.append("")

    lines.append("## 2. 独立 Benchmark 分层指标（Swift 完整三阶段管线）")
    lines.append("")
    lines.append("| 切片 | 样本数 | FA | Direct Recall | Stage 1 命中 | Stage 2 救回 | 灰区正样本 (`grayPos`) | 灰区负样本 (`grayNeg`) |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|")
    for name, m in report["independent_benchmark"]["pipeline"]["by_category"].items():
        rec = f"{m['correct']}/{m['positives']} ({m['direct_recall']*100:.1f}%)" if m["positives"] else "N/A"
        gn = f"{m['gray_neg']}/{m['negatives']} ({m['gray_neg_rate']*100:.1f}%)" if m["negatives"] else "0/0"
        lines.append(
            f"| `{name}` | {m['total']} | {m['false_accepts']} | {rec} | {m['stage1_found']} | "
            f"{m['stage2_rescued']} | {m['gray_pos']} | {gn} |"
        )
    lines.append("")

    lines.append("### 中英 vs 非中英多语言对比")
    lines.append("")
    lines.append("| 语言组 | 模式 | FA | Direct Recall | 灰区正样本 | 灰区负样本 |")
    lines.append("|---|---|---:|---:|---:|---:|")
    for mode_label, key in (("完整三阶段", "pipeline"), ("Stage 2 独立", "stage2_standalone")):
        for grp in ("zh_en", "non_zh_en"):
            m = report["independent_benchmark"][key]["by_language_group"][grp]
            rec = f"{m['correct']}/{m['positives']} ({m['direct_recall']*100:.1f}%)" if m["positives"] else "N/A"
            gn = f"{m['gray_neg']}/{m['negatives']} ({m['gray_neg_rate']*100:.1f}%)" if m["negatives"] else "0/0"
            lines.append(f"| `{grp}` | {mode_label} | {m['false_accepts']} | {rec} | {m['gray_pos']} | {gn} |")
    lines.append("")

    lines.append("## 3. 延迟统计（`swiftc -O -whole-module-optimization`，冷缓存）")
    lines.append("")
    lines.append("| 组件 | p50 (µs) | p95 (µs) | p99 (µs) |")
    lines.append("|---|---:|---:|---:|")
    for k in ("automaton_us", "scorer_us", "stage1_us", "pipeline_us"):
        v = lat[k]
        lines.append(f"| `{k}` | {v['p50']:.2f} | {v['p95']:.2f} | {v['p99']:.2f} |")
    lines.append("")

    lines.append("## 4. 关键错误与灰区样本诊断")
    lines.append("")
    p_err = report["independent_benchmark"]["pipeline"]["errors"]
    s2_err = report["independent_benchmark"]["stage2_standalone"]["errors"]

    lines.append(f"### 4.1 完整三阶段管线 False Accepts ({len(p_err['false_accepts'])})")
    if not p_err["false_accepts"]:
        lines.append("- 无")
    else:
        for e in p_err["false_accepts"]:
            lines.append(f"- `{e['id']}` (`{e['language']}` / `{e['subcategory']}`, `{e['outcome']}`): chosen=`{e['chosen']}`, expected=`{e['expected']}` — `{e['message']}`")
    lines.append("")

    lines.append(f"### 4.2 完整三阶段管线 Missed Positives ({len(p_err['missed_positives'])})")
    if not p_err["missed_positives"]:
        lines.append("- 无")
    else:
        for e in p_err["missed_positives"]:
            lines.append(
                f"- `{e['id']}` (`{e['language']}` / `{e['subcategory']}`, `{e['outcome']}`, s1=`{e['stage1_status']}`, s2=`{e['stage2_decision']}`@{e['stage2_confidence']}): "
                f"expected=`{e['expected']}`, top2=`{e['top2']}` — `{e['message']}`"
            )
    lines.append("")

    lines.append(f"### 4.3 完整三阶段管线 负样本灰区泄漏 ({len(p_err['gray_negatives'])})")
    if not p_err["gray_negatives"]:
        lines.append("- 无")
    else:
        for e in p_err["gray_negatives"]:
            lines.append(
                f"- `{e['id']}` (`{e['language']}` / `{e['subcategory']}`, conf=`{e['gray_conf']}`, stage3_eligible=`{e['stage3_eligible']}`): "
                f"top2=`{e['top2']}` — `{e['message']}`"
            )
    lines.append("")

    lines.append(f"### 4.4 Stage 2 (Aho-Corasick + GBDT) 独立 False Accepts ({len(s2_err['false_accepts'])})")
    if not s2_err["false_accepts"]:
        lines.append("- 无")
    else:
        for e in s2_err["false_accepts"]:
            lines.append(
                f"- `{e['id']}` (`{e['language']}` / `{e['subcategory']}`, conf=`{e['stage2_confidence']}`): "
                f"chosen=`{e['chosen']}`, expected=`{e['expected']}` — `{e['message']}`"
            )
    lines.append("")

    lines.append(f"### 4.5 Stage 2 (Aho-Corasick + GBDT) 独立 负样本灰区泄漏 ({len(s2_err['gray_negatives'])})")
    if not s2_err["gray_negatives"]:
        lines.append("- 无")
    else:
        for e in s2_err["gray_negatives"]:
            lines.append(
                f"- `{e['id']}` (`{e['language']}` / `{e['subcategory']}`, conf=`{e['gray_conf']}`): "
                f"top2=`{e['top2']}` — `{e['message']}`"
            )
    lines.append("")

    s3_audit = report["stage3_contract_audit"]
    lines.append("## 5. Apple Intelligence Stage 3 灰区契约检查")
    lines.append("")
    lines.append(f"- 未脱敏非零数字残留 (`unmasked_nonzero_digit_cases`): `{s3_audit['unmasked_nonzero_digit_cases']}`")
    lines.append(f"- 原始短信含 `[C1]` 占位符冲突 (`placeholder_collision_cases`): `{s3_audit['placeholder_collision_cases']}`")
    lines.append(f"- 候选数 > 8 正确拒绝 (`overflow_gt8_rejected`): `{s3_audit['overflow_gt8_rejected']}`")
    lines.append(f"- 纯数字无字母正确拒绝 (`no_letter_rejected`): `{s3_audit['no_letter_rejected']}`")
    lines.append("")

    return "\n".join(lines)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--corpus", type=Path, default=DEFAULT_CORPUS)
    parser.add_argument("--timing-repeats", type=int, default=20)
    parser.add_argument("--json-out", type=Path, default=HERE / "reports" / "latest.json")
    parser.add_argument("--md-out", type=Path, default=HERE / "reports" / "latest.md")
    args = parser.parse_args()

    cases = [
        json.loads(line)
        for line in args.corpus.read_text(encoding="utf-8").splitlines()
        if line.strip()
    ]
    hygiene = generate_corpus.validate_corpus(cases)

    git_commit = subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=REPO_ROOT, text=True
    ).strip()

    gbdt_model = load_swift_gbdt_for_parity()

    with tempfile.TemporaryDirectory(prefix="codedrop-bench-") as tmp:
        work_dir = Path(tmp)
        t0 = time.perf_counter()
        binary = compile_swift_eval(work_dir)
        compile_sec = time.perf_counter() - t0

        sw_rows = run_swift_eval(binary, args.corpus, timing_repeats=args.timing_repeats)
        assert len(sw_rows) == len(cases), f"Row count mismatch: {len(sw_rows)} vs {len(cases)}"

        holdout_verif = evaluate_training_holdout_in_swift(binary, work_dir)

    parity = check_python_swift_parity(cases, sw_rows, gbdt_model)
    pairs = list(zip(cases, sw_rows))

    def build_mode_summary(mode: str) -> Dict[str, Any]:
        by_cat: Dict[str, Any] = {}
        cats = sorted({c["category"] for c in cases})
        for cat in cats:
            by_cat[cat] = compute_slice_metrics([(c, s) for (c, s) in pairs if c["category"] == cat], mode)

        by_sub: Dict[str, Any] = {}
        subs = sorted({c["subcategory"] for c in cases})
        for sub in subs:
            by_sub[sub] = compute_slice_metrics([(c, s) for (c, s) in pairs if c["subcategory"] == sub], mode)

        by_lang_group = {
            "zh_en": compute_slice_metrics(
                [(c, s) for (c, s) in pairs if c["language"] in ("zh-Hans", "zh-Hant", "en")], mode
            ),
            "non_zh_en": compute_slice_metrics(
                [(c, s) for (c, s) in pairs if c["language"] not in ("zh-Hans", "zh-Hant", "en")], mode
            ),
        }

        by_lang: Dict[str, Any] = {}
        for lang in sorted({c["language"] for c in cases}):
            by_lang[lang] = compute_slice_metrics([(c, s) for (c, s) in pairs if c["language"] == lang], mode)

        return {
            "overall": compute_slice_metrics(pairs, mode),
            "by_category": by_cat,
            "by_subcategory": by_sub,
            "by_language_group": by_lang_group,
            "by_language": by_lang,
            "errors": collect_error_details(pairs, mode),
        }

    latency = {}
    for key in ("automaton_us", "scorer_us", "stage1_us", "pipeline_us"):
        vals = [float(r[key]) for r in sw_rows]
        latency[key] = {
            "p50": round(percentile(vals, 50), 3),
            "p95": round(percentile(vals, 95), 3),
            "p99": round(percentile(vals, 99), 3),
            "max": round(max(vals), 3) if vals else 0.0,
        }

    # Stage 3 contract audit
    s3_unmasked = [r["id"] for r in sw_rows if r["stage3_unmasked_nonzero_digit"]]
    s3_collisions = [
        r["id"]
        for r in sw_rows
        if r["stage3_placeholder_collision"] and r["stage3_candidates_eligible"]
    ]
    overflow_cases = [(c, r) for (c, r) in pairs if "candidate_overflow" in c["tags"]]
    no_letter_cases = [(c, r) for (c, r) in pairs if "no_letters" in c["tags"]]
    stage3_audit = {
        "unmasked_nonzero_digit_cases": s3_unmasked,
        "placeholder_collision_cases": s3_collisions,
        "overflow_gt8_rejected": all(not r["stage3_candidates_eligible"] for _, r in overflow_cases),
        "no_letter_rejected": all(not r["stage3_candidates_eligible"] for _, r in no_letter_cases),
    }

    report = {
        "meta": {
            "git_commit": git_commit,
            "compile_sec": round(compile_sec, 2),
            "timing_repeats": args.timing_repeats,
            "corpus_path": str(args.corpus.relative_to(REPO_ROOT)) if args.corpus.is_relative_to(REPO_ROOT) else str(args.corpus),
            "corpus_total": hygiene["total"],
            "corpus_positives": hygiene["positives"],
            "corpus_negatives": hygiene["negatives"],
            "corpus_languages": hygiene["languages"],
            "corpus_sha256": hygiene["sha256"],
            "hygiene": {
                "training_fingerprint_overlap": hygiene["training_fingerprint_overlap"],
                "swift_fixture_overlap": hygiene["swift_fixture_overlap"],
                "domain_hygiene_violations": hygiene["domain_hygiene_violations"],
            },
        },
        "python_swift_parity": parity,
        "latency_us": latency,
        "stage3_contract_audit": stage3_audit,
        "training_holdout_verification": holdout_verif,
        "independent_benchmark": {
            "pipeline": build_mode_summary("pipeline"),
            "stage2_standalone": build_mode_summary("stage2_standalone"),
        },
    }

    args.json_out.parent.mkdir(parents=True, exist_ok=True)
    args.json_out.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    md = render_markdown(report)
    args.md_out.parent.mkdir(parents=True, exist_ok=True)
    args.md_out.write_text(md + "\n", encoding="utf-8")

    p_all = report["independent_benchmark"]["pipeline"]["overall"]
    s2_all = report["independent_benchmark"]["stage2_standalone"]["overall"]
    print(f"Benchmark complete (compile={compile_sec:.2f}s, commit={git_commit[:8]}):")
    print(
        f"  [Holdout 4-split Swift Stage2]   FA={holdout_verif['overall_stage2_standalone']['false_accepts']}, "
        f"accept={holdout_verif['overall_stage2_standalone']['correct']}/{holdout_verif['overall_stage2_standalone']['positives']} "
        f"({holdout_verif['overall_stage2_standalone']['direct_recall']*100:.1f}%)"
    )
    print(
        f"  [Holdout 4-split Swift Pipeline] FA={holdout_verif['overall_pipeline']['false_accepts']}, "
        f"accept={holdout_verif['overall_pipeline']['correct']}/{holdout_verif['overall_pipeline']['positives']} "
        f"({holdout_verif['overall_pipeline']['direct_recall']*100:.1f}%)"
    )
    print(
        f"  [Independent Swift Pipeline]     FA={p_all['false_accepts']}, "
        f"accept={p_all['correct']}/{p_all['positives']} ({p_all['direct_recall']*100:.1f}%), "
        f"grayPos={p_all['gray_pos']}, grayNeg={p_all['gray_neg']}/{p_all['negatives']}"
    )
    print(
        f"  [Independent Swift Stage2 only]  FA={s2_all['false_accepts']}, "
        f"accept={s2_all['correct']}/{s2_all['positives']} ({s2_all['direct_recall']*100:.1f}%), "
        f"grayPos={s2_all['gray_pos']}, grayNeg={s2_all['gray_neg']}/{s2_all['negatives']}"
    )
    print(
        f"  [Python<->Swift Parity]          mismatches={parity['total_mismatches']}, "
        f"maxFeatDiff={parity['max_feature_abs_diff']:.2e}, maxProbDiff={parity['max_probability_abs_diff']:.2e}"
    )
    print(
        f"  [Latency p50/p99 us]             automaton={latency['automaton_us']['p50']:.2f}/{latency['automaton_us']['p99']:.2f}, "
        f"scorer={latency['scorer_us']['p50']:.2f}/{latency['scorer_us']['p99']:.2f}, "
        f"pipeline={latency['pipeline_us']['p50']:.2f}/{latency['pipeline_us']['p99']:.2f}"
    )
    print(f"Reports written to:\n  {args.json_out}\n  {args.md_out}")


if __name__ == "__main__":
    main()
