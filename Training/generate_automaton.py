#!/usr/bin/env python3
"""Build the UTF-8 Aho-Corasick lexicon automaton and emit CodeDrop/OTPLexiconAutomaton.swift.

Also exposes `scan_lexicon(text)` and `script_mask(text)` with exact byte-offset,
ASCII lowercase folding, and ASCII word-boundary parity with the generated Swift code.
"""

from __future__ import annotations

import argparse
from collections import deque
from dataclasses import dataclass
import json
from pathlib import Path
from typing import Dict, List, NamedTuple, Sequence, Tuple

HERE = Path(__file__).resolve().parent
DEFAULT_LEXICON = HERE / "lexicon.json"
DEFAULT_OUTPUT = HERE.parent / "CodeDrop" / "OTPLexiconAutomaton.swift"

CATEGORIES: Tuple[str, ...] = (
    "strongLabel",
    "shortLabel",
    "authPurpose",
    "inputAction",
    "expiry",
    "secrecy",
    "refBefore",
    "refAfter",
    "otherPurpose",
    "destination",
    "passiveStatus",
    "distraction",
)
CATEGORY_TO_ID: Dict[str, int] = {name: idx for idx, name in enumerate(CATEGORIES)}

SCRIPT_ASCII_LETTER = 1 << 0
SCRIPT_LATIN_EXTENDED = 1 << 1
SCRIPT_HAN = 1 << 2
SCRIPT_KANA = 1 << 3
SCRIPT_HANGUL = 1 << 4
SCRIPT_CYRILLIC = 1 << 5
SCRIPT_OTHER_SCRIPT = 1 << 6

EMPTY_CHECK = 0xFFFF


class LexiconHit(NamedTuple):
    category: str
    category_id: int
    start_utf8: int
    end_utf8: int


@dataclass(frozen=True)
class CompiledAutomaton:
    num_states: int
    row_base: Tuple[int, ...]
    slot_check: Tuple[int, ...]
    slot_next: Tuple[int, ...]
    fail: Tuple[int, ...]
    out_start: Tuple[int, ...]
    out_meta: Tuple[int, ...]
    out_len: Tuple[int, ...]
    pattern_count: int
    expanded_count: int

    def scan(self, text: str) -> List[LexiconHit]:
        raw = text.encode("utf-8")
        count = len(raw)
        if count == 0:
            return []

        row_base = self.row_base
        slot_check = self.slot_check
        slot_next = self.slot_next
        fail = self.fail
        out_start = self.out_start
        out_meta = self.out_meta
        out_len = self.out_len

        hits: List[LexiconHit] = []
        state = 0
        for i in range(count):
            b = raw[i]
            if 65 <= b <= 90:
                b += 32

            while True:
                idx = row_base[state] + b
                if slot_check[idx] == state:
                    state = slot_next[idx]
                    break
                if state == 0:
                    break
                state = fail[state]

            o_start = out_start[state]
            o_end = out_start[state + 1]
            if o_start < o_end:
                end = i + 1
                for o in range(o_start, o_end):
                    meta = out_meta[o]
                    plen = out_len[o]
                    start = end - plen
                    if meta & 0x80:
                        if start > 0:
                            prev = raw[start - 1]
                            if _is_ascii_letter(prev) or (
                                _is_ascii_digit(raw[start]) and _is_ascii_digit(prev)
                            ):
                                continue
                        if end < count:
                            nxt = raw[end]
                            if _is_ascii_letter(nxt) or (
                                _is_ascii_digit(raw[end - 1]) and _is_ascii_digit(nxt)
                            ):
                                continue
                    cat_id = meta & 0x0F
                    hits.append(LexiconHit(CATEGORIES[cat_id], cat_id, start, end))
        return hits


def _is_ascii_letter(b: int) -> bool:
    return (65 <= b <= 90) or (97 <= b <= 122)


def _is_ascii_digit(b: int) -> bool:
    return 48 <= b <= 57


def _fold_ascii_bytes(data: bytes) -> bytes:
    return bytes((b + 32) if (65 <= b <= 90) else b for b in data)


def _expand_non_ascii_case_variants(pattern: str) -> List[str]:
    """Expand TitleCase and non-ASCII UPPERCASE variants for patterns containing
    cased non-ASCII letters (e.g. Cyrillic, Greek, accented Latin) while keeping
    ASCII bytes lowercase because the scanner folds ASCII A-Z -> a-z at runtime.
    """
    variants = [pattern]

    if pattern:
        c0 = pattern[0]
        if ord(c0) >= 128:
            u0 = c0.upper()
            if u0 != c0 and len(u0) == 1 and ord(u0) >= 128:
                title = u0 + pattern[1:]
                if title not in variants:
                    variants.append(title)

    upper_chars: List[str] = []
    changed = False
    for ch in pattern:
        if ord(ch) >= 128:
            uch = ch.upper()
            if uch != ch and len(uch) == 1 and ord(uch) >= 128:
                upper_chars.append(uch)
                changed = True
                continue
        upper_chars.append(ch)
    if changed:
        upper_variant = "".join(upper_chars)
        if upper_variant not in variants:
            variants.append(upper_variant)

    return variants


def load_lexicon(path: Path = DEFAULT_LEXICON) -> Dict[str, List[Dict[str, object]]]:
    data = json.loads(path.read_text(encoding="utf-8"))
    unknown = set(data.keys()) - set(CATEGORIES)
    if unknown:
        raise ValueError(f"Unknown categories in lexicon: {sorted(unknown)}")
    missing = set(CATEGORIES) - set(data.keys())
    if missing:
        raise ValueError(f"Missing categories in lexicon: {sorted(missing)}")
    return data


def build_automaton(lexicon_path: Path = DEFAULT_LEXICON, verify: bool = False) -> CompiledAutomaton:
    lexicon = load_lexicon(lexicon_path)

    # 1. Build trie.
    children: List[Dict[int, int]] = [{}]
    node_outputs: List[List[Tuple[int, int, int]]] = [[]]

    seen_raw: set[Tuple[int, str, bool]] = set()
    seen_expanded: set[Tuple[int, bytes, bool]] = set()
    pattern_count = 0
    expanded_count = 0

    for cat_name in CATEGORIES:
        cat_id = CATEGORY_TO_ID[cat_name]
        for entry in lexicon[cat_name]:
            pattern = str(entry["pattern"])
            wb = bool(entry["wordBoundary"])
            if not pattern:
                raise ValueError(f"Empty pattern in category {cat_name}")
            if pattern != pattern.lower():
                raise ValueError(f"Pattern must be lowercase in lexicon.json: {pattern!r}")
            raw_key = (cat_id, pattern, wb)
            if raw_key in seen_raw:
                continue
            seen_raw.add(raw_key)
            pattern_count += 1

            for variant in _expand_non_ascii_case_variants(pattern):
                folded = _fold_ascii_bytes(variant.encode("utf-8"))
                if len(folded) > 255:
                    raise ValueError(f"Pattern exceeds 255 UTF-8 bytes: {variant!r}")
                exp_key = (cat_id, folded, wb)
                if exp_key in seen_expanded:
                    continue
                seen_expanded.add(exp_key)
                expanded_count += 1

                state = 0
                for b in folded:
                    nxt = children[state].get(b)
                    if nxt is None:
                        nxt = len(children)
                        children[state][b] = nxt
                        children.append({})
                        node_outputs.append([])
                    state = nxt
                node_outputs[state].append((cat_id, len(folded), 1 if wb else 0))

    num_states = len(children)
    if num_states >= EMPTY_CHECK:
        raise ValueError(f"Automaton state count {num_states} exceeds UInt16 limit")

    # 2. Compute Aho-Corasick failure links and merge dictionary suffix outputs.
    fail = [0] * num_states
    queue: deque[int] = deque()
    for b, nxt in sorted(children[0].items()):
        fail[nxt] = 0
        queue.append(nxt)

    while queue:
        u = queue.popleft()
        for b, v in sorted(children[u].items()):
            f = fail[u]
            while f != 0 and b not in children[f]:
                f = fail[f]
            fail[v] = children[f].get(b, 0)
            if node_outputs[fail[v]]:
                merged = set(node_outputs[v])
                merged.update(node_outputs[fail[v]])
                node_outputs[v] = list(merged)
            queue.append(v)

    # Sort every state's output list deterministically.
    out_start: List[int] = [0]
    out_meta: List[int] = []
    out_len: List[int] = []
    for s in range(num_states):
        outs = sorted(set(node_outputs[s]))
        for cat_id, plen, wb_flag in outs:
            out_meta.append((cat_id & 0x0F) | (0x80 if wb_flag else 0))
            out_len.append(plen)
        out_start.append(len(out_meta))

    if len(out_meta) >= 65535:
        raise ValueError(f"Output table length {len(out_meta)} exceeds UInt16 limit")

    # 3. Pack transitions via Row-Displacement with per-byte free cursors (O(N)).
    row_base = [0] * num_states
    slot_check: List[int] = [EMPTY_CHECK] * 256
    slot_next: List[int] = [0] * 256
    used = bytearray(256)

    def ensure_capacity(size: int) -> None:
        if size > len(used):
            grow = max(size, len(used) * 2) - len(used)
            slot_check.extend([EMPTY_CHECK] * grow)
            slot_next.extend([0] * grow)
            used.extend(b"\x00" * grow)

    # Place root state at base = 0.
    row_base[0] = 0
    for b, target in children[0].items():
        slot_check[b] = 0
        slot_next[b] = target
        used[b] = 1

    non_leaf = [s for s in range(1, num_states) if children[s]]
    non_leaf.sort(
        key=lambda s: (len(children[s]), max(children[s]) - min(children[s]), -s),
        reverse=True,
    )

    # min_base[b0] tracks the smallest base such that slot (base + b0) might be free.
    min_base = [0] * 256
    max_used_slot = max(children[0].keys(), default=0)

    for s in non_leaf:
        edges = sorted(children[s].items())
        bytes_list = [b for b, _ in edges]
        b0 = bytes_list[0]
        b_max = bytes_list[-1]

        base = min_base[b0]
        ensure_capacity(base + b_max + 1)
        while used[base + b0]:
            base += 1
            if base + b_max >= len(used):
                ensure_capacity(base + b_max + 1)
        min_base[b0] = base

        if len(bytes_list) > 1:
            while True:
                ensure_capacity(base + b_max + 1)
                ok = True
                for b in bytes_list:
                    if used[base + b]:
                        ok = False
                        break
                if ok:
                    break
                base += 1

        row_base[s] = base
        for b, target in edges:
            slot = base + b
            slot_check[slot] = s
            slot_next[slot] = target
            used[slot] = 1
            if slot > max_used_slot:
                max_used_slot = slot

        if base == min_base[b0]:
            min_base[b0] = base + 1

    # Leaf states share a 256-slot empty sentinel tail starting at table_size.
    table_size = max_used_slot + 1
    for s in range(1, num_states):
        if not children[s]:
            row_base[s] = table_size

    max_base = max(row_base)
    if max_base >= 65535:
        raise ValueError(f"Row-displacement base {max_base} exceeds UInt16 limit")

    final_slot_len = max_base + 256
    if len(slot_check) < final_slot_len:
        pad = final_slot_len - len(slot_check)
        slot_check.extend([EMPTY_CHECK] * pad)
        slot_next.extend([0] * pad)
    else:
        slot_check = slot_check[:final_slot_len]
        slot_next = slot_next[:final_slot_len]

    if verify:
        for s in range(num_states):
            base = row_base[s]
            ch = children[s]
            for b in range(256):
                idx = base + b
                if slot_check[idx] == s:
                    if b not in ch or slot_next[idx] != ch[b]:
                        raise AssertionError(f"Transition mismatch at state={s} byte={b}")
                else:
                    if b in ch:
                        raise AssertionError(f"Missing transition at state={s} byte={b}")

    return CompiledAutomaton(
        num_states=num_states,
        row_base=tuple(row_base),
        slot_check=tuple(slot_check),
        slot_next=tuple(slot_next),
        fail=tuple(fail),
        out_start=tuple(out_start),
        out_meta=tuple(out_meta),
        out_len=tuple(out_len),
        pattern_count=pattern_count,
        expanded_count=expanded_count,
    )


def script_mask(text: str) -> int:
    """Compute OTPScriptMask bitmask with exact parity to Swift OTPLexiconAutomaton.scriptMask(of:)."""
    mask = 0
    for ch in text:
        s = ord(ch)
        if s < 0x80:
            if (65 <= s <= 90) or (97 <= s <= 122):
                mask |= SCRIPT_ASCII_LETTER
            continue
        if (
            (0x4E00 <= s <= 0x9FFF)
            or (0x3400 <= s <= 0x4DBF)
            or (0xF900 <= s <= 0xFAFF)
            or (0x20000 <= s <= 0x2FA1F)
        ):
            mask |= SCRIPT_HAN
        elif (0x3040 <= s <= 0x30FF) or (0x31F0 <= s <= 0x31FF) or (0xFF66 <= s <= 0xFF9F):
            mask |= SCRIPT_KANA
        elif (
            (0xAC00 <= s <= 0xD7AF)
            or (0x1100 <= s <= 0x11FF)
            or (0x3130 <= s <= 0x318F)
            or (0xA960 <= s <= 0xA97F)
            or (0xD7B0 <= s <= 0xD7FF)
        ):
            mask |= SCRIPT_HANGUL
        elif (0x0400 <= s <= 0x052F) or (0x2DE0 <= s <= 0x2DFF) or (0xA640 <= s <= 0xA69F):
            mask |= SCRIPT_CYRILLIC
        elif (
            (0x00C0 <= s <= 0x00D6)
            or (0x00D8 <= s <= 0x00F6)
            or (0x00F8 <= s <= 0x02AF)
            or (0x0300 <= s <= 0x036F)
            or (0x1E00 <= s <= 0x1EFF)
            or (0x2C60 <= s <= 0x2C7F)
            or (0xA720 <= s <= 0xA7FF)
            or (0xAB30 <= s <= 0xAB6F)
        ):
            mask |= SCRIPT_LATIN_EXTENDED
        elif (0xFF21 <= s <= 0xFF3A) or (0xFF41 <= s <= 0xFF5A):
            mask |= SCRIPT_ASCII_LETTER
        elif (
            (0x0080 <= s <= 0x00BF)
            or s in (0x00D7, 0x00F7, 0x061C, 0xFEFF)
            or (0x2000 <= s <= 0x2BFF)
            or (0x3000 <= s <= 0x303F)
            or (0xFE00 <= s <= 0xFE6F)
            or (0xFF00 <= s <= 0xFF20)
            or (0xFF3B <= s <= 0xFF40)
            or (0xFF5B <= s <= 0xFF65)
            or (0xFFE0 <= s <= 0xFFEF)
            or (0x1F000 <= s <= 0x1FFFF)
            or (0xE0000 <= s <= 0xE01EF)
        ):
            continue
        else:
            mask |= SCRIPT_OTHER_SCRIPT
    return mask


_CACHED_AUTOMATON: CompiledAutomaton | None = None


def get_automaton(lexicon_path: Path = DEFAULT_LEXICON) -> CompiledAutomaton:
    global _CACHED_AUTOMATON
    if _CACHED_AUTOMATON is None or lexicon_path != DEFAULT_LEXICON:
        compiled = build_automaton(lexicon_path, verify=False)
        if lexicon_path == DEFAULT_LEXICON:
            _CACHED_AUTOMATON = compiled
        return compiled
    return _CACHED_AUTOMATON


def scan_lexicon(text: str) -> List[LexiconHit]:
    """Scan text using the exact compiled UTF-8 Aho-Corasick automaton."""
    return get_automaton().scan(text)


def _pack_u16_to_u64(values: Sequence[int]) -> List[int]:
    words: List[int] = []
    n = len(values)
    for i in range(0, n, 4):
        w = values[i]
        if i + 1 < n:
            w |= values[i + 1] << 16
        if i + 2 < n:
            w |= values[i + 2] << 32
        if i + 3 < n:
            w |= values[i + 3] << 48
        words.append(w)
    return words


def _pack_u8_to_u64(values: Sequence[int]) -> List[int]:
    words: List[int] = []
    n = len(values)
    for i in range(0, n, 8):
        w = 0
        limit = min(8, n - i)
        for j in range(limit):
            w |= values[i + j] << (j * 8)
        words.append(w)
    return words


def _format_swift_u64_array(name: str, values: Sequence[int], per_line: int = 8) -> str:
    lines = [f"    private static let {name}: [UInt64] = ["]
    for i in range(0, len(values), per_line):
        chunk = ", ".join(f"0x{v:016X}" for v in values[i : i + per_line])
        suffix = "," if i + per_line < len(values) else ""
        lines.append(f"        {chunk}{suffix}")
    lines.append("    ]")
    return "\n".join(lines)


def render_swift(automaton: CompiledAutomaton) -> str:
    row_base_u64 = _pack_u16_to_u64(automaton.row_base)
    slot_check_u64 = _pack_u16_to_u64(automaton.slot_check)
    slot_next_u64 = _pack_u16_to_u64(automaton.slot_next)
    fail_u64 = _pack_u16_to_u64(automaton.fail)
    out_start_u64 = _pack_u16_to_u64(automaton.out_start)
    out_meta_u64 = _pack_u8_to_u64(automaton.out_meta)
    out_len_u64 = _pack_u8_to_u64(automaton.out_len)

    parts = [
        "// Generated by Training/generate_automaton.py from Training/lexicon.json.",
        "// Do not edit by hand.",
        f"// Patterns: {automaton.pattern_count} ({automaton.expanded_count} UTF-8 entries), "
        f"States: {automaton.num_states}, Transition slots: {len(automaton.slot_check)}, "
        f"Outputs: {len(automaton.out_meta)}.",
        "",
        "enum OTPLexiconCategory: UInt8, CaseIterable, Sendable {",
        "    case strongLabel, shortLabel, authPurpose, inputAction, expiry, secrecy",
        "    case refBefore, refAfter, otherPurpose, destination, passiveStatus, distraction",
        "}",
        "",
        "struct OTPLexiconHit: Equatable, Hashable, Sendable {",
        "    let category: OTPLexiconCategory",
        "    let startUTF8: Int",
        "    let endUTF8: Int",
        "}",
        "",
        "struct OTPScriptMask: OptionSet, Sendable {",
        "    let rawValue: UInt8",
        "    static let asciiLetter   = OTPScriptMask(rawValue: 1 << 0)",
        "    static let latinExtended = OTPScriptMask(rawValue: 1 << 1)",
        "    static let han           = OTPScriptMask(rawValue: 1 << 2)",
        "    static let kana          = OTPScriptMask(rawValue: 1 << 3)",
        "    static let hangul        = OTPScriptMask(rawValue: 1 << 4)",
        "    static let cyrillic      = OTPScriptMask(rawValue: 1 << 5)",
        "    static let otherScript   = OTPScriptMask(rawValue: 1 << 6)",
        "}",
        "",
        "enum OTPLexiconAutomaton {",
        "    private struct Tables: Sendable {",
        "        let rowBase: [UInt16]",
        "        let slotCheck: [UInt16]",
        "        let slotNext: [UInt16]",
        "        let fail: [UInt16]",
        "        let outStart: [UInt16]",
        "        let outMeta: [UInt8]",
        "        let outLen: [UInt8]",
        "    }",
        "",
        "    private static let tables: Tables = Tables(",
        f"        rowBase: unpackUInt16(packedRowBase, count: {len(automaton.row_base)}),",
        f"        slotCheck: unpackUInt16(packedSlotCheck, count: {len(automaton.slot_check)}),",
        f"        slotNext: unpackUInt16(packedSlotNext, count: {len(automaton.slot_next)}),",
        f"        fail: unpackUInt16(packedFail, count: {len(automaton.fail)}),",
        f"        outStart: unpackUInt16(packedOutStart, count: {len(automaton.out_start)}),",
        f"        outMeta: unpackUInt8(packedOutMeta, count: {len(automaton.out_meta)}),",
        f"        outLen: unpackUInt8(packedOutLen, count: {len(automaton.out_len)})",
        "    )",
        "",
        "    static func scan(_ text: String) -> [OTPLexiconHit] {",
        "        if let hits = text.utf8.withContiguousStorageIfAvailable({ scanBuffer($0) }) {",
        "            return hits",
        "        }",
        "        return Array(text.utf8).withUnsafeBufferPointer { scanBuffer($0) }",
        "    }",
        "",
        "    static func scriptMask(of text: String) -> OTPScriptMask {",
        "        if let mask = text.utf8.withContiguousStorageIfAvailable({ scriptMaskBuffer($0) }) {",
        "            return mask",
        "        }",
        "        return Array(text.utf8).withUnsafeBufferPointer { scriptMaskBuffer($0) }",
        "    }",
        "",
        "    private static func unpackUInt16(_ packed: [UInt64], count: Int) -> [UInt16] {",
        "        var out = [UInt16](repeating: 0, count: count)",
        "        var idx = 0",
        "        for word in packed {",
        "            if idx < count { out[idx] = UInt16(truncatingIfNeeded: word); idx &+= 1 }",
        "            if idx < count { out[idx] = UInt16(truncatingIfNeeded: word &>> 16); idx &+= 1 }",
        "            if idx < count { out[idx] = UInt16(truncatingIfNeeded: word &>> 32); idx &+= 1 }",
        "            if idx < count { out[idx] = UInt16(truncatingIfNeeded: word &>> 48); idx &+= 1 }",
        "        }",
        "        return out",
        "    }",
        "",
        "    private static func unpackUInt8(_ packed: [UInt64], count: Int) -> [UInt8] {",
        "        var out = [UInt8](repeating: 0, count: count)",
        "        var idx = 0",
        "        for word in packed {",
        "            var shift = 0",
        "            while shift < 64 && idx < count {",
        "                out[idx] = UInt8(truncatingIfNeeded: word &>> shift)",
        "                idx &+= 1",
        "                shift &+= 8",
        "            }",
        "        }",
        "        return out",
        "    }",
        "",
        "    private static func scanBuffer(_ bytes: UnsafeBufferPointer<UInt8>) -> [OTPLexiconHit] {",
        "        guard let ptr = bytes.baseAddress, bytes.count > 0 else { return [] }",
        "        let count = bytes.count",
        "        let t = tables",
        "        var hits: [OTPLexiconHit] = []",
        "        hits.reserveCapacity(8)",
        "",
        "        t.rowBase.withUnsafeBufferPointer { baseBuf in",
        "            t.slotCheck.withUnsafeBufferPointer { checkBuf in",
        "                t.slotNext.withUnsafeBufferPointer { nextBuf in",
        "                    t.fail.withUnsafeBufferPointer { failBuf in",
        "                        t.outStart.withUnsafeBufferPointer { oStartBuf in",
        "                            t.outMeta.withUnsafeBufferPointer { oMetaBuf in",
        "                                t.outLen.withUnsafeBufferPointer { oLenBuf in",
        "                                    let basePtr = baseBuf.baseAddress!",
        "                                    let checkPtr = checkBuf.baseAddress!",
        "                                    let nextPtr = nextBuf.baseAddress!",
        "                                    let failPtr = failBuf.baseAddress!",
        "                                    let oStartPtr = oStartBuf.baseAddress!",
        "                                    let oMetaPtr = oMetaBuf.baseAddress!",
        "                                    let oLenPtr = oLenBuf.baseAddress!",
        "",
        "                                    var state = 0",
        "                                    var i = 0",
        "                                    while i < count {",
        "                                        var b = ptr[i]",
        "                                        if b >= 65 && b <= 90 { b &+= 32 }",
        "",
        "                                        while true {",
        "                                            let idx = Int(basePtr[state]) &+ Int(b)",
        "                                            if Int(checkPtr[idx]) == state {",
        "                                                state = Int(nextPtr[idx])",
        "                                                break",
        "                                            }",
        "                                            if state == 0 { break }",
        "                                            state = Int(failPtr[state])",
        "                                        }",
        "",
        "                                        let oStart = Int(oStartPtr[state])",
        "                                        let oEnd = Int(oStartPtr[state &+ 1])",
        "                                        if oStart < oEnd {",
        "                                            let end = i &+ 1",
        "                                            var o = oStart",
        "                                            while o < oEnd {",
        "                                                let meta = oMetaPtr[o]",
        "                                                let plen = Int(oLenPtr[o])",
        "                                                let start = end &- plen",
        "                                                if (meta & 0x80) != 0 {",
        "                                                    if start > 0 {",
        "                                                        let prev = ptr[start &- 1]",
        "                                                        if isASCIILetter(prev) || (isASCIIDigit(ptr[start]) && isASCIIDigit(prev)) {",
        "                                                            o &+= 1",
        "                                                            continue",
        "                                                        }",
        "                                                    }",
        "                                                    if end < count {",
        "                                                        let nxt = ptr[end]",
        "                                                        if isASCIILetter(nxt) || (isASCIIDigit(ptr[end &- 1]) && isASCIIDigit(nxt)) {",
        "                                                            o &+= 1",
        "                                                            continue",
        "                                                        }",
        "                                                    }",
        "                                                }",
        "                                                if let category = OTPLexiconCategory(rawValue: meta & 0x0F) {",
        "                                                    hits.append(OTPLexiconHit(category: category, startUTF8: start, endUTF8: end))",
        "                                                }",
        "                                                o &+= 1",
        "                                            }",
        "                                        }",
        "                                        i &+= 1",
        "                                    }",
        "                                }",
        "                            }",
        "                        }",
        "                    }",
        "                }",
        "            }",
        "        }",
        "        return hits",
        "    }",
        "",
        "    @inline(__always)",
        "    private static func isASCIILetter(_ b: UInt8) -> Bool {",
        "        (b >= 65 && b <= 90) || (b >= 97 && b <= 122)",
        "    }",
        "",
        "    @inline(__always)",
        "    private static func isASCIIDigit(_ b: UInt8) -> Bool {",
        "        b >= 48 && b <= 57",
        "    }",
        "",
        "    private static func scriptMaskBuffer(_ bytes: UnsafeBufferPointer<UInt8>) -> OTPScriptMask {",
        "        guard let ptr = bytes.baseAddress else { return [] }",
        "        let count = bytes.count",
        "        var mask: UInt8 = 0",
        "        var i = 0",
        "        while i < count {",
        "            let b0 = ptr[i]",
        "            if b0 < 0x80 {",
        "                if (b0 >= 65 && b0 <= 90) || (b0 >= 97 && b0 <= 122) {",
        "                    mask |= OTPScriptMask.asciiLetter.rawValue",
        "                }",
        "                i &+= 1",
        "                continue",
        "            }",
        "            let scalar: UInt32",
        "            if b0 < 0xE0, i &+ 1 < count {",
        "                scalar = (UInt32(b0 & 0x1F) << 6) | UInt32(ptr[i &+ 1] & 0x3F)",
        "                i &+= 2",
        "            } else if b0 < 0xF0, i &+ 2 < count {",
        "                scalar = (UInt32(b0 & 0x0F) << 12) | (UInt32(ptr[i &+ 1] & 0x3F) << 6) | UInt32(ptr[i &+ 2] & 0x3F)",
        "                i &+= 3",
        "            } else if i &+ 3 < count {",
        "                scalar = (UInt32(b0 & 0x07) << 18) | (UInt32(ptr[i &+ 1] & 0x3F) << 12) | (UInt32(ptr[i &+ 2] & 0x3F) << 6) | UInt32(ptr[i &+ 3] & 0x3F)",
        "                i &+= 4",
        "            } else {",
        "                i &+= 1",
        "                continue",
        "            }",
        "            mask |= scriptBit(forNonASCIIScalar: scalar)",
        "        }",
        "        return OTPScriptMask(rawValue: mask)",
        "    }",
        "",
        "    @inline(__always)",
        "    private static func scriptBit(forNonASCIIScalar s: UInt32) -> UInt8 {",
        "        switch s {",
        "        case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0xF900...0xFAFF, 0x20000...0x2FA1F:",
        "            return OTPScriptMask.han.rawValue",
        "        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F:",
        "            return OTPScriptMask.kana.rawValue",
        "        case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F, 0xA960...0xA97F, 0xD7B0...0xD7FF:",
        "            return OTPScriptMask.hangul.rawValue",
        "        case 0x0400...0x052F, 0x2DE0...0x2DFF, 0xA640...0xA69F:",
        "            return OTPScriptMask.cyrillic.rawValue",
        "        case 0x00C0...0x00D6, 0x00D8...0x00F6, 0x00F8...0x02AF, 0x0300...0x036F,",
        "             0x1E00...0x1EFF, 0x2C60...0x2C7F, 0xA720...0xA7FF, 0xAB30...0xAB6F:",
        "            return OTPScriptMask.latinExtended.rawValue",
        "        case 0xFF21...0xFF3A, 0xFF41...0xFF5A:",
        "            return OTPScriptMask.asciiLetter.rawValue",
        "        case 0x0080...0x00BF, 0x00D7, 0x00F7, 0x061C, 0xFEFF,",
        "             0x2000...0x2BFF, 0x3000...0x303F, 0xFE00...0xFE6F,",
        "             0xFF00...0xFF20, 0xFF3B...0xFF40, 0xFF5B...0xFF65, 0xFFE0...0xFFEF,",
        "             0x1F000...0x1FFFF, 0xE0000...0xE01EF:",
        "            return 0",
        "        default:",
        "            return OTPScriptMask.otherScript.rawValue",
        "        }",
        "    }",
        "",
        _format_swift_u64_array("packedRowBase", row_base_u64),
        "",
        _format_swift_u64_array("packedSlotCheck", slot_check_u64),
        "",
        _format_swift_u64_array("packedSlotNext", slot_next_u64),
        "",
        _format_swift_u64_array("packedFail", fail_u64),
        "",
        _format_swift_u64_array("packedOutStart", out_start_u64),
        "",
        _format_swift_u64_array("packedOutMeta", out_meta_u64),
        "",
        _format_swift_u64_array("packedOutLen", out_len_u64),
        "}",
        "",
    ]
    return "\n".join(parts)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lexicon", type=Path, default=DEFAULT_LEXICON)
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT)
    args = parser.parse_args()

    automaton = build_automaton(args.lexicon, verify=True)
    swift_source = render_swift(automaton)
    args.output.write_text(swift_source, encoding="utf-8")
    print(
        f"Generated {args.output} ({len(swift_source)} bytes): "
        f"{automaton.pattern_count} lexicon patterns ({automaton.expanded_count} UTF-8 entries), "
        f"{automaton.num_states} states, {len(automaton.slot_check)} transition slots, "
        f"{len(automaton.out_meta)} outputs."
    )


if __name__ == "__main__":
    main()
