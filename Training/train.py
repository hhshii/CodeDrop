#!/usr/bin/env python3
"""Train and evaluate a candidate-level OTP classifier with synthetic SMS templates."""

from __future__ import annotations

import argparse
import json
import math
import random
import re
import string
import struct
import unicodedata
from collections import Counter
from dataclasses import dataclass
from pathlib import Path


HERE = Path(__file__).resolve().parent
NUMBER = re.compile(r"(?<![a-z0-9.,])[0-9]{4,8}(?![a-z0-9]|[.,][0-9])", re.I)
NUMBER_AFTER_PUNCTUATION = re.compile(r"(?<![a-z0-9])(?<![0-9][.,])[0-9]{4,8}(?![a-z0-9]|[.,][0-9])", re.I)
CLAUSE = re.compile(r"[。；;！!\n]")
WINDOW = 23
LEXICON = (
    ("otp", r"验证码|驗證碼|verification code|\botp\b"),
    ("login", r"登录|登入|身份验证|密码|sign in|log in"),
    ("entry", r"输入|填写|填|使用|enter|\buse\b"),
    ("expiry", r"失效|分钟内|有效|expires|minutes"),
    ("secrecy", r"请勿|切勿|不得|不要|do not share|don't share|如非本人"),
    ("reference", r"订单|金额|流水|编号|尾号|积分|会员|invoice|reference|预订|工单"),
    ("collection", r"取件|快递|包裹|提货|领取|到店|出示|取货|配送"),
    ("auth_code", r"口令|安全[码碼]|動態密碼|动态密码|認證碼|authentication code|passcode"),
    ("auth_action", r"身分驗證|身份核验|驗證|核驗|核验|authenticate|verif(?:y|ies)|confirm this"),
    ("sensitive_change", r"更換|更换|重置|安全设置|解除账号|recovery|activat|chang(?:e|ing) your password"),
    ("delivery", r"取餐|自提|交付码|櫃檯|凭码|pickup|parcel|locker|courier|delivery|collect"),
    ("commercial", r"小票|动账|账单|帳單|优惠券|活動碼|活动码|满减|coupon|debited|costs"),
    ("passive_status", r"登录提醒|已登录|登入成功|已上线|已完成|已经|already|successful sign-in|payment complete"),
    ("support", r"客服|维修|热线|受理|預約|托运|support|assistance|booking|ticket|reception"),
    ("entry_variants", r"鍵入|键入|輸入|填入|填到|报给|\btype\b|\bprovide\b|\bpresent\b"),
)
PATTERNS = tuple((name, re.compile(pattern, re.I)) for name, pattern in LEXICON)
ADDITIONAL_CUES = {
    "login": r"登錄|sign[ -]in|log[ -]in(?:to)?|\blogin\b",
    "reference": r"尾碼|尾码|card ending|tracking number",
    "auth_code": r"安全口令|认证口令|認證口令|認證碼|认证码|security code|temporary (?:code|PIN)",
    "auth_action": r"驗明|确认本人|確認本人|prove ownership|approve (?:this|the) (?:sign[ -]in|transfer)",
    "sensitive_change": r"帳戶恢復|账户恢复|账号恢复|account recovery|recover your account",
    "delivery": r"領件|取領|取餐|shipment|counter|pick[ -]?up",
}
REFINED_PATTERNS = tuple(
    (name, re.compile(f"(?:{pattern})|(?:{ADDITIONAL_CUES[name]})", re.I))
    if name in ADDITIONAL_CUES else (name, re.compile(pattern, re.I))
    for name, pattern in LEXICON
)
ALTERNATIVES = re.compile(r"\s*(?:或(?:者)?|二选一|or)\s*", re.I)
DIRECT_LABEL = r"(?:验证[码碼]|驗證[码碼]|校验码|verification code|security code|\bOTP\b)"
DIRECT_LABEL_BEFORE = re.compile(DIRECT_LABEL + r"[\s:：]*(?:(?:is|为|為|是)[\s:：]*)?$", re.I)
DIRECT_LABEL_AFTER = re.compile(r"^\s*(?:is (?:your )?|为(?:您的)?|為(?:您的)?|是(?:您的)?)?" + DIRECT_LABEL, re.I)
LABEL_PURPOSE = r"(?:短信|登录|登入|登錄|注册|註冊|动态|動態|支付|交易)"
LABEL_CHINESE = r"(?:验证码|驗證碼|驗證代碼)"
LABEL_SERVICE = r"(?![\w.·-]{0,20}(?:请|請|勿|不要|忽略|提醒|泄露|洩露|提供))[\w.·-]{1,20}"
LABEL_ENGLISH = r"(?:[a-z][a-z0-9._-]{0,20}[ \t]+){0,2}(?:verification|security|login)[ -](?:code|passcode)"
LABEL_IN_BRACKETS = rf"[ \t]*(?:(?:{LABEL_SERVICE})?{LABEL_PURPOSE}{LABEL_CHINESE}|{LABEL_CHINESE}|{LABEL_ENGLISH}|\bOTP\b)[ \t]*"
BRACKETED_LABEL_AFTER = re.compile(rf"^[ \t]*(?:\({LABEL_IN_BRACKETS}\)|\[{LABEL_IN_BRACKETS}\]|【{LABEL_IN_BRACKETS}】)", re.I)
FULLWIDTH = str.maketrans("0123456789", "０１２３４５６７８９")


def normalize_with_clause_separators(text):
    return unicodedata.normalize("NFKC", text.replace("，", "、"))


@dataclass(frozen=True)
class Message:
    text: str
    expected: str | None


@dataclass(frozen=True)
class Features:
    patterns: tuple
    scoped: bool = False
    window: int = WINDOW
    divisor: int = 5
    alternatives: re.Pattern | None = None
    direct_labels: tuple[re.Pattern, re.Pattern] | None = None
    number_pattern: re.Pattern = NUMBER
    bracketed_label: re.Pattern | None = None


def load_templates():
    splits = json.loads((HERE / "templates.json").read_text(encoding="utf-8"))
    groups = set()
    fingerprints = set()
    for families in splits.values():
        for family, templates in families.items():
            if family in groups:
                raise ValueError(f"Template family repeated: {family}")
            groups.add(family)
            for template in templates:
                masked = re.sub(r"\{\w+\}|[0-9]+", "#", template.casefold())
                fingerprint = re.sub(r"[^\w#]", "", unicodedata.normalize("NFKC", masked))
                if fingerprint in fingerprints:
                    raise ValueError(f"Duplicate SMS template: {template}")
                fingerprints.add(fingerprint)
    return splits


def make_messages(families, seed, variants):
    rng = random.Random(seed)
    result = []
    for templates in families.values():
        for template in templates:
            fields = [name for _, name, _, _ in string.Formatter().parse(template) if name]
            code_fields = {name for name in fields if name.startswith("code")}
            if len(code_fields) > 1:
                raise ValueError(f"Multiple labeled candidates in {template}")
            seen = set()
            for _ in range(variants if fields else 1):
                digits = [f"{code:06d}" for code in rng.sample(range(1_000_000), 5)]
                replacements = dict(zip(("code", "id", "parcel", "first", "second"), digits))
                replacements.update(
                    code4=f"{rng.randrange(10_000):04d}",
                    code8=f"{rng.randrange(100_000_000):08d}",
                    amount=str(rng.randrange(1000, 10_000)),
                    decimal=f"{rng.randrange(10, 50_000)}.{rng.randrange(100):02d}",
                    year=str(rng.randrange(2022, 2030)),
                    phone=f"130{rng.randrange(100_000_000):08d}",
                )
                text = template.format_map(replacements)
                if rng.random() < 0.2:
                    text = text.translate(FULLWIDTH)
                expected = replacements[next(iter(code_fields))] if code_fields else None
                normalized = normalize_with_clause_separators(text)
                if normalized in seen:
                    continue
                seen.add(normalized)
                if expected and expected not in NUMBER_AFTER_PUNCTUATION.findall(normalized):
                    raise ValueError(f"Positive example has no labeled candidate: {template}")
                result.append(Message(text, expected))
    return result


def candidate_features(text, config):
    normalized = (normalize_with_clause_separators(text) if config.bracketed_label
                  else unicodedata.normalize("NFKC", text))
    candidates = list(config.number_pattern.finditer(normalized))
    if config.alternatives and any(
        config.alternatives.fullmatch(normalized[previous.end():current.start()])
        and previous[0] != current[0]
        for previous, current in zip(candidates, candidates[1:])
    ):
        return
    labeled = set()
    rows = []
    for index, number in enumerate(candidates):
        start = max(0, number.start() - config.window)
        end = min(len(normalized), number.end() + config.window)
        if config.scoped and index > 0:
            start = max(start, candidates[index - 1].end())
        if config.scoped and index + 1 < len(candidates):
            end = min(end, candidates[index + 1].start())
        left = CLAUSE.split(normalized[start:number.start()])[-1]
        right = CLAUSE.split(normalized[number.end():end])[0]
        has_bracketed_label = bool(config.bracketed_label and config.bracketed_label.match(right))
        if has_bracketed_label:
            labeled.add(number[0])
        if config.direct_labels:
            before, after = config.direct_labels
            if before.search(left) or after.match(right):
                labeled.add(number[0])
        features = [1.0, float(len(number[0]) == 6)]
        for _, pattern in config.patterns:
            left_distances = [len(left) - match.end() for match in pattern.finditer(left)]
            right_distances = [match.start() for match in pattern.finditer(right)]
            for distances in (left_distances, right_distances):
                features.append(1 / (1 + min(distances) / config.divisor) if distances else 0.0)
        if config.bracketed_label:
            features.append(float(has_bracketed_label))
        rows.append((number[0], features))
    if len(labeled) < 2:
        yield from rows


def probability(weights, features):
    logit = sum(weight * feature for weight, feature in zip(weights, features))
    return 1 / (1 + math.exp(-logit))


def fit(messages, config):
    examples = [(features, candidate == row.expected) for row in messages
                for candidate, features in candidate_features(row.text, config)]
    weights = [0.0] * (2 + 2 * len(config.patterns) + int(config.bracketed_label is not None))
    for _ in range(350):
        gradient = [0.0] * len(weights)
        for features, expected in examples:
            error = probability(weights, features) - expected
            for index, feature in enumerate(features):
                gradient[index] += error * feature
        weights = [weight - 0.8 * (delta / len(examples) + 0.003 * weight)
                   for weight, delta in zip(weights, gradient)]
    return [struct.unpack("<f", struct.pack("<f", weight))[0] for weight in weights]


def rank(messages, weights, config):
    for row in messages:
        scores = {}
        for candidate, features in candidate_features(row.text, config):
            scores[candidate] = max(scores.get(candidate, 0), probability(weights, features))
        yield row, sorted(scores.items(), key=lambda item: item[1], reverse=True)


def evaluate(ranked, threshold, margin):
    counts = Counter(correct=0, false_accepts=0, missed=0, negatives=0)
    for row, scores in ranked:
        chosen = None
        if scores and scores[0][1] >= threshold:
            if len(scores) == 1 or scores[0][1] - scores[1][1] >= margin:
                chosen = scores[0][0]
        if chosen is not None and chosen != row.expected:
            counts["false_accepts"] += 1
        if row.expected is None:
            counts["negatives"] += 1
        elif chosen == row.expected:
            counts["correct"] += 1
        else:
            counts["missed"] += 1
    return counts


def calibration_key(metrics, threshold, margin):
    return (-metrics["false_accepts"], metrics["correct"], threshold, margin)


def calibrate(ranked):
    settings = [(t / 100, m / 100) for t in range(60, 96, 5) for m in range(10, 41, 5)]
    return max(settings, key=lambda p: calibration_key(evaluate(ranked, *p), *p))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--model", choices=("refined-32", "format-33"), default="refined-32")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    splits = load_templates()
    generation = {"seed": (1103, 8), "train": (2207, 8), "refine": (5519, 8),
                  "validation": (3301, 4), "test": (4409, 4), "audit": (6607, 4),
                  "challenge": (7703, 4), "formatTrain": (8803, 8),
                  "formatValidation": (9901, 4), "formatHoldout": (11003, 4)}
    data = {split: make_messages(splits[split], *settings) for split, settings in generation.items()}
    seed = data["seed"]
    expanded = seed + data["train"]
    print("Templates by split:", {name: sum(map(len, families.values())) for name, families in splits.items()})
    print("Messages by split:", {name: len(messages) for name, messages in data.items()})

    models = {}
    experiments = [
        ("seed-16", seed, Features(PATTERNS[:7])),
        ("expanded-16", expanded, Features(PATTERNS[:7])),
        ("context-32", expanded, Features(PATTERNS)),
        ("scoped-32", expanded + data["refine"], Features(PATTERNS, scoped=True)),
        ("refined-32", expanded + data["refine"], Features(
            REFINED_PATTERNS, scoped=True, window=40, divisor=10, alternatives=ALTERNATIVES,
            direct_labels=(DIRECT_LABEL_BEFORE, DIRECT_LABEL_AFTER),
        )),
        ("format-33", expanded + data["refine"] + data["formatTrain"], Features(
            REFINED_PATTERNS, scoped=True, window=40, divisor=10, alternatives=ALTERNATIVES,
            direct_labels=(DIRECT_LABEL_BEFORE, DIRECT_LABEL_AFTER),
            number_pattern=NUMBER_AFTER_PUNCTUATION, bracketed_label=BRACKETED_LABEL_AFTER,
        )),
    ]
    for name, training, config in experiments:
        weights = fit(training, config)
        ranked = list(rank(data["validation"], weights, config))
        format_ranked = list(rank(data["formatValidation"], weights, config))
        calibration_data = ranked + format_ranked if config.bracketed_label else ranked
        threshold, margin = (0.75, 0.20) if name == "seed-16" else calibrate(calibration_data)
        validation_metrics = evaluate(ranked + format_ranked, threshold, margin)
        models[name] = (weights, threshold, margin, validation_metrics, config)

    selected = args.model
    for name, (weights, threshold, margin, validation_metrics, config) in models.items():
        holdouts = {split: dict(evaluate(rank(data[split], weights, config), threshold, margin))
                    for split in ("test", "audit", "challenge", "formatHoldout")}
        print(f"{name}: threshold={threshold:.2f}, margin={margin:.2f}, "
              f"validation={dict(validation_metrics)}, holdouts={holdouts}")

    weights, threshold, margin, _, config = models[selected]
    artifact = {
        "version": 2,
        "model": selected,
        "training_source": "synthetic templates",
        "normalization": "NFKC",
        "clause_separator_replacements": {"，": "、"} if config.bracketed_label else {},
        "candidate_pattern": config.number_pattern.pattern,
        "regex_ignore_case": True,
        "clause_separator_pattern": CLAUSE.pattern,
        "context_window": config.window,
        "stop_context_at_adjacent_candidate": config.scoped,
        "distance_divisor": config.divisor,
        "alternatives_pattern": config.alternatives.pattern if config.alternatives else None,
        "direct_label_patterns": [pattern.pattern for pattern in config.direct_labels] if config.direct_labels else None,
        "bracketed_label_pattern": config.bracketed_label.pattern if config.bracketed_label else None,
        "bracketed_label_weight": weights[-1] if config.bracketed_label else None,
        "bias": weights[0],
        "six_digit_weight": weights[1],
        "contexts": [
            {"name": name, "pattern": pattern.pattern, "left": weights[2 + index * 2],
             "right": weights[3 + index * 2]}
            for index, (name, pattern) in enumerate(config.patterns)
        ],
        "threshold": threshold,
        "minimum_margin": margin,
    }
    output = args.output or HERE / ("model-format.json" if selected == "format-33" else "model.json")
    output.write_text(json.dumps(artifact, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Saved {selected} with {len(weights)} float32 parameters to {output}.")


if __name__ == "__main__":
    main()
