"""Report per-operation microseconds. Keep wall time separate from process CPU cost."""
import pathlib
import statistics
import sys

root = pathlib.Path(sys.argv[1])
for mode, idx in (("CPU", 2), ("elapsed", 3)):
    for group in ("first", "fresh", "repeat", "mixed", "mask"):
        samples = {}
        for side in ("base", "new"):
            files = sorted(root.glob(f"{side}-*.txt"))
            values = [float(line.split()[idx]) for path in files for line in path.read_text().splitlines()
                      if line.split()[0] == group]
            assert len(values) == len(files) == 5
            samples[side] = statistics.median(values)
            print(mode, group, side, f"{samples[side]:.3f} us [{min(values):.3f}, {max(values):.3f}]")
        print(f"  {samples['base']/samples['new']:.2f}x")
