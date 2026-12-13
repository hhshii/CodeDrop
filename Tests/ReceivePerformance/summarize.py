"""Report median and range of per-run medians. Durations on disk are nanoseconds."""
import json
import math
import pathlib
import statistics
import sys

directory = pathlib.Path(sys.argv[1])
for side in ("base", "new"):
    samples = [json.loads(p.read_text()) for p in sorted(directory.glob(f"{side}-*.json"))]
    if not samples:
        continue
    for sample in samples:
        if sample["saved"] != 24 or any(len(sample[key]) != 16 for key in ("fresh", "duplicate")):
            raise ValueError("unexpected sample size")
    print(f"{side}: {len(samples)} runs, 24 records verified per run, "
          f"notifications or activities: {[s['notified'] for s in samples]}")
    for key in ("first", "fresh", "duplicate"):
        runs = [(s[key] if key == "first" else statistics.median(s[key])) / 1000 for s in samples]
        print(f"  {key} (µs): {statistics.median(runs):.2f} [{min(runs):.2f}, {max(runs):.2f}] "
              f"runs: {' '.join(f'{r:.2f}' for r in runs)}")
        if key != "first":
            all_us = sorted(value / 1000 for s in samples for value in s[key])
            p95 = all_us[math.ceil(len(all_us) * 0.95) - 1]
            print(f"    n={len(all_us)} p95={p95:.2f} µs max={all_us[-1]:.2f} µs")
