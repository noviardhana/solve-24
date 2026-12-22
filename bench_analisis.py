"""Benchmark every analysis in round-robin order: py bench_analisis.py"""
import csv, os, statistics, subprocess, sys, time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
os.chdir(ROOT)

RUNS = 5
ARGS = ["--jobs", "1"]
EXE = ".exe" if os.name == "nt" else ""

# name: (command, output folder suffix)
PROGRAMS = {
    "C++": ([str(ROOT / f"analisis/analisis24_cpp{EXE}")], "cpp"),
    "Rust": ([str(ROOT / f"analisis/analisis24_rs{EXE}")], "rs"),
    "JavaScript": (["node", "analisis/analisis24.js"], "js"),
    "Swift": ([str(ROOT / f"analisis/analisis24_swift{EXE}")], "swift"),
    "Python": ([sys.executable, "analisis/analisis24.py"], "py"),
    "R": (["Rscript", "analisis/analisis24.R"], "r"),
}


def find_csv(suffix, since):
    """Return the tangan.csv written by the run that started at `since`."""
    paths = [ROOT / base / f"hasil_{suffix}" / "tangan.csv" for base in ("hasil", "analisis/hasil")]
    # 2 s tolerance for coarse file system timestamps
    fresh = [p for p in paths if p.exists() and p.stat().st_mtime >= since - 2]
    if not fresh:
        raise OSError(f"no new tangan.csv in hasil_{suffix}")
    return max(fresh, key=lambda p: p.stat().st_mtime)


def run_once(cmd, suffix):
    """Run one analysis and summarise its per-hand times and call counts."""
    since = time.time()
    subprocess.run(cmd + ARGS, check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                   env={**os.environ, "PYTHONIOENCODING": "utf-8"})
    with open(find_csv(suffix, since), newline="", encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    groups = {
        "solvable": [r for r in rows if int(r["jumlah_solusi"]) > 0],
        "unsolvable": [r for r in rows if int(r["jumlah_solusi"]) == 0],
        "all": rows,
    }
    result = {f"ms_{g}": statistics.mean(float(r["waktu_ms"]) for r in v) for g, v in groups.items()}
    result.update({f"calls_{g}": statistics.mean(float(r["panggilan"]) for r in v) for g, v in groups.items()})
    result["ms_max"] = max(float(r["waktu_ms"]) for r in rows)
    return result


runs = {name: [] for name in PROGRAMS}
failed = {}
names = list(PROGRAMS)
# Round 0 is the warm-up (not counted).
for r in range(RUNS + 1):
    for name in names[r % len(names):] + names[:r % len(names)]:
        if name in failed:
            continue
        print(f"Round {r}/{RUNS}: {name}", file=sys.stderr, flush=True)
        try:
            result = run_once(*PROGRAMS[name])
            if r:
                runs[name].append(result)
        except (OSError, subprocess.CalledProcessError, KeyError, ValueError) as error:
            failed[name] = error

# Every figure is the median across runs.
med = {name: {k: statistics.median(x[k] for x in v) for k in v[0]}
       for name, v in runs.items() if name not in failed}
for name, error in failed.items():
    print(f"{name} failed: {error}")
if not med:
    sys.exit(1)

order = sorted(med, key=lambda n: med[n]["ms_all"])
fastest = med[order[0]]["ms_all"]

print("\nREADME.md (Performance > Analysis)\n")
print("| Rank | Language | Mean (ms) | Relative time | Relative speed |")
print("|---:|---|---:|---:|---:|")
for i, n in enumerate(order, 1):
    t = med[n]["ms_all"]
    print(f"| {i} | {n} | {t:.2f} | {t / fastest:.2f}× | {fastest / t:.1%} |")

print("\nANALYSIS.md (7. Computational Cost)\n")
base = med.get("C++", med[order[0]])["ms_all"]
label = "C++" if "C++" in med else order[0]
print(f"| Implementation | Solvable avg. | Unsolvable avg. | Overall average | Maximum | vs {label} |")
print("|---|---:|---:|---:|---:|---:|")
for n in order:
    m = med[n]
    print(f"| {n} | {m['ms_solvable']:.2f} ms | {m['ms_unsolvable']:.2f} ms | {m['ms_all']:.2f} ms "
          f"| {m['ms_max']:.2f} ms | {m['ms_all'] / base:.1f}x |")

calls = med[order[0]]
print("\n| Hand category | Average recursive calls |")
print("|---|---:|")
for title, key in (("Solvable", "solvable"), ("Unsolvable", "unsolvable"), ("All hands", "all")):
    print(f"| {title} | {calls[f'calls_{key}']:,.0f} |")
