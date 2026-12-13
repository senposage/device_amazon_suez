"""Offline comparison of a Suez solve failure and its three exact-seed retries."""
import hashlib
import math
from pathlib import Path
import struct
import sys

FILES = ("matrix", "rhs", "expected", "solution")

def reference(seed, n):
    def integer():
        nonlocal seed
        seed ^= (seed << 13) & 0xffffffff
        seed ^= seed >> 17
        seed ^= (seed << 5) & 0xffffffff
        return seed % 31 - 15
    x = [integer() for _ in range(n)]
    a, b = [], []
    for i in range(n):
        row = [0 if i == j else integer() for j in range(n)]
        row[i] = 1 + sum(map(abs, row))
        a.extend(row)
        b.append(sum(c * v for c, v in zip(row, x)))
    return a, b, x

def inspect_case(path):
    cpu, seed, index, n = map(int, (path / "case.txt").read_text().split())
    if n not in (32, 80, 128) or not 0 < seed < 2**32:
        raise ValueError("invalid matrix size or seed")
    manifest = dict(line.split()[::-1] for line in (path / "SHA256SUMS").read_text().splitlines())
    data, result = {}, []
    for key in FILES:
        name = key + ".f64"
        raw = (path / name).read_bytes()
        if hashlib.sha256(raw).hexdigest() != manifest.get(name):
            raise ValueError("device checksum mismatch for " + name)
        data[key] = struct.unpack("<" + str(n*n if key == "matrix" else n) + "d", raw)
    ref_a, ref_b, ref_x = reference(seed, n)
    for key, ref in zip(FILES, (ref_a, ref_b, ref_x)):
        packed = struct.pack("<" + str(len(ref)) + "d", *ref)
        digest = hashlib.sha256(packed).hexdigest()
        result.append(f"{key} seed reference {'MATCH' if digest == manifest[key+'.f64'] else 'MISMATCH'}")
    y = data["solution"]
    # Replay all equations from independently regenerated integer inputs.
    errors = [abs(v - x) for v, x in zip(y, ref_x)]
    residuals = []
    for i, b in enumerate(ref_b):
        row = ref_a[i*n:(i+1)*n]
        terms = [c*v for c,v in zip(row,y)]
        scale = 1 + abs(b) + sum(abs(c*x) for c,x in zip(row,ref_x))
        residuals.append(abs(math.fsum(terms + [-b]))/scale if all(map(math.isfinite,terms)) else math.inf)
    bad = [str(i) for i,(e,r) in enumerate(zip(errors,residuals)) if not(e <= 1e-9 and r <= 1e-12)]
    result.append("host failing rows: " + (", ".join(bad) or "none"))
    result.append(f"max solution error={max(v if math.isfinite(v) else math.inf for v in errors):.9g}, "
                  f"max scaled residual={max(residuals):.9g}, solution SHA-256={manifest['solution.f64']}")
    return result

def describe(folder):
    output = []
    for path in sorted(folder.glob("round-*-level-*-cpu-*-attempt-*")):
        if not (path / "case.txt").exists() and not any(path.glob("*.f64")):
            continue
        for case in [path, *sorted(path.glob("retry-*")), *sorted(d for d in path.glob("rail-*/**/*") if d.is_dir())]:
            output.append(str(case.relative_to(folder)))
            for name in ("outcome.txt", "before.opp", "failure.opp", "after.opp"):
                if (case / name).exists():
                    output.append(f"  {name}: " + (case / name).read_text(errors="replace").strip())
            if any(case.glob("*.f64")) or (case / "case.txt").exists():
                try:
                    output.extend("  " + line for line in inspect_case(case))
                except (OSError, ValueError, struct.error, OverflowError) as e:
                    output.append(f"  INCOMPLETE EVIDENCE: {e}")
    return output

if __name__ == "__main__":
    print("\n".join(describe(Path(sys.argv[1]))))
