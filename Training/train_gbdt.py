#!/usr/bin/env python3
"""Train a pure-Python candidate-level GBDT OTP classifier and emit OTPGBDTModel.swift.

Uses only Python 3.9+ stdlib and Training/generate_automaton.py's scan_lexicon(text)
so Python training and Swift runtime share bit-identical UTF-8 byte features.
"""

from __future__ import annotations

import argparse
import json
import math
import random
import re
import string
import struct
import sys
import time
import unicodedata
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, Sequence

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parent
DEFAULT_SWIFT_OUT = REPO_ROOT / "CodeDrop" / "OTPGBDTModel.swift"

if str(HERE) not in sys.path:
    sys.path.insert(0, str(HERE))

# Category enum order must match OTPLexiconCategory rawValue (0..11) in OTPLexiconAutomaton.swift.
CATEGORY_NAMES = (
    "strongLabel",     # 0
    "shortLabel",      # 1
    "authPurpose",     # 2
    "inputAction",     # 3
    "expiry",          # 4
    "secrecy",         # 5
    "refBefore",       # 6
    "refAfter",        # 7
    "otherPurpose",    # 8
    "destination",     # 9
    "passiveStatus",   # 10
    "distraction",     # 11
)
CATEGORY_TO_INDEX = {name: i for i, name in enumerate(CATEGORY_NAMES)}

CAT_STRONG_LABEL = 0
CAT_SHORT_LABEL = 1
CAT_AUTH_PURPOSE = 2
CAT_INPUT_ACTION = 3
CAT_EXPIRY = 4
CAT_SECRECY = 5
CAT_REF_BEFORE = 6
CAT_REF_AFTER = 7
CAT_OTHER_PURPOSE = 8
CAT_DESTINATION = 9
CAT_PASSIVE_STATUS = 10
CAT_DISTRACTION = 11

FEATURE_NAMES = (
    # Candidate intrinsics (0..5)
    "digitLength",
    "isSixDigits",
    "isGrouped",
    "candidateCount",
    "isRepeatedValue",
    "relativePosition",
    # Same-clause scoped proximity signals (6..23)
    "same_strongLabel_L",
    "same_strongLabel_R",
    "same_shortLabel_L",
    "same_shortLabel_R",
    "same_authPurpose_L",
    "same_authPurpose_R",
    "same_inputAction_L",
    "same_inputAction_R",
    "same_expiry_L",
    "same_expiry_R",
    "same_secrecy_L",
    "same_secrecy_R",
    "same_refBefore_L",
    "same_refAfter_R",
    "same_otherPurpose_LR",
    "same_destination_L",
    "same_passiveStatus_LR",
    "same_distraction_LR",
    # Cross-clause / same-paragraph signals (24..29)
    "cross_strongLabel",
    "cross_authPurpose",
    "cross_expiry",
    "cross_secrecy",
    "cross_passiveStatus",
    "cross_otherPurpose",
    # Structural & relational signals (30..33)
    "hasBracketedLabelRight",
    "hasImmediateSeparatorLeft",
    "isAlternative",
    "isInURL",
)
FEATURE_COUNT = len(FEATURE_NAMES)
assert FEATURE_COUNT == 34

SAME_CLAUSE_MAX_BYTES = 64
CROSS_CLAUSE_MAX_BYTES = 128

# Exact candidate regex mirrored from Shared/OTPText.swift
CANDIDATE_RE = re.compile(
    r"(?<![a-z0-9])(?<![0-9][.,،٫٬/\- ])"
    r"(?:[0-9]{4}[- ][0-9]{4}|[0-9]{3}[- ][0-9]{3}|[0-9]{2}(?: [0-9]{2}){2,3}|[0-9](?: [0-9]){3,7}|[0-9]{4,8})"
    r"(?![a-z0-9]|[.,،٫٬/\-][0-9]| (?![0-9]{1,3} *(?:分钟|分鐘|分内|秒|minutes?\b|mins?\b|seconds?\b))[0-9])",
    re.IGNORECASE,
)

FULLWIDTH_DIGITS = str.maketrans("0123456789", "０１２３４５６７８９")

# Short copula literals allowed between a left label and candidate (lowercase ASCII or UTF-8 bytes)
COPULA_LITERALS = frozenset(
    s.encode("utf-8")
    for s in (
        "is", "was", "is your", "is the",
        "est", "ist", "lautet", "es", "é", "è", "là",
        "adalah", "ialah", "to", "je", "este", "är", "on",
        "είναι", "คือ", "هو", "است", "है", "הוא",
        "为", "為", "是", "为您的", "為您的", "是您的",
        "は", "는", "은",
    )
)

ALTERNATIVE_TOKENS = frozenset(
    s.encode("utf-8")
    for s in (
        "or", "and", "ou", "o", "oder", "или", "أو", "یا", "หรือ",
        "或", "或者", "二选一", "和", "与", "與", "及", "/",
    )
)

URL_NEEDLES = (
    b"http://",
    b"https://",
    b"www.",
    b"?code=",
    b"&code=",
    b"?otp=",
    b"&otp=",
    b"?pin=",
    b"&pin=",
)


def f32(value: float) -> float:
    return struct.unpack("<f", struct.pack("<f", value))[0]


def f32_proximity(byte_dist: int, divisor: float) -> float:
    t1 = f32(f32(float(byte_dist)) / f32(divisor))
    t2 = f32(f32(1.0) + t1)
    return f32(f32(1.0) / t2)


def fmt_f32(value: float) -> str:
    v = f32(value)
    if v == 0.0:
        return "0.0"
    for digits in range(1, 10):
        s = f"{v:.{digits}g}"
        if f32(float(s)) == v:
            if "." not in s and "e" not in s and "E" not in s:
                s += ".0"
            return s
    s = f"{v:.9g}"
    if "." not in s and "e" not in s and "E" not in s:
        s += ".0"
    return s


def normalize_otp_text(text: str) -> str:
    """Exact mirror of Shared/OTPText.swift OTPText.normalized(_:)."""
    out: list[str] = []
    for ch in text:
        cp = ord(ch)
        if cp == 0x20 or cp == 0x09:
            if not out or out[-1] != " ":
                out.append(" ")
        elif cp <= 0x7F or (0x4E00 <= cp <= 0x9FFF):
            out.append(ch)
        elif (
            cp in (0x061C, 0x200B, 0x200E, 0x200F, 0x2060, 0xFEFF)
            or (0x202A <= cp <= 0x202E)
            or (0x2066 <= cp <= 0x2069)
        ):
            continue
        elif cp == 0xFF0C:
            out.append("、")
        elif 0xFF01 <= cp <= 0xFF5E:
            out.append(chr(cp - 0xFEE0))
        elif (0x2010 <= cp <= 0x2013) or cp == 0x2212:
            out.append("-")
        else:
            cat = unicodedata.category(ch)
            if cat == "Nd":
                out.append(chr(48 + unicodedata.digit(ch)))
            elif cat == "Zs":
                if not out or out[-1] != " ":
                    out.append(" ")
            else:
                out.append(ch)
    return unicodedata.normalize("NFC", "".join(out)).strip()


@dataclass(frozen=True)
class CandidateUTF8:
    start_utf8: int
    end_utf8: int
    compact: str
    is_grouped: bool


@dataclass(frozen=True)
class Hit:
    category: int
    start_utf8: int
    end_utf8: int


def find_candidates_utf8(normalized: str) -> list[CandidateUTF8]:
    matches = list(CANDIDATE_RE.finditer(normalized))
    if not matches:
        return []
    # Map character index -> UTF-8 byte offset once in O(len(normalized)).
    char_to_byte = [0] * (len(normalized) + 1)
    offset = 0
    for idx, ch in enumerate(normalized):
        offset += len(ch.encode("utf-8"))
        char_to_byte[idx + 1] = offset

    result: list[CandidateUTF8] = []
    for m in matches:
        raw = m.group(0)
        compact = "".join(c for c in raw if "0" <= c <= "9")
        is_grouped = (" " in raw) or ("-" in raw)
        result.append(
            CandidateUTF8(
                start_utf8=char_to_byte[m.start()],
                end_utf8=char_to_byte[m.end()],
                compact=compact,
                is_grouped=is_grouped,
            )
        )
    return result


def _load_scanner():
    import generate_automaton  # type: ignore

    return generate_automaton.scan_lexicon


def _adapt_hits(raw_hits) -> list[Hit]:
    adapted: list[Hit] = []
    for h in raw_hits:
        if isinstance(h, Hit):
            adapted.append(h)
            continue
        if hasattr(h, "start_utf8") and hasattr(h, "end_utf8"):
            cat_id = getattr(h, "category_id", None)
            if cat_id is None:
                cat = getattr(h, "category")
                cat_id = CATEGORY_TO_INDEX[cat] if isinstance(cat, str) else int(cat)
            adapted.append(Hit(int(cat_id), int(h.start_utf8), int(h.end_utf8)))
        else:
            cat, start, end = h[0], h[1], h[2]
            cat_id = CATEGORY_TO_INDEX[cat] if isinstance(cat, str) else int(cat)
            adapted.append(Hit(cat_id, int(start), int(end)))
    return adapted


# ---- UTF-8 byte-level helper functions (mirrored 1:1 in OTPCandidateScorer.swift) ----

def _is_ascii_ws(b: int) -> bool:
    return b == 0x20 or b == 0x09 or b == 0x0D or b == 0x0A


def _is_pure_sep_at(data: bytes, pos: int, limit: int) -> int:
    """Return byte length (>0) if data[pos] is a pure non-clause immediate separator, else 0."""
    b = data[pos]
    if b in (0x20, 0x09, 0x28, 0x5B, 0x22, 0x27, 0x23, 0x3D, 0x2D):
        # space, tab, (, [, ", ', #, =, -
        return 1
    if b == 0xE2 and pos + 2 < limit and data[pos + 1] == 0x80 and data[pos + 2] == 0x94:
        # — (em dash U+2014)
        return 3
    if b == 0xE3 and pos + 2 < limit and data[pos + 1] == 0x80 and data[pos + 2] in (0x90, 0x8C, 0x8E):
        # 【 U+3010, 「 U+300C, 『 U+300E
        return 3
    return 0


def _all_pure_sep(data: bytes, start: int, end: int) -> bool:
    p = start
    while p < end:
        step = _is_pure_sep_at(data, p, end)
        if step == 0:
            return False
        p += step
    return True


def _clause_delim_at(data: bytes, pos: int, n: int) -> tuple[int, int]:
    """Check if a clause delimiter starts at pos.
    Returns (byte_len, kind):
      kind == 0: not a delimiter
      kind == 1: hard clause delimiter
      kind == 2: colon delimiter (: or ：)
      kind == 3: newline delimiter (\n)
    """
    b = data[pos]
    if b < 0x80:
        if b in (0x2C, 0x3B, 0x21, 0x3F, 0x0D):
            # , ; ! ? \r
            return (1, 1)
        if b == 0x0A:
            return (1, 3)
        if b == 0x3A:
            return (1, 2)
        if b == 0x2E:
            # ASCII '.' is a clause delimiter when at EOF or followed by ws or closing bracket.
            if pos + 1 >= n:
                return (1, 1)
            nxt = data[pos + 1]
            if nxt in (0x20, 0x09, 0x0D, 0x0A, 0x29, 0x5D, 0x22, 0x27):
                return (1, 1)
            if nxt == 0xE3 and pos + 3 < n and data[pos + 2] == 0x80 and data[pos + 3] in (0x91, 0x8D, 0x8F):
                return (1, 1)
        return (0, 0)
    if pos + 2 < n:
        b1 = data[pos + 1]
        b2 = data[pos + 2]
        if b == 0xE3 and b1 == 0x80 and (b2 == 0x81 or b2 == 0x82):
            # 、 or 。
            return (3, 1)
        if b == 0xEF and b1 == 0xBC:
            if b2 in (0x8C, 0x9B, 0x81, 0x9F):
                # ， ； ！ ？
                return (3, 1)
            if b2 == 0x9A:
                # ：
                return (3, 2)
        if b == 0xE0 and b1 == 0xA5 and b2 == 0xA4:
            # । (Devanagari danda)
            return (3, 1)
    return (0, 0)


def _utf8_char_step(b: int) -> int:
    if b < 0x80:
        return 1
    if (b & 0xE0) == 0xC0:
        return 2
    if (b & 0xF0) == 0xE0:
        return 3
    if (b & 0xF8) == 0xF0:
        return 4
    return 1


def _align_utf8_forward(data: bytes, pos: int, limit: int) -> int:
    while pos < limit and (data[pos] & 0xC0) == 0x80:
        pos += 1
    return pos


def _compute_left_clause_start(data: bytes, prev_bound: int, cand_start: int) -> int:
    n = len(data)
    min_left = max(prev_bound, cand_start - SAME_CLAUSE_MAX_BYTES)
    min_left = _align_utf8_forward(data, min_left, cand_start)
    clause_start = min_left
    p = min_left
    while p < cand_start:
        dlen, kind = _clause_delim_at(data, p, n)
        if kind == 1:
            clause_start = p + dlen
            p += dlen
            continue
        if kind == 2:
            # Colon on left: break UNLESS only pure separators remain up to cand_start.
            if not _all_pure_sep(data, p + dlen, cand_start):
                clause_start = p + dlen
            p += dlen
            continue
        if kind == 3:
            # Single newline on left: allow ONLY if pure separators remain up to cand_start
            # AND the byte immediately before is not another newline/CR.
            prev_is_nl = p > min_left and data[p - 1] in (0x0A, 0x0D)
            if prev_is_nl or not _all_pure_sep(data, p + dlen, cand_start):
                clause_start = p + dlen
            p += dlen
            continue
        p += _utf8_char_step(data[p])
    return clause_start


def _compute_right_clause_end(data: bytes, cand_end: int, next_bound: int) -> int:
    n = len(data)
    max_right = min(next_bound, cand_end + SAME_CLAUSE_MAX_BYTES)
    p = cand_end
    while p < max_right:
        dlen, kind = _clause_delim_at(data, p, n)
        if kind != 0:
            return p
        step = _utf8_char_step(data[p])
        if p + step > max_right:
            return p
        p += step
    return max_right


def _compute_cross_left_start(data: bytes, prev_bound: int, cand_start: int) -> int:
    min_left = max(prev_bound, cand_start - CROSS_CLAUSE_MAX_BYTES)
    min_left = _align_utf8_forward(data, min_left, cand_start)
    cross_start = min_left
    p = min_left
    while p < cand_start:
        if data[p] == 0x0A:
            q = p + 1
            while q < cand_start and data[q] in (0x20, 0x09, 0x0D):
                q += 1
            if q < cand_start and data[q] == 0x0A:
                cross_start = q + 1
                p = q + 1
                continue
        p += 1
    return cross_start


def _compute_cross_right_end(data: bytes, cand_end: int, next_bound: int) -> int:
    max_right = min(next_bound, cand_end + CROSS_CLAUSE_MAX_BYTES)
    p = cand_end
    while p < max_right:
        if data[p] == 0x0A:
            q = p + 1
            while q < max_right and data[q] in (0x20, 0x09, 0x0D):
                q += 1
            if q < max_right and data[q] == 0x0A:
                return p
        p += 1
    return max_right


def _has_bracketed_label_right(
    data: bytes, cand_end: int, next_bound: int, hits: Sequence[Hit]
) -> bool:
    n = len(data)
    p = cand_end
    while p < next_bound and data[p] in (0x20, 0x09):
        p += 1
    if p >= next_bound:
        return False

    close_ascii = 0
    close_utf8_b2 = 0
    if data[p] == 0x28:  # (
        inner_start = p + 1
        close_ascii = 0x29  # )
    elif data[p] == 0x5B:  # [
        inner_start = p + 1
        close_ascii = 0x5D  # ]
    elif data[p] == 0xE3 and p + 2 < next_bound and data[p + 1] == 0x80 and data[p + 2] == 0x90:  # 【
        inner_start = p + 3
        close_utf8_b2 = 0x91  # 】
    else:
        return False

    limit = min(next_bound, inner_start + 64)
    q = inner_start
    inner_end = -1
    while q < limit:
        if close_ascii != 0:
            if data[q] == close_ascii:
                inner_end = q
                break
        else:
            if data[q] == 0xE3 and q + 2 < limit and data[q + 1] == 0x80 and data[q + 2] == close_utf8_b2:
                inner_end = q
                break
        dlen, kind = _clause_delim_at(data, q, n)
        if kind != 0:
            return False
        q += _utf8_char_step(data[q])

    if inner_end <= inner_start:
        return False

    has_strong_near_end = False
    for h in hits:
        if h.start_utf8 < inner_start or h.end_utf8 > inner_end:
            continue
        if h.category in (
            CAT_SECRECY,
            CAT_DISTRACTION,
            CAT_OTHER_PURPOSE,
            CAT_REF_AFTER,
            CAT_DESTINATION,
            CAT_PASSIVE_STATUS,
        ):
            return False
        if h.category == CAT_STRONG_LABEL and (inner_end - h.end_utf8) <= 6:
            has_strong_near_end = True
    return has_strong_near_end


def _strip_gap_and_lowercase(data: bytes, start: int, end: int) -> bytes:
    """Strip leading/trailing separator bytes and lowercase ASCII."""
    s = start
    e = end
    while s < e:
        b = data[s]
        if b in (0x20, 0x09, 0x0D, 0x0A, 0x3A, 0x3D, 0x2D, 0x23, 0x28, 0x5B, 0x22, 0x27):
            s += 1
        elif s + 2 < e and data[s] == 0xEF and data[s + 1] == 0xBC and data[s + 2] == 0x9A:
            s += 3
        elif s + 2 < e and data[s] == 0xE2 and data[s + 1] == 0x80 and data[s + 2] == 0x94:
            s += 3
        elif s + 2 < e and data[s] == 0xE3 and data[s + 1] == 0x80 and data[s + 2] in (0x90, 0x8C, 0x8E):
            s += 3
        else:
            break
    while e > s:
        b = data[e - 1]
        if b in (0x20, 0x09, 0x0D, 0x0A, 0x3A, 0x3D, 0x2D, 0x23, 0x28, 0x5B, 0x22, 0x27):
            e -= 1
        elif e - 3 >= s and data[e - 3] == 0xEF and data[e - 2] == 0xBC and data[e - 1] == 0x9A:
            e -= 3
        elif e - 3 >= s and data[e - 3] == 0xE2 and data[e - 2] == 0x80 and data[e - 1] == 0x94:
            e -= 3
        elif e - 3 >= s and data[e - 3] == 0xE3 and data[e - 2] == 0x80 and data[e - 1] in (0x90, 0x8C, 0x8E):
            e -= 3
        else:
            break
    if s >= e:
        return b""
    out = bytearray(e - s)
    for i in range(e - s):
        b = data[s + i]
        out[i] = b + 32 if (65 <= b <= 90) else b
    return bytes(out)


def _is_alternative_between(data: bytes, start: int, end: int) -> bool:
    if start >= end or (end - start) > 24:
        return False
    s = start
    e = end
    while s < e and _is_ascii_ws(data[s]):
        s += 1
    while e > s and _is_ascii_ws(data[e - 1]):
        e -= 1
    if s >= e:
        return False
    out = bytearray(e - s)
    for i in range(e - s):
        b = data[s + i]
        out[i] = b + 32 if (65 <= b <= 90) else b
    return bytes(out) in ALTERNATIVE_TOKENS


def _is_in_url(data: bytes, cand_start: int) -> bool:
    if cand_start == 0:
        return False
    min_pos = max(0, cand_start - 80)
    p = cand_start
    while p > min_pos:
        b = data[p - 1]
        if b in (0x20, 0x09, 0x0D, 0x0A, 0x3C, 0x3E, 0x28, 0x29, 0x5B, 0x5D, 0x22, 0x27):
            break
        p -= 1
    if p >= cand_start:
        return False
    token = bytearray(cand_start - p)
    has_dot = False
    for i in range(cand_start - p):
        b = data[p + i]
        if b == 0x2E:
            has_dot = True
        token[i] = b + 32 if (65 <= b <= 90) else b
    tok = bytes(token)
    for needle in URL_NEEDLES:
        if needle in tok:
            return True
    if has_dot and tok.endswith(b"/"):
        return True
    return False


def extract_features_for_message(
    utf8_bytes: bytes,
    candidates: Sequence[CandidateUTF8],
    hits: Sequence[Hit],
) -> list[list[float]]:
    """Extract fixed-size float32 feature vectors (length 34) for every candidate."""
    if not candidates:
        return []
    total_utf8 = len(utf8_bytes)
    cand_count = len(candidates)
    value_counts = Counter(c.compact for c in candidates)
    cand_count_f = f32(float(min(cand_count, 8)))
    total_utf8_f = f32(float(max(1, total_utf8)))

    all_features: list[list[float]] = []

    for idx, cand in enumerate(candidates):
        feats = [f32(0.0)] * FEATURE_COUNT
        prev_bound = candidates[idx - 1].end_utf8 if idx > 0 else 0
        next_bound = candidates[idx + 1].start_utf8 if idx + 1 < cand_count else total_utf8

        # Group A: Candidate intrinsics (0..5)
        digit_len = len(cand.compact)
        feats[0] = f32(float(digit_len))
        feats[1] = f32(1.0) if digit_len == 6 else f32(0.0)
        feats[2] = f32(1.0) if cand.is_grouped else f32(0.0)
        feats[3] = cand_count_f
        feats[4] = f32(1.0) if value_counts[cand.compact] > 1 else f32(0.0)
        feats[5] = f32(f32(float(cand.start_utf8)) / total_utf8_f)

        # Compute clause and cross-clause UTF-8 boundaries
        left_clause_start = _compute_left_clause_start(utf8_bytes, prev_bound, cand.start_utf8)
        right_clause_end = _compute_right_clause_end(utf8_bytes, cand.end_utf8, next_bound)
        cross_left_start = _compute_cross_left_start(utf8_bytes, prev_bound, cand.start_utf8)
        cross_right_end = _compute_cross_right_end(utf8_bytes, cand.end_utf8, next_bound)

        # Track closest negative blockers inside same-clause gaps so labels/purposes cannot jump across them.
        # A left cue h is blocked if a left blocker extends to or past h.end_utf8 (handles overlaps like 验证码+码到).
        max_left_blocker_end = -1
        # A right cue h is blocked if a right blocker finishes at or before h.start_utf8.
        min_right_blocker_end = total_utf8 + 1
        # A completed/passive status in a preceding cross-clause prevents borrowing authPurpose from it.
        has_cross_left_passive = False

        for h in hits:
            if h.start_utf8 >= left_clause_start and h.end_utf8 <= cand.start_utf8:
                if h.category in (CAT_REF_BEFORE, CAT_DESTINATION, CAT_OTHER_PURPOSE, CAT_DISTRACTION):
                    if h.end_utf8 > max_left_blocker_end:
                        max_left_blocker_end = h.end_utf8
            elif h.start_utf8 >= cand.end_utf8 and h.end_utf8 <= right_clause_end:
                if h.category in (
                    CAT_SECRECY,
                    CAT_DISTRACTION,
                    CAT_REF_AFTER,
                    CAT_OTHER_PURPOSE,
                    CAT_DESTINATION,
                ):
                    if h.end_utf8 < min_right_blocker_end:
                        min_right_blocker_end = h.end_utf8
            elif h.start_utf8 >= cross_left_start and h.end_utf8 <= left_clause_start:
                if h.category == CAT_PASSIVE_STATUS:
                    has_cross_left_passive = True

        has_imm_sep = False

        # Single pass over hits to populate Group B (6..23) and Group C (24..29)
        for h in hits:
            cat = h.category
            # Same-clause LEFT
            if h.start_utf8 >= left_clause_start and h.end_utf8 <= cand.start_utf8:
                dist = cand.start_utf8 - h.end_utf8
                score = f32_proximity(dist, 24.0)
                if cat == CAT_STRONG_LABEL:
                    if h.end_utf8 > max_left_blocker_end:
                        if score > feats[6]:
                            feats[6] = score
                        if not has_imm_sep:
                            stripped = _strip_gap_and_lowercase(utf8_bytes, h.end_utf8, cand.start_utf8)
                            if not stripped or stripped in COPULA_LITERALS:
                                has_imm_sep = True
                elif cat == CAT_SHORT_LABEL:
                    if h.end_utf8 > max_left_blocker_end:
                        if score > feats[8]:
                            feats[8] = score
                        if not has_imm_sep:
                            stripped = _strip_gap_and_lowercase(utf8_bytes, h.end_utf8, cand.start_utf8)
                            if not stripped or stripped in COPULA_LITERALS:
                                has_imm_sep = True
                elif cat == CAT_AUTH_PURPOSE:
                    if h.end_utf8 > max_left_blocker_end:
                        if score > feats[10]:
                            feats[10] = score
                elif cat == CAT_INPUT_ACTION:
                    if score > feats[12]:
                        feats[12] = score
                elif cat == CAT_EXPIRY:
                    if score > feats[14]:
                        feats[14] = score
                elif cat == CAT_SECRECY:
                    if score > feats[16]:
                        feats[16] = score
                elif cat == CAT_REF_BEFORE:
                    if score > feats[18]:
                        feats[18] = score
                elif cat == CAT_OTHER_PURPOSE:
                    if score > feats[20]:
                        feats[20] = score
                elif cat == CAT_DESTINATION:
                    if score > feats[21]:
                        feats[21] = score
                elif cat == CAT_PASSIVE_STATUS:
                    if score > feats[22]:
                        feats[22] = score
                elif cat == CAT_DISTRACTION:
                    if score > feats[23]:
                        feats[23] = score

            # Same-clause RIGHT
            elif h.start_utf8 >= cand.end_utf8 and h.end_utf8 <= right_clause_end:
                dist = h.start_utf8 - cand.end_utf8
                score = f32_proximity(dist, 24.0)
                if cat == CAT_STRONG_LABEL:
                    if h.start_utf8 < min_right_blocker_end:
                        if score > feats[7]:
                            feats[7] = score
                elif cat == CAT_SHORT_LABEL:
                    if h.start_utf8 < min_right_blocker_end:
                        if score > feats[9]:
                            feats[9] = score
                elif cat == CAT_AUTH_PURPOSE:
                    if h.start_utf8 < min_right_blocker_end:
                        if score > feats[11]:
                            feats[11] = score
                elif cat == CAT_INPUT_ACTION:
                    if score > feats[13]:
                        feats[13] = score
                elif cat == CAT_EXPIRY:
                    if score > feats[15]:
                        feats[15] = score
                elif cat == CAT_SECRECY:
                    if score > feats[17]:
                        feats[17] = score
                elif cat == CAT_REF_AFTER:
                    if score > feats[19]:
                        feats[19] = score
                elif cat == CAT_OTHER_PURPOSE:
                    if score > feats[20]:
                        feats[20] = score
                elif cat == CAT_PASSIVE_STATUS:
                    if score > feats[22]:
                        feats[22] = score
                elif cat == CAT_DISTRACTION:
                    if score > feats[23]:
                        feats[23] = score

            # Cross-clause LEFT (strictly outside same-clause left, within paragraph)
            elif h.start_utf8 >= cross_left_start and h.end_utf8 <= left_clause_start:
                dist = cand.start_utf8 - h.end_utf8
                score = f32_proximity(dist, 48.0)
                if cat == CAT_STRONG_LABEL:
                    if score > feats[24]:
                        feats[24] = score
                elif cat == CAT_AUTH_PURPOSE:
                    if not has_cross_left_passive and score > feats[25]:
                        feats[25] = score
                elif cat == CAT_EXPIRY:
                    if score > feats[26]:
                        feats[26] = score
                elif cat == CAT_SECRECY:
                    if score > feats[27]:
                        feats[27] = score
                elif cat == CAT_PASSIVE_STATUS:
                    if score > feats[28]:
                        feats[28] = score
                elif cat == CAT_OTHER_PURPOSE:
                    if score > feats[29]:
                        feats[29] = score

            # Cross-clause RIGHT (strictly outside same-clause right, within paragraph)
            elif h.start_utf8 >= right_clause_end and h.end_utf8 <= cross_right_end:
                dist = h.start_utf8 - cand.end_utf8
                score = f32_proximity(dist, 48.0)
                if cat == CAT_STRONG_LABEL:
                    if score > feats[24]:
                        feats[24] = score
                elif cat == CAT_AUTH_PURPOSE:
                    if score > feats[25]:
                        feats[25] = score
                elif cat == CAT_EXPIRY:
                    if score > feats[26]:
                        feats[26] = score
                elif cat == CAT_SECRECY:
                    if score > feats[27]:
                        feats[27] = score
                elif cat == CAT_PASSIVE_STATUS:
                    if score > feats[28]:
                        feats[28] = score
                elif cat == CAT_OTHER_PURPOSE:
                    if score > feats[29]:
                        feats[29] = score

        # Group D: Structural & relational signals (30..33)
        feats[30] = (
            f32(1.0)
            if _has_bracketed_label_right(utf8_bytes, cand.end_utf8, next_bound, hits)
            else f32(0.0)
        )
        feats[31] = f32(1.0) if has_imm_sep else f32(0.0)

        is_alt = False
        if idx > 0 and candidates[idx - 1].compact != cand.compact:
            if _is_alternative_between(utf8_bytes, candidates[idx - 1].end_utf8, cand.start_utf8):
                is_alt = True
        if not is_alt and idx + 1 < cand_count and candidates[idx + 1].compact != cand.compact:
            if _is_alternative_between(utf8_bytes, cand.end_utf8, candidates[idx + 1].start_utf8):
                is_alt = True
        feats[32] = f32(1.0) if is_alt else f32(0.0)
        feats[33] = f32(1.0) if _is_in_url(utf8_bytes, cand.start_utf8) else f32(0.0)

        all_features.append(feats)

    return all_features


# ---- Dataset Loading & Deterministic Training Augmentation ----

@dataclass(frozen=True)
class Message:
    text: str
    expected: str | None
    is_ambiguous_multi_otp: bool = False


def load_templates() -> dict[str, dict[str, list[str]]]:
    splits = json.loads((HERE / "templates.json").read_text(encoding="utf-8"))
    groups: set[str] = set()
    fingerprints: set[str] = set()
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


def make_messages(families: dict[str, list[str]], seed: int, variants: int) -> list[Message]:
    rng = random.Random(seed)
    result: list[Message] = []
    for templates in families.values():
        for template in templates:
            fields = [name for _, name, _, _ in string.Formatter().parse(template) if name]
            code_fields = {name for name in fields if name.startswith("code")}
            is_ambiguous = ("first" in fields and "second" in fields)
            if len(code_fields) > 1:
                raise ValueError(f"Multiple labeled candidates in {template}")
            seen: set[str] = set()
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
                    text = text.translate(FULLWIDTH_DIGITS)
                expected = replacements[next(iter(code_fields))] if code_fields else None
                normalized = normalize_otp_text(text)
                if normalized in seen:
                    continue
                seen.add(normalized)
                if expected and expected not in [c.compact for c in find_candidates_utf8(normalized)]:
                    raise ValueError(f"Positive example has no labeled candidate: {template}")
                result.append(Message(text, expected, is_ambiguous_multi_otp=is_ambiguous))
    return result


def _format_grouped(code: str, style: int) -> str:
    if len(code) == 6:
        if style == 0:
            return f"{code[:3]}-{code[3:]}"
        if style == 1:
            return f"{code[:3]} {code[3:]}"
        if style == 2:
            return f"{code[:2]} {code[2:4]} {code[4:]}"
        return " ".join(code)
    if len(code) == 8:
        if style == 0:
            return f"{code[:4]}-{code[4:]}"
        if style == 1:
            return f"{code[:4]} {code[4:]}"
        return f"{code[:2]} {code[2:4]} {code[4:6]} {code[6:]}"
    return code


def make_synthetic_training_augmentations(
    train_families: dict[str, list[str]], seed: int = 202612
) -> list[Message]:
    """Deterministically generate grouped-code, colon-clause, sender-prefix, URL, and alternative
    training variants STRICTLY from the training splits (never validation/test/audit/challenge/holdout)."""
    rng = random.Random(seed)
    augmented: list[Message] = []

    zh_colon_headers = ("取件提醒：", "订单通知：", "快递通知：", "账单提醒：", "系统消息：")
    en_colon_headers = ("Delivery alert: ", "Order update: ", "Parcel notice: ", "Account alert: ")
    sender_prefixes = ("95555\n\n", "10086\n\n", "10690\n\n", "95533\n\n", "22000\n\n")

    all_templates = [t for templates in train_families.values() for t in templates]

    for template in all_templates:
        fields = [name for _, name, _, _ in string.Formatter().parse(template) if name]
        if "first" in fields and "second" in fields:
            continue
        code_fields = {name for name in fields if name.startswith("code")}
        is_positive = len(code_fields) == 1
        has_chinese = any("\u4e00" <= ch <= "\u9fff" for ch in template)

        def sample_replacements() -> dict[str, str]:
            digits = [f"{code:06d}" for code in rng.sample(range(1_000_000), 5)]
            r = dict(zip(("code", "id", "parcel", "first", "second"), digits))
            r.update(
                code4=f"{rng.randrange(10_000):04d}",
                code8=f"{rng.randrange(100_000_000):08d}",
                amount=str(rng.randrange(1000, 10_000)),
                decimal=f"{rng.randrange(10, 50_000)}.{rng.randrange(100):02d}",
                year=str(rng.randrange(2022, 2030)),
                phone=f"130{rng.randrange(100_000_000):08d}",
            )
            return r

        # 1. Grouped-code variants (for BOTH positives and negatives so isGrouped doesn't leak label!)
        for style in range(3):
            repl = sample_replacements()
            if is_positive:
                cf = next(iter(code_fields))
                if cf in ("code", "code8"):
                    expected = repl[cf]
                    repl[cf] = _format_grouped(expected, style)
                    text = template.format_map(repl)
                    norm = normalize_otp_text(text)
                    if expected in [c.compact for c in find_candidates_utf8(norm)]:
                        augmented.append(Message(text, expected))
            else:
                target_field = "parcel" if "parcel" in fields else ("id" if "id" in fields else None)
                if target_field is not None:
                    repl[target_field] = _format_grouped(repl[target_field], style)
                    augmented.append(Message(template.format_map(repl), None))

        # 2. Colon-clause variants (prepend non-OTP colon header to training templates)
        if is_positive:
            repl = sample_replacements()
            cf = next(iter(code_fields))
            expected = repl[cf]
            header = rng.choice(zh_colon_headers if has_chinese else en_colon_headers)
            # Only attach colon header when candidate has a clear left label or bracketed label
            # (or direct clause content) so the template stays realistic and unambiguous.
            body = template.format_map(repl)
            text = header + body
            norm = normalize_otp_text(text)
            if expected in [c.compact for c in find_candidates_utf8(norm)]:
                augmented.append(Message(text, expected))
        else:
            repl = sample_replacements()
            header = rng.choice(zh_colon_headers if has_chinese else en_colon_headers)
            augmented.append(Message(header + template.format_map(repl), None))

        # 3. Sender-prefix variants (e.g. "95555\n\n...") for both positives and negatives
        for _ in range(2):
            repl = sample_replacements()
            prefix = rng.choice(sender_prefixes)
            expected = repl[next(iter(code_fields))] if is_positive else None
            text = prefix + template.format_map(repl)
            norm = normalize_otp_text(text)
            if expected is None or expected in [c.compact for c in find_candidates_utf8(norm)]:
                augmented.append(Message(text, expected))

    # 4. Deterministic URL, destination & completed-event negative examples
    synthetic_neg_patterns = (
        "https://example.org/reset?code={id}",
        "http://auth.example.com/login?otp={id}",
        "https://verify.example.net/confirm?pin={id}",
        "点击链接完成登录验证：https://example.org/auth?code={id}",
        "Verify your account at https://example.com/verify?code={id} within 5 minutes.",
        "Reset password link: https://example.org/r/{id}",
        "短信请发至 {id} 完成查询。",
        "请将内容发送到 {id} 进行确认。",
        "请勿转发验证信息至 {id}。",
        "Do not forward this message to {id}.",
        "Text HELP to {id} for account support.",
        "Account update completed. Enter {id} to view details.",
        "Password reset succeeded. Input {id} on the next page.",
        "Signed in successfully. Type {id} to continue.",
        "Login completed. Use {id} to check your receipt.",
        "变更已完成。请填写 {id} 查看记录。",
        "账号已更新，请在页面输入 {id} 查询进度。",
        "已完成绑定，请输入 {id} 查看详情。",
    )
    for pat in synthetic_neg_patterns:
        for _ in range(4):
            code = f"{rng.randrange(1_000_000):06d}"
            augmented.append(Message(pat.format(id=code), None))

    return augmented


# ---- Pure-Python Histogram Newton GBDT ----

@dataclass
class TreeNode:
    feature: int       # -1 for leaf
    threshold: float   # float32 split threshold (0.0 for leaf)
    left: int          # node index (-1 for leaf)
    right: int         # node index (-1 for leaf)
    leaf_value: float  # float32 leaf contribution (0.0 for internal)


class PureGBDT:
    def __init__(
        self,
        n_trees: int = 48,
        max_depth: int = 4,
        learning_rate: float = 0.12,
        reg_lambda: float = 2.0,
        min_child_hessian: float = 1.0,
        min_split_gain: float = 0.05,
        neg_weight: float = 1.0,
        col_subsample: float = 1.0,
        seed: int = 42,
    ):
        self.n_trees = n_trees
        self.max_depth = max_depth
        self.learning_rate = learning_rate
        self.reg_lambda = reg_lambda
        self.min_child_hessian = min_child_hessian
        self.min_split_gain = min_split_gain
        self.neg_weight = neg_weight
        self.col_subsample = col_subsample
        self.seed = seed

        self.base_score: float = f32(0.0)
        self.trees: list[list[TreeNode]] = []

    @staticmethod
    def _sigmoid(x: float) -> float:
        if x >= 0.0:
            z = math.exp(-x)
            return 1.0 / (1.0 + z)
        z = math.exp(x)
        return z / (1.0 + z)

    def fit(self, X: list[list[float]], y: list[int]) -> None:
        n_samples = len(X)
        n_features = len(X[0])
        rng = random.Random(self.seed)

        # Sample weights (optional higher penalty on negatives for zero-FA precision)
        weights = [1.0 if yi == 1 else self.neg_weight for yi in y]
        pos_w = sum(w for w, yi in zip(weights, y) if yi == 1)
        tot_w = sum(weights)
        p0 = min(max(pos_w / max(tot_w, 1e-9), 1e-5), 1.0 - 1e-5)
        self.base_score = f32(math.log(p0 / (1.0 - p0)))

        # Pre-bin each feature into sorted unique float32 thresholds (<= 64 bins per feature)
        bins_per_feat: list[list[float]] = []
        binned_X: list[list[int]] = [[0] * n_samples for _ in range(n_features)]
        for f in range(n_features):
            col = [X[i][f] for i in range(n_samples)]
            uniq = sorted(set(col))
            if len(uniq) <= 64:
                thresholds = [f32(0.5 * (uniq[k] + uniq[k + 1])) for k in range(len(uniq) - 1)]
            else:
                # 48 quantile thresholds
                s_col = sorted(col)
                raw_t = []
                for q in range(1, 49):
                    pos = int(q * n_samples / 49)
                    raw_t.append(f32(s_col[min(pos, n_samples - 1)]))
                thresholds = sorted(set(raw_t))
            bins_per_feat.append(thresholds)
            # Map each sample to bin index using bisect
            b_col = binned_X[f]
            if not thresholds:
                continue
            for i in range(n_samples):
                v = col[i]
                lo = 0
                hi = len(thresholds)
                while lo < hi:
                    mid = (lo + hi) >> 1
                    if v <= thresholds[mid]:
                        hi = mid
                    else:
                        lo = mid + 1
                b_col[i] = lo

        preds = [float(self.base_score)] * n_samples
        all_indices = list(range(n_samples))
        all_feats = list(range(n_features))
        self.trees = []

        for _ in range(self.n_trees):
            grads = [0.0] * n_samples
            hess = [0.0] * n_samples
            for i in range(n_samples):
                p = self._sigmoid(preds[i])
                w = weights[i]
                grads[i] = w * (p - y[i])
                hess[i] = max(w * p * (1.0 - p), 1e-6)

            if self.col_subsample < 1.0:
                k = max(1, int(n_features * self.col_subsample))
                feat_subset = sorted(rng.sample(all_feats, k))
            else:
                feat_subset = all_feats

            nodes: list[TreeNode] = []
            self._build_node(
                nodes=nodes,
                indices=all_indices,
                depth=0,
                X=X,
                binned_X=binned_X,
                bins_per_feat=bins_per_feat,
                grads=grads,
                hess=hess,
                feat_subset=feat_subset,
            )
            self.trees.append(nodes)

            # Update predictions with exact float32 leaf values
            for i in range(n_samples):
                leaf_val = self._eval_tree(nodes, X[i])
                preds[i] = f32(preds[i] + leaf_val)

    def _build_node(
        self,
        nodes: list[TreeNode],
        indices: list[int],
        depth: int,
        X: list[list[float]],
        binned_X: list[list[int]],
        bins_per_feat: list[list[float]],
        grads: list[float],
        hess: list[float],
        feat_subset: list[int],
    ) -> int:
        node_idx = len(nodes)
        G_total = 0.0
        H_total = 0.0
        for i in indices:
            G_total += grads[i]
            H_total += hess[i]

        leaf_val = f32(-self.learning_rate * G_total / (H_total + self.reg_lambda))

        if depth >= self.max_depth or len(indices) < 4 or H_total < 2.0 * self.min_child_hessian:
            nodes.append(TreeNode(-1, f32(0.0), -1, -1, leaf_val))
            return node_idx

        parent_score = (G_total * G_total) / (H_total + self.reg_lambda)
        best_gain = self.min_split_gain
        best_feat = -1
        best_thresh = f32(0.0)
        reg_l = self.reg_lambda
        min_ch = self.min_child_hessian

        for f in feat_subset:
            thresholds = bins_per_feat[f]
            n_t = len(thresholds)
            if n_t == 0:
                continue
            n_bins = n_t + 1
            bin_g = [0.0] * n_bins
            bin_h = [0.0] * n_bins
            b_col = binned_X[f]
            for i in indices:
                b = b_col[i]
                bin_g[b] += grads[i]
                bin_h[b] += hess[i]

            G_L = 0.0
            H_L = 0.0
            for b in range(n_t):
                G_L += bin_g[b]
                H_L += bin_h[b]
                if H_L < min_ch:
                    continue
                H_R = H_total - H_L
                if H_R < min_ch:
                    break
                G_R = G_total - G_L
                gain = 0.5 * (
                    (G_L * G_L) / (H_L + reg_l)
                    + (G_R * G_R) / (H_R + reg_l)
                    - parent_score
                )
                if gain > best_gain:
                    best_gain = gain
                    best_feat = f
                    best_thresh = thresholds[b]

        if best_feat == -1:
            nodes.append(TreeNode(-1, f32(0.0), -1, -1, leaf_val))
            return node_idx

        left_indices = [i for i in indices if X[i][best_feat] <= best_thresh]
        right_indices = [i for i in indices if X[i][best_feat] > best_thresh]
        if not left_indices or not right_indices:
            nodes.append(TreeNode(-1, f32(0.0), -1, -1, leaf_val))
            return node_idx

        # Reserve slot for internal node
        nodes.append(TreeNode(best_feat, best_thresh, -1, -1, f32(0.0)))
        left_idx = self._build_node(
            nodes, left_indices, depth + 1, X, binned_X, bins_per_feat, grads, hess, feat_subset
        )
        right_idx = self._build_node(
            nodes, right_indices, depth + 1, X, binned_X, bins_per_feat, grads, hess, feat_subset
        )
        nodes[node_idx] = TreeNode(best_feat, best_thresh, left_idx, right_idx, f32(0.0))
        return node_idx

    @staticmethod
    def _eval_tree(nodes: list[TreeNode], feats: Sequence[float]) -> float:
        idx = 0
        while True:
            node = nodes[idx]
            if node.feature < 0:
                return node.leaf_value
            if feats[node.feature] <= node.threshold:
                idx = node.left
            else:
                idx = node.right

    def probability(self, feats: Sequence[float]) -> float:
        logit = self.base_score
        for tree in self.trees:
            logit = f32(logit + self._eval_tree(tree, feats))
        # Exact mirror of Swift Float(1.0) / (Float(1.0) + exp(-logit))
        if logit >= 0.0:
            e = f32(math.exp(-logit))
            return f32(f32(1.0) / f32(f32(1.0) + e))
        e = f32(math.exp(logit))
        return f32(e / f32(f32(1.0) + e))

    def total_nodes(self) -> int:
        return sum(len(t) for t in self.trees)


# ---- Evaluation & Threshold Calibration ----

@dataclass
class ScoredMessage:
    message: Message
    ranked: list[tuple[str, float, bool]]  # (compact_code, max_prob, is_alternative_any)


def score_messages(
    messages: Sequence[Message], model: PureGBDT, scanner
) -> list[ScoredMessage]:
    results: list[ScoredMessage] = []
    for msg in messages:
        normalized = normalize_otp_text(msg.text)
        candidates = find_candidates_utf8(normalized)
        if not candidates:
            results.append(ScoredMessage(msg, []))
            continue
        utf8_bytes = normalized.encode("utf-8")
        hits = _adapt_hits(scanner(normalized))
        feat_rows = extract_features_for_message(utf8_bytes, candidates, hits)
        best_by_code: dict[str, tuple[float, bool]] = {}
        for cand, feats in zip(candidates, feat_rows):
            # Hard reference guards mirroring OTPParser (URL-embedded or immediate send destination)
            if feats[33] > 0.5 or feats[21] >= 0.75:
                prob = f32(0.0)
            else:
                prob = model.probability(feats)
            is_alt = feats[32] > 0.5
            prev = best_by_code.get(cand.compact)
            if prev is None:
                best_by_code[cand.compact] = (prob, is_alt)
            else:
                best_by_code[cand.compact] = (max(prev[0], prob), prev[1] or is_alt)
        ranked = sorted(
            [(code, prob, is_alt) for code, (prob, is_alt) in best_by_code.items()],
            key=lambda item: item[1],
            reverse=True,
        )
        results.append(ScoredMessage(msg, ranked))
    return results


def decide(
    ranked: list[tuple[str, float, bool]],
    accept_threshold: float,
    min_margin: float,
    gray_zone_floor: float,
) -> tuple[str, str | None, float]:
    """Mirror of OTPCandidateScorer.evaluate decision logic.
    Returns (kind, code, confidence) where kind in {'accept', 'grayZone', 'reject'}."""
    if not ranked:
        return ("reject", None, 0.0)
    best_code, best_prob, best_alt = ranked[0]
    second_prob = ranked[1][1] if len(ranked) > 1 else 0.0
    margin = f32(best_prob - second_prob)

    if best_alt:
        return ("reject", None, 0.0)

    if best_prob >= accept_threshold:
        if len(ranked) == 1 or margin >= min_margin:
            return ("accept", best_code, best_prob)
        # Competing strong candidates: never accept; reject if second is also high
        if second_prob >= accept_threshold:
            return ("reject", None, 0.0)
        return ("grayZone", best_code, best_prob)

    if best_prob >= gray_zone_floor:
        if len(ranked) > 1 and margin < f32(min_margin * 0.5):
            return ("grayZone", None, best_prob)
        return ("grayZone", best_code, best_prob)

    return ("reject", None, 0.0)


def evaluate_scored(
    scored: Sequence[ScoredMessage],
    accept_threshold: float,
    min_margin: float,
    gray_zone_floor: float,
) -> dict[str, int]:
    counts = Counter(
        correct=0,
        false_accepts=0,
        missed=0,
        positives=0,
        negatives=0,
        gray_pos=0,
        gray_neg=0,
        gray_pos_top1_hit=0,
    )
    for item in scored:
        expected = item.message.expected
        kind, chosen, _ = decide(item.ranked, accept_threshold, min_margin, gray_zone_floor)
        if expected is None:
            counts["negatives"] += 1
            if kind == "accept":
                counts["false_accepts"] += 1
            elif kind == "grayZone":
                counts["gray_neg"] += 1
        else:
            counts["positives"] += 1
            if kind == "accept":
                if chosen == expected:
                    counts["correct"] += 1
                else:
                    counts["false_accepts"] += 1
                    counts["missed"] += 1
            else:
                counts["missed"] += 1
                if kind == "grayZone":
                    counts["gray_pos"] += 1
                    if chosen == expected:
                        counts["gray_pos_top1_hit"] += 1
    return dict(counts)


def calibrate_thresholds(
    val_scored: Sequence[ScoredMessage],
) -> tuple[float, float, float]:
    """Calibrate (acceptThreshold, minMargin, grayZoneFloor) on validation + formatValidation.
    Strict #1 priority: ZERO false accepts."""
    best_key = None
    best_pair = (f32(0.80), f32(0.25))

    # Search accept_threshold in [0.55..0.95] step 0.02, min_margin in [0.15..0.30] step 0.05
    for t_int in range(55, 96, 2):
        t = f32(t_int / 100.0)
        for m_int in range(15, 31, 5):
            m = f32(m_int / 100.0)
            metrics = evaluate_scored(val_scored, t, m, f32(0.25))
            # Priority: 0 false accepts -> max recall -> safer threshold & margin
            key = (-metrics["false_accepts"], metrics["correct"], t, m)
            if best_key is None or key > best_key:
                best_key = key
                best_pair = (t, m)

    accept_t, min_margin = best_pair

    # Calibrate grayZoneFloor:
    # Keep clear negatives strictly below grayZoneFloor (no wasted Apple Intelligence calls),
    # while leaving a useful grayZone band [grayZoneFloor, acceptThreshold) for novel/borderline SMS.
    base_metrics = evaluate_scored(val_scored, accept_t, min_margin, f32(0.25))
    max_non_ambig_neg = max(
        (
            item.ranked[0][1]
            for item in val_scored
            if item.message.expected is None
            and not item.message.is_ambiguous_multi_otp
            and item.ranked
        ),
        default=0.0,
    )
    if base_metrics["missed"] > 0:
        best_gz_key = None
        best_gz = f32(0.25)
        for g_int in range(20, int(accept_t * 100) - 5, 5):
            g = f32(g_int / 100.0)
            metrics = evaluate_scored(val_scored, accept_t, min_margin, g)
            score = metrics["gray_pos_top1_hit"] * 3 - metrics["gray_neg"] * 2
            gz_key = (score, -metrics["gray_neg"], g)
            if best_gz_key is None or gz_key > best_gz_key:
                best_gz_key = gz_key
                best_gz = g
    else:
        # 100% of validation positives are already accepted; place grayZoneFloor comfortably
        # above the highest non-ambiguous negative score (+0.15 margin, floor 0.25).
        raw_gz = max(0.25, math.ceil((max_non_ambig_neg + 0.15) * 20.0) / 20.0)
        best_gz = f32(min(raw_gz, max(0.20, float(accept_t) - 0.15)))

    return accept_t, min_margin, best_gz


# ---- Swift Code Generation ----

def _format_swift_array(values: Sequence[str], per_line: int = 16, indent: str = "        ") -> str:
    lines = []
    for i in range(0, len(values), per_line):
        lines.append(indent + ", ".join(values[i : i + per_line]))
    return ",\n".join(lines)


def emit_swift_model(
    model: PureGBDT,
    accept_threshold: float,
    min_margin: float,
    gray_zone_floor: float,
    output_path: Path,
) -> None:
    tree_roots: list[int] = []
    split_feature: list[int] = []
    split_threshold: list[float] = []
    left_child: list[int] = []
    right_child: list[int] = []
    leaf_value: list[float] = []

    offset = 0
    for tree in model.trees:
        tree_roots.append(offset)
        for node in tree:
            split_feature.append(node.feature)
            split_threshold.append(node.threshold)
            left_child.append(offset + node.left if node.left >= 0 else -1)
            right_child.append(offset + node.right if node.right >= 0 else -1)
            leaf_value.append(node.leaf_value)
        offset += len(tree)

    total_nodes = offset
    if total_nodes > 32767:
        raise ValueError(f"Too many tree nodes ({total_nodes}) for Int16 indices")

    swift_source = f"""// Generated by Training/train_gbdt.py. Do not edit by hand.
// Model: {len(model.trees)} trees, maxDepth={model.max_depth}, totalNodes={total_nodes}, features={FEATURE_COUNT}

import Foundation

enum OTPGBDTModel: Sendable {{
    static let featureCount: Int = {FEATURE_COUNT}
    static let treeCount: Int = {len(model.trees)}

    static let baseScore: Float = {fmt_f32(model.base_score)}
    static let acceptThreshold: Float = {fmt_f32(accept_threshold)}
    static let minMargin: Float = {fmt_f32(min_margin)}
    static let grayZoneFloor: Float = {fmt_f32(gray_zone_floor)}

    static let treeRoots: [Int16] = [
{_format_swift_array([str(x) for x in tree_roots], per_line=16)}
    ]

    static let splitFeature: [Int8] = [
{_format_swift_array([str(x) for x in split_feature], per_line=20)}
    ]

    static let splitThreshold: [Float] = [
{_format_swift_array([fmt_f32(x) for x in split_threshold], per_line=10)}
    ]

    static let leftChild: [Int16] = [
{_format_swift_array([str(x) for x in left_child], per_line=20)}
    ]

    static let rightChild: [Int16] = [
{_format_swift_array([str(x) for x in right_child], per_line=20)}
    ]

    static let leafValue: [Float] = [
{_format_swift_array([fmt_f32(x) for x in leaf_value], per_line=10)}
    ]

    static func probability(_ features: [Float]) -> Float {{
        features.withUnsafeBufferPointer {{ probability($0) }}
    }}

    static func probability(_ features: UnsafeBufferPointer<Float>) -> Float {{
        precondition(features.count >= featureCount)
        var logit: Float = baseScore
        treeRoots.withUnsafeBufferPointer {{ roots in
            splitFeature.withUnsafeBufferPointer {{ feats in
                splitThreshold.withUnsafeBufferPointer {{ thresh in
                    leftChild.withUnsafeBufferPointer {{ lefts in
                        rightChild.withUnsafeBufferPointer {{ rights in
                            leafValue.withUnsafeBufferPointer {{ leaves in
                                for t in 0..<roots.count {{
                                    var idx = Int(roots[t])
                                    while true {{
                                        let f = Int(feats[idx])
                                        if f < 0 {{
                                            logit += leaves[idx]
                                            break
                                        }}
                                        if features[f] <= thresh[idx] {{
                                            idx = Int(lefts[idx])
                                        }} else {{
                                            idx = Int(rights[idx])
                                        }}
                                    }}
                                }}
                            }}
                        }}
                    }}
                }}
            }}
        }}
        if logit >= 0.0 {{
            let e = exp(-logit)
            return 1.0 / (1.0 + e)
        }} else {{
            let e = exp(logit)
            return e / (1.0 + e)
        }}
    }}
}}
"""
    output_path.write_text(swift_source, encoding="utf-8")


def build_training_examples(
    messages: Sequence[Message], scanner
) -> tuple[list[list[float]], list[int]]:
    X: list[list[float]] = []
    y: list[int] = []
    for msg in messages:
        if msg.is_ambiguous_multi_otp:
            # Dual-OTP messages have two valid OTP candidates; they are rejected at the
            # message level via minMargin, not by labeling genuine OTP labels as y=0.
            continue
        normalized = normalize_otp_text(msg.text)
        candidates = find_candidates_utf8(normalized)
        if not candidates:
            continue
        utf8_bytes = normalized.encode("utf-8")
        hits = _adapt_hits(scanner(normalized))
        feat_rows = extract_features_for_message(utf8_bytes, candidates, hits)
        for cand, feats in zip(candidates, feat_rows):
            X.append(feats)
            y.append(1 if (msg.expected is not None and cand.compact == msg.expected) else 0)
    return X, y


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=DEFAULT_SWIFT_OUT)
    parser.add_argument("--trees", type=int, default=48)
    parser.add_argument("--depth", type=int, default=4)
    parser.add_argument("--lr", type=float, default=0.12)
    parser.add_argument("--reg-lambda", type=float, default=2.0)
    parser.add_argument("--neg-weight", type=float, default=1.5)
    parser.add_argument("--dump-errors", action="store_true")
    args = parser.parse_args()

    t0 = time.perf_counter()
    scanner = _load_scanner()
    splits = load_templates()

    generation = {
        "seed": (1103, 8),
        "train": (2207, 8),
        "refine": (5519, 8),
        "validation": (3301, 4),
        "test": (4409, 4),
        "audit": (6607, 4),
        "challenge": (7703, 4),
        "formatTrain": (8803, 8),
        "formatValidation": (9901, 4),
        "formatHoldout": (11003, 4),
    }
    data = {split: make_messages(splits[split], *settings) for split, settings in generation.items()}

    # Combine ONLY training splits for synthetic augmentations (zero holdout leakage!)
    train_families: dict[str, list[str]] = {}
    for split_name in ("seed", "train", "refine", "formatTrain"):
        train_families.update(splits[split_name])
    aug_messages = make_synthetic_training_augmentations(train_families, seed=202612)

    train_messages = (
        data["seed"] + data["train"] + data["refine"] + data["formatTrain"] + aug_messages
    )

    print("Templates by split:", {k: sum(len(v) for v in f.values()) for k, f in splits.items()})
    print(
        f"Training messages: {len(train_messages)} "
        f"(base={len(train_messages) - len(aug_messages)}, synthetic_aug={len(aug_messages)})"
    )

    X_train, y_train = build_training_examples(train_messages, scanner)
    pos_count = sum(y_train)
    print(
        f"Training candidate examples: {len(X_train)} "
        f"(pos={pos_count}, neg={len(X_train) - pos_count}, features={FEATURE_COUNT})"
    )

    model = PureGBDT(
        n_trees=args.trees,
        max_depth=args.depth,
        learning_rate=args.lr,
        reg_lambda=args.reg_lambda,
        min_child_hessian=1.0,
        min_split_gain=0.05,
        neg_weight=args.neg_weight,
        seed=42,
    )
    model.fit(X_train, y_train)
    train_sec = time.perf_counter() - t0
    print(
        f"Trained GBDT in {train_sec:.2f}s: trees={len(model.trees)}, "
        f"totalNodes={model.total_nodes()}, baseScore={model.base_score:.4f}"
    )

    val_scored = score_messages(data["validation"], model, scanner)
    fval_scored = score_messages(data["formatValidation"], model, scanner)
    accept_t, min_margin, gz_floor = calibrate_thresholds(val_scored + fval_scored)
    print(
        f"Calibrated on validation+formatValidation: "
        f"acceptThreshold={accept_t:.2f}, minMargin={min_margin:.2f}, grayZoneFloor={gz_floor:.2f}"
    )

    eval_splits = (
        ("validation", val_scored),
        ("formatValidation", fval_scored),
        ("test", score_messages(data["test"], model, scanner)),
        ("audit", score_messages(data["audit"], model, scanner)),
        ("challenge", score_messages(data["challenge"], model, scanner)),
        ("formatHoldout", score_messages(data["formatHoldout"], model, scanner)),
    )

    total_holdout_fa = 0
    total_holdout_correct = 0
    total_holdout_pos = 0
    for split_name, scored in eval_splits:
        m = evaluate_scored(scored, accept_t, min_margin, gz_floor)
        recall = (100.0 * m["correct"] / m["positives"]) if m["positives"] else 0.0
        gz_recall = (
            100.0 * (m["correct"] + m["gray_pos_top1_hit"]) / m["positives"]
            if m["positives"]
            else 0.0
        )
        print(
            f"  {split_name:16s}: FA={m['false_accepts']:2d}, "
            f"accept={m['correct']:3d}/{m['positives']:3d} ({recall:5.1f}%), "
            f"missed={m['missed']:2d}, "
            f"grayPos={m['gray_pos']:2d} (top1={m['gray_pos_top1_hit']:2d}, accept+gz={gz_recall:5.1f}%), "
            f"grayNeg={m['gray_neg']:2d}/{m['negatives']:3d}"
        )
        if split_name in ("test", "audit", "challenge", "formatHoldout"):
            total_holdout_fa += m["false_accepts"]
            total_holdout_correct += m["correct"]
            total_holdout_pos += m["positives"]

        if args.dump_errors:
            for item in scored:
                kind, chosen, conf = decide(item.ranked, accept_t, min_margin, gz_floor)
                exp = item.message.expected
                if exp is None and kind == "accept":
                    print(f"    [FA-NEG] {split_name}: chosen={chosen} ({conf:.3f}) text={item.message.text!r}")
                elif exp is not None and (kind != "accept" or chosen != exp):
                    tag = "FA-WRONG" if (kind == "accept" and chosen != exp) else f"MISS({kind})"
                    top = item.ranked[:2]
                    print(f"    [{tag}] {split_name}: exp={exp} top={top} text={item.message.text!r}")

    holdout_recall = (100.0 * total_holdout_correct / total_holdout_pos) if total_holdout_pos else 0.0
    print(
        f"Holdout summary (test+audit+challenge+formatHoldout): "
        f"FA={total_holdout_fa}, accept={total_holdout_correct}/{total_holdout_pos} ({holdout_recall:.1f}%)"
    )

    emit_swift_model(model, accept_t, min_margin, gz_floor, args.output)
    print(f"Emitted Swift GBDT model to {args.output} ({args.output.stat().st_size} bytes).")


if __name__ == "__main__":
    main()
