"""Benchmark every solver in round-robin order: py bench_solver.py"""
import os, statistics, subprocess, sys, time

os.chdir(os.path.dirname(os.path.abspath(__file__)))  # paths below are relative

RUNS = 10
ARGS = ["4", "3", "2", "1", "--operator", "semua", "--maks-solusi", "0"]
EXE = ".exe" if os.name == "nt" else ""

SOLVERS = {
    "C++": [os.path.abspath(f"solver/solve24_cpp{EXE}")],
    "Rust": [os.path.abspath(f"solver/solve24_rs{EXE}")],
    "Swift": [os.path.abspath(f"solver/solve24_swift{EXE}")],
    "JavaScript": ["node", "solver/solve24.js"],
    "Python": [sys.executable, "solver/solve24.py"],
    "R": ["Rscript", "solver/solve24.R"],
}


def run_once(cmd):
    start = time.perf_counter()
    subprocess.run(cmd + ARGS, check=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL)
    return time.perf_counter() - start


times = {name: [] for name in SOLVERS}
failed = {}

# Round 0 is the warm-up (not counted). Each round runs every language once,
# so a temporary slowdown of the PC is shared instead of hitting one language.
# The order rotates so no language always follows the same one.
names = list(SOLVERS)
for r in range(RUNS + 1):
    print(f"Round {r}/{RUNS}", file=sys.stderr, flush=True)
    shift = r % len(names)
    for name in names[shift:] + names[:shift]:
        if name in failed:
            continue
        try:
            elapsed = run_once(SOLVERS[name])
        except (OSError, subprocess.CalledProcessError) as error:
            failed[name] = error
            continue
        if r:
            times[name].append(elapsed)

print(f"{'Language':<12}{'Median':>9}{'Mean':>9}{'Min':>9}{'Max':>9}  (seconds)")
for name, t in times.items():
    if name in failed:
        print(f"{name:<12}failed: {failed[name]}")
        continue
    stats = (statistics.median(t), statistics.mean(t), min(t), max(t))
    print(f"{name:<12}" + "".join(f"{x:>9.2f}" for x in stats))
