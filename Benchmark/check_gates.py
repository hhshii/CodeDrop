#!/usr/bin/env python3
"""Evaluate a benchmark JSON report against Benchmark/quality_gates.json.

Supports:
  - --profile ci_regression (no-regression ratchet anchored to Build 16 baseline)
  - --profile release_target (strict zero-FA + high multilingual recall graduation bar)
  - --baseline <report.json> (ratchet check forbidding FA/grayNeg/recall/latency regressions)

Exits 0 if all checks pass, 1 if any gate fails. Pure Python 3.9+ stdlib only.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

HERE = Path(__file__).resolve().parent
DEFAULT_GATES = HERE / "quality_gates.json"
DEFAULT_REPORT = HERE / "reports" / "latest.json"


class GateChecker:
    def __init__(self) -> None:
        self.results: List[Tuple[bool, str, str]] = []

    def check_le(self, name: str, actual: float, limit: float) -> None:
        ok = actual <= limit
        self.results.append((ok, name, f"actual={actual} <= limit={limit}"))

    def check_ge(self, name: str, actual: float, limit: float) -> None:
        ok = actual >= limit
        self.results.append((ok, name, f"actual={actual} >= limit={limit}"))

    def check_true(self, name: str, actual: bool) -> None:
        self.results.append((bool(actual), name, f"actual={actual} == True"))

    def failed(self) -> List[Tuple[bool, str, str]]:
        return [r for r in self.results if not r[0]]


def evaluate_gates(
    report: Dict[str, Any],
    profile_cfg: Dict[str, Any],
    baseline: Optional[Dict[str, Any]],
) -> GateChecker:
    g = GateChecker()

    # 1. Hygiene
    hyg = report["meta"]["hygiene"]
    h_cfg = profile_cfg["hygiene"]
    g.check_le("hygiene.training_fingerprint_overlap", hyg["training_fingerprint_overlap"], h_cfg["max_training_fingerprint_overlap"])
    g.check_le("hygiene.swift_fixture_overlap", hyg["swift_fixture_overlap"], h_cfg["max_swift_fixture_overlap"])
    g.check_le("hygiene.domain_hygiene_violations", hyg["domain_hygiene_violations"], h_cfg["max_domain_hygiene_violations"])

    # 2. Python <-> Swift Parity
    par = report["python_swift_parity"]
    p_cfg = profile_cfg["parity"]
    g.check_le("parity.total_mismatches", par["total_mismatches"], p_cfg["max_total_mismatches"])
    g.check_le("parity.max_feature_abs_diff", par["max_feature_abs_diff"], p_cfg["max_feature_abs_diff"])
    g.check_le("parity.max_probability_abs_diff", par["max_probability_abs_diff"], p_cfg["max_probability_abs_diff"])

    # 3. Training Holdout Verification
    hold = report["training_holdout_verification"]
    hv_cfg = profile_cfg["holdout_verification"]
    g.check_le("holdout.pipeline.false_accepts", hold["overall_pipeline"]["false_accepts"], hv_cfg["max_pipeline_false_accepts"])
    g.check_ge("holdout.pipeline.direct_recall", hold["overall_pipeline"]["direct_recall"], hv_cfg["min_pipeline_direct_recall"])
    g.check_le("holdout.stage2.false_accepts", hold["overall_stage2_standalone"]["false_accepts"], hv_cfg["max_stage2_false_accepts"])
    g.check_ge("holdout.stage2.direct_recall", hold["overall_stage2_standalone"]["direct_recall"], hv_cfg["min_stage2_direct_recall"])
    g.check_le("holdout.stage2.gray_neg", hold["overall_stage2_standalone"]["gray_neg"], hv_cfg["max_stage2_gray_neg"])

    # 4. Independent Benchmark — Full 3-Stage Pipeline
    ip = report["independent_benchmark"]["pipeline"]
    ip_cfg = profile_cfg["independent_pipeline"]
    g.check_le("independent.pipeline.false_accepts", ip["overall"]["false_accepts"], ip_cfg["max_false_accepts"])
    g.check_ge("independent.pipeline.overall_direct_recall", ip["overall"]["direct_recall"], ip_cfg["min_overall_direct_recall"])
    g.check_ge(
        "independent.pipeline.multilingual_direct_recall",
        ip["by_category"]["multilingual_otp"]["direct_recall"],
        ip_cfg["min_multilingual_direct_recall"],
    )
    g.check_ge(
        "independent.pipeline.complex_distractor_direct_recall",
        ip["by_category"]["complex_distractor_otp"]["direct_recall"],
        ip_cfg["min_complex_distractor_direct_recall"],
    )
    g.check_ge(
        "independent.pipeline.non_zh_en_direct_recall",
        ip["by_language_group"]["non_zh_en"]["direct_recall"],
        ip_cfg["min_non_zh_en_direct_recall"],
    )
    g.check_le("independent.pipeline.gray_neg_rate", ip["overall"]["gray_neg_rate"], ip_cfg["max_gray_neg_rate"])
    stage1_neg_fa = sum(
        1 for e in ip["errors"]["false_accepts"] if e.get("fa_kind") == "neg_accepted" and e.get("outcome") == "stage1_found"
    )
    g.check_le("independent.pipeline.stage1_neg_fa", stage1_neg_fa, ip_cfg["max_stage1_false_accepts_on_negatives"])

    # 5. Independent Benchmark — Stage 2 Standalone (Aho-Corasick + GBDT)
    s2 = report["independent_benchmark"]["stage2_standalone"]
    s2_cfg = profile_cfg["independent_stage2_standalone"]
    g.check_le("independent.stage2.false_accepts", s2["overall"]["false_accepts"], s2_cfg["max_false_accepts"])
    g.check_ge("independent.stage2.overall_direct_recall", s2["overall"]["direct_recall"], s2_cfg["min_overall_direct_recall"])
    g.check_le("independent.stage2.gray_neg_rate", s2["overall"]["gray_neg_rate"], s2_cfg["max_gray_neg_rate"])

    # 6. Stage 3 Apple Intelligence Contract
    s3 = report["stage3_contract_audit"]
    s3_cfg = profile_cfg["stage3_contract"]
    g.check_le("stage3.unmasked_nonzero_digit_cases", len(s3["unmasked_nonzero_digit_cases"]), s3_cfg["max_unmasked_nonzero_digit_cases"])
    if s3_cfg["require_overflow_gt8_rejected"]:
        g.check_true("stage3.overflow_gt8_rejected", s3["overflow_gt8_rejected"])
    if s3_cfg["require_no_letter_rejected"]:
        g.check_true("stage3.no_letter_rejected", s3["no_letter_rejected"])
    g.check_le("stage3.placeholder_collision_cases", len(s3["placeholder_collision_cases"]), s3_cfg["max_placeholder_collision_cases"])

    # 7. Latency Budgets
    lat = report["latency_us"]
    l_cfg = profile_cfg["latency_us"]
    g.check_le("latency.automaton_p99_us", lat["automaton_us"]["p99"], l_cfg["max_automaton_p99_us"])
    g.check_le("latency.scorer_p99_us", lat["scorer_us"]["p99"], l_cfg["max_scorer_p99_us"])
    g.check_le("latency.pipeline_p99_us", lat["pipeline_us"]["p99"], l_cfg["max_pipeline_p99_us"])

    # 8. Ratchet vs Baseline Snapshot
    r_cfg = profile_cfg.get("ratchet", {})
    if baseline is not None and r_cfg.get("enabled", False):
        b_ip = baseline["independent_benchmark"]["pipeline"]["overall"]
        b_s2 = baseline["independent_benchmark"]["stage2_standalone"]["overall"]
        if r_cfg.get("forbid_fa_increase", True):
            g.check_le("ratchet.pipeline_fa_vs_baseline", ip["overall"]["false_accepts"], b_ip["false_accepts"])
            g.check_le("ratchet.stage2_fa_vs_baseline", s2["overall"]["false_accepts"], b_s2["false_accepts"])
        if r_cfg.get("forbid_gray_neg_increase", True):
            g.check_le("ratchet.pipeline_gray_neg_vs_baseline", ip["overall"]["gray_neg"], b_ip["gray_neg"])
            g.check_le("ratchet.stage2_gray_neg_vs_baseline", s2["overall"]["gray_neg"], b_s2["gray_neg"])
        drop = float(r_cfg.get("max_recall_drop", 0.0))
        g.check_ge(
            "ratchet.pipeline_recall_vs_baseline",
            ip["overall"]["direct_recall"],
            round(b_ip["direct_recall"] - drop, 4),
        )
        g.check_ge(
            "ratchet.stage2_recall_vs_baseline",
            s2["overall"]["direct_recall"],
            round(b_s2["direct_recall"] - drop, 4),
        )
        ratio = float(r_cfg.get("max_latency_regression_ratio", 1.35))
        b_lat = baseline["latency_us"]
        g.check_le(
            "ratchet.scorer_p50_us_vs_baseline",
            lat["scorer_us"]["p50"],
            round(max(b_lat["scorer_us"]["p50"] * ratio, b_lat["scorer_us"]["p50"] + 1.0), 3),
        )

    return g


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--report", type=Path, default=DEFAULT_REPORT)
    parser.add_argument("--gates", type=Path, default=DEFAULT_GATES)
    parser.add_argument("--profile", choices=("ci_regression", "release_target"), default="ci_regression")
    parser.add_argument("--baseline", type=Path, default=None)
    args = parser.parse_args()

    gates_doc = json.loads(args.gates.read_text(encoding="utf-8"))
    profile_cfg = gates_doc["profiles"][args.profile]
    report = json.loads(args.report.read_text(encoding="utf-8"))

    baseline_path = args.baseline
    if baseline_path is None and gates_doc.get("baseline_report"):
        candidate_path = HERE.parent / gates_doc["baseline_report"]
        if candidate_path.exists():
            baseline_path = candidate_path
    baseline = json.loads(baseline_path.read_text(encoding="utf-8")) if baseline_path and baseline_path.exists() else None

    checker = evaluate_gates(report, profile_cfg, baseline)
    passed = sum(1 for ok, _, _ in checker.results if ok)
    total = len(checker.results)
    failed = checker.failed()

    print(f"Quality Gate Profile: {args.profile} ({passed}/{total} passed)")
    for ok, name, detail in checker.results:
        tag = "PASS" if ok else "FAIL"
        print(f"  [{tag}] {name:46s} {detail}")

    if failed:
        print(f"\nGATE FAILED: {len(failed)} check(s) failed under profile '{args.profile}'.", file=sys.stderr)
        sys.exit(1)
    print(f"\nGATE PASSED: All {total} checks passed under profile '{args.profile}'.")


if __name__ == "__main__":
    main()
