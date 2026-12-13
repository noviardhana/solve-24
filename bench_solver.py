"""Benchmark every solver. Run from the project root: py bench_solver.py"""
import os, statistics, subprocess, sys, time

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


print(f"{'Language':<12}{'Median':>9}{'Mean':>9}{'Min':>9}{'Max':>9}  (seconds)")
for name, cmd in SOLVERS.items():
    try:
        run_once(cmd)  # warm-up, not counted
        t = [run_once(cmd) for _ in range(RUNS)]
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"{name:<12}failed: {error}")
        continue
    stats = (statistics.median(t), statistics.mean(t), min(t), max(t))
    print(f"{name:<12}" + "".join(f"{x:>9.2f}" for x in stats))
