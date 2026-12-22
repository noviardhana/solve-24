<div align="center">

# 🃏 24 Game: Solver and Statistical Analysis

**Four cards. One target. Six languages.**

![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white)
![JavaScript](https://img.shields.io/badge/JavaScript-F7DF1E?logo=javascript&logoColor=black)
![C++](https://img.shields.io/badge/C++17-00599C?logo=cplusplus&logoColor=white)
![Rust](https://img.shields.io/badge/Rust-000000?logo=rust&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-F05138?logo=swift&logoColor=white)
![R](https://img.shields.io/badge/R-276DC3?logo=r&logoColor=white)

[Quick Start](#-quick-start) · [Solver](#-solver) · [Analysis](#-analysis) · [Dashboard](#-dashboard) · [Results](#-results) · [Performance](#-performance) · [How It Works](#-how-it-works) · [Changes](#-changes)

</div>

---

Combine four cards (1–13; A = 1, J = 11, Q = 12, K = 13) into an expression that equals 24, using exact fraction arithmetic.

- **Solvers:** basic (`+ - * /`) and extended (16 operators).
- **Analysis:** seven statistics over all 1,820 four-card hands.
- **Languages:** Python, JavaScript, C++, Rust, Swift, R.

## 🚀 Quick Start

```powershell
py solver/solve24.py 8 8 3 3 --operator dasar   # solve one hand
node analisis/analisis24.js                     # run the analysis
py -m pip install streamlit pandas              # once
py -m streamlit run app.py                      # open the dashboard
```

## 📦 Requirements

| Language | Requirement |
|---|---|
| Python | 3.9+; `matplotlib` for charts |
| JavaScript | Node.js |
| C++ | C++17 with GCC 9+ or Clang (not MSVC) |
| Rust | `rustc` |
| Swift | `swiftc` |
| R | `Rscript` on PATH |

Commands below are for **Windows PowerShell**, run from the project root. On Linux/macOS, use `python3` instead of `py` and drop `.exe`.

## 🧮 Solver

**Python, JavaScript, R**

```powershell
py solver/solve24.py 8 8 3 3 --operator dasar
node solver/solve24.js 8 8 3 3 --operator dasar
Rscript solver/solve24.R 8 8 3 3 --operator dasar
```

**C++, Rust, Swift** (compile first, and again after every source change)

```powershell
g++ -O2 -std=c++17 solver/solve24.cpp -o solver/solve24_cpp.exe
rustc -O solver/solve24.rs -o solver/solve24_rs.exe
swiftc -O solver/solve24.swift -o solver/solve24_swift.exe

./solver/solve24_cpp.exe 8 8 3 3 --operator dasar
./solver/solve24_rs.exe 8 8 3 3 --operator dasar
./solver/solve24_swift.exe 8 8 3 3 --operator dasar
```

- Cards are integers or `A`, `J`, `Q`, `K`.
- Without cards, the solver prompts repeatedly until you enter `q`.
- The basic solver (`solver-basic/`) takes no arguments; it only prompts.

| Option | Description | Default |
|---|---|---|
| `--target N` | Target value | `24` |
| `--operator ...` | `dasar` (`+ - * /`), `semua` (all), or operator names | `semua` |
| `--tampil N` | Number of expressions to print | `20` |
| `--maks-solusi N` | Stop after N solutions (`0` = unlimited) | `1000` |

Operator names: `tambah`, `kurang`, `kali`, `bagi`, `pangkat`, `modulo`, `fpb`, `kpk`, `xor`, `dan`, `atau`, `gabung`, `faktorial`, `akar`, `floor`, `ceil`.

## 📊 Analysis

```powershell
py -m pip install matplotlib
py analisis/analisis24.py
node analisis/analisis24.js
Rscript analisis/analisis24.R      # slowest; add --jobs to use more cores

g++ -O2 -std=c++17 -pthread analisis/analisis24.cpp -o analisis/analisis24_cpp.exe
rustc -O analisis/analisis24.rs -o analisis/analisis24_rs.exe
swiftc -O analisis/analisis24.swift -o analisis/analisis24_swift.exe

./analisis/analisis24_cpp.exe
./analisis/analisis24_rs.exe
./analisis/analisis24_swift.exe
```

| Option | Description | Default |
|---|---|---|
| `--bobot dek` / `seragam` | Weight by 52-card deck / equal weight per hand type | `dek` |
| `--maks N` | Highest card value (1–100) | `13` |
| `--target N` | Main target, highlighted on chart 3 | `24` |
| `--folder NAME` | Output folder | `hasil/hasil_<lang>` |
| `--tanpa-grafik` | Skip charts | |
| `--jobs N` | Parallel workers for solving the hands | `1` |

Use `--jobs 1` for analysis 7: per-hand times from parallel runs are not comparable.

Each output folder contains:

- `ringkasan_<lang>.txt`: text summary.
- `tangan.csv`: per-hand data.
- `1_…` to `7_…`: charts (PNG from Python and R, SVG from the others).

`<lang>` is `py`, `js`, `cpp`, `rs`, `swift`, or `r`.

**Convert SVG charts to PNG**

```powershell
npm install sharp                  # once
node svg2png.js                    # every folder in hasil/
node svg2png.js hasil/hasil_js     # one folder
```

## 📺 Dashboard

```powershell
py -m pip install streamlit pandas
py -m streamlit run app.py
```

Reads `hasil/` and any of its subfolders that contain `tangan.csv`. Run an analysis first.

## 🏆 Results

Target 24, cards 1–13, deck weighting: **1,362 of 1,820** hands are solvable (**80.5%** weighted). Full report: [ANALYSIS.md](ANALYSIS.md).

| Analysis | Key result |
|---|---|
| Difficulty | 450 hands have exactly one solution; average 2.7, maximum 12 |
| Fraction-only | 16 hand types (0.8% of solvable hands) |
| Targets 1–100 | 24 ranks 19th; highest 2 (97.9%), lowest 97 (24.5%) |
| Required operators | `−` 55.6%, `*` 42.6%, `+` 12.6%, `/` 11.8% |
| Complexity | 56.9% of simplest solutions need 2 parenthesis pairs; 74.5% have depth 2 |
| Range and repeats | Cards 1–9: 90.6%; all different: 84.9%; four of a kind: 38.5% |
| Cost | 4,517 recursive calls per hand type |

## ⚡ Performance

**Relative time** is time divided by the fastest time (lower is better). **Relative speed** is the fastest time divided by time, as a percentage (higher is better).

### Solver

`4 3 2 1`, all operators, no limit, measured with [enum operators](#enum-operators-c-rust-swift) in C++, Rust, and Swift. Wall-clock time of 10 round-robin runs on Windows, including process startup, after one warm-up round.

| Rank | Language | Median (s) | Min–max (s) | Relative time | Relative speed |
|---:|---|---:|---:|---:|---:|
| 1 | Rust | 0.39 | 0.35–0.57 | 1.00× | 100.0% |
| 2 | C++ | 0.40 | 0.39–0.64 | 1.03× | 97.5% |
| 3 | Swift | 0.73 | 0.66–1.01 | 1.87× | 53.4% |
| 4 | JavaScript | 1.06 | 0.93–2.06 | 2.72× | 36.8% |
| 5 | Python | 6.48 | 5.87–8.08 | 16.62× | 6.0% |
| 6 | R | 27.41 | 24.91–31.34 | 70.28× | 1.4% |

Rust and C++ differ by only 0.01 s, so their order is not settled.

### Analysis

Mean time per hand type over all 1,820 hands, on Windows with `--jobs 1`, charts enabled. Median of 5 runs after one warm-up round.

| Rank | Language | Mean (ms) | Relative time | Relative speed |
|---:|---|---:|---:|---:|
| 1 | C++ | 0.78 | 1.00× | 100.0% |
| 2 | Rust | 0.90 | 1.16× | 86.5% |
| 3 | JavaScript | 1.10 | 1.41× | 70.7% |
| 4 | Swift | 1.14 | 1.46× | 68.6% |
| 5 | Python | 14.04 | 17.99× | 5.6% |
| 6 | R | 72.66 | 93.11× | 1.1% |

To repeat the analysis benchmark, compile the C++, Rust, and Swift analyses first, then run:

```powershell
py bench_analisis.py
```

It runs one warm-up round, then 5 counted rounds with `--jobs 1` (charts enabled) in round-robin order, and prints the median of each figure as Markdown tables. It overwrites the default output folders.

Timings depend on the machine. The two tables measure different workloads and are not comparable.

To repeat the solver benchmark, compile the C++, Rust, and Swift solvers first, then run:

```powershell
py bench_solver.py
```

The benchmark runs in round-robin order: one warm-up round, then 10 rounds, each running every language once. The starting language rotates each round.

## 🧠 How It Works

The solver picks two values, combines them with each allowed operator, and repeats until one value remains.

### Unique Solutions

Two expressions count once if they match after:

- flattening `+`/`−` chains and `*`/`/` chains;
- treating `/1` as `*1`, and `-0` as `+0`;
- cancelling sign pairs: `(a-b)*(c-d)` = `(b-a)*(d-c)`.

The shortest expression of each group is printed. This is not full algebraic equivalence (`2*2` and `2+2` stay separate), and equal cards are not told apart. In the analysis, fraction-only, required-operator, and complexity results consider every expression form.

<details>
<summary><b>Extended operator limits</b></summary>

### Extended Operator Limits

| Operator | Limit |
|---|---|
| Power | Integer exponent, \|exponent\| ≤ 10; `a^1` and `1^b` skipped |
| Modulo, GCD, LCM, XOR, AND, OR | Integers ≥ 0 (GCD, LCM ≥ 1; modulo divisor > 0) |
| Factorial | Integers 3–10 |
| Square root | Rational results only; 0 and 1 skipped |
| Floor, ceil | Non-integers only |
| Concatenate | Original cards only |

Unary operators are not stacked. Intermediate values above 10,000,000 in absolute value are discarded.

</details>

## 📦 Standalone Executables

For the basic solver (`solver-basic/`). Double-click the `.exe` or run it from PowerShell, enter four cards, and type `q` to quit.

**C++, Rust, Swift**

```powershell
cd solver-basic
g++ -O2 -std=c++17 -static solve24_basic.cpp -o solve24_basic_cpp.exe
rustc -O -C target-feature=+crt-static solve24_basic.rs -o solve24_basic_rs.exe
swiftc -O solve24_basic.swift -o solve24_basic_swift.exe
cd ..
```

The Swift `.exe` also needs the Swift runtime DLLs on the target PC.

**Python**

```powershell
cd solver-basic
py -m pip install pyinstaller
py -m PyInstaller --onefile --name solve24_basic_py solve24_basic.py   # output: dist/
cd ..
```

**JavaScript** (Node.js 25.5+, [single executable application](https://nodejs.org/api/single-executable-applications.html), experimental)

`solver-basic/sea-config.json`:

```json
{
    "main": "solve24_basic.js",
    "output": "solve24_basic_js.exe",
    "disableExperimentalSEAWarning": true
}
```

```powershell
cd solver-basic                       # config paths are relative to the current folder
node --build-sea sea-config.json
./solve24_basic_js.exe
cd ..
```

**R: no standalone `.exe`**

R is interpreted: the script needs the R runtime, and R has no built-in compiler that produces an `.exe`. Use a `.bat` launcher instead (R must be installed, with `Rscript` on PATH):

```powershell
Set-Content solver-basic/solve24_basic_R.bat '@Rscript "%~dp0solve24_basic.R"', '@pause' -Encoding ascii
./solver-basic/solve24_basic_R.bat
```

## 🗂️ Project Structure

```text
.
├── solver/              # Extended solver: solve24.{py,js,cpp,rs,swift,R}
├── solver-basic/        # Basic solver: solve24_basic.{py,js,cpp,rs,swift,R}, sea-config.json
├── analisis/            # Analysis: analisis24.{py,js,cpp,rs,swift,R}
├── hasil/               # Analysis output: hasil_{py,js,cpp,rs,swift,r}/
├── bench_solver.py      # Solver benchmark (all languages)
├── bench_analisis.py    # Analysis benchmark (all languages)
├── distribusi24.py      # Solvable hands and solutions per card value
├── app.py               # Streamlit dashboard
└── svg2png.js           # SVG to PNG converter
```

## 📝 Changes

Newest first.

### Enum operators (C++, Rust, Swift)

The `solve24` solvers now store operators as an `enum` instead of a string. The command line is unchanged.

Median of 10 runs on a 1-core Linux machine, same hand as below, in seconds:

| Language | String | Enum |
|---|---:|---:|
| C++ | 0.29 | 0.22 |
| Rust | 0.20 | 0.19 |

- C++ and Rust print the same output as before on seven test cases.
- Swift ran in the Windows benchmark, but its output has not been compared with the old code.
- An integer-operator experiment in JavaScript showed no gain (0.97 s vs 0.98 s), so JavaScript is unchanged.

#### Windows benchmark, before and after

Median of 10 round-robin runs, in seconds. The sessions were run separately.

| Language | Before enum | After enum | Change |
|---|---:|---:|---:|
| Rust | 0.40 | 0.39 | -2.5% |
| C++ | 0.54 | 0.40 | -25.9% |
| Swift | 0.53 | 0.73 | +37.7% |
| JavaScript | 0.88 | 1.06 | +20.5% |
| Python | 5.74 | 6.48 | +12.9% |
| R | 24.37 | 27.41 | +12.5% |

JavaScript, Python, and R did not change, yet were 12–21% slower, so the two sessions are not directly comparable. The cause of Swift's larger slowdown has not been investigated.

### Benchmarks

- `bench_solver.py` now runs in round-robin order, rotating the starting language, and can be started from any folder.
- `bench_analisis.py` is new: it benchmarks the six analyses and prints the Markdown tables used in this file and in [ANALYSIS.md](ANALYSIS.md).

### Faster solver

Applied to all six `solve24` solvers. **Last-level check:** when two values remain, the result (and its unary variants) is computed first. The expression is built only if it can equal the target. Concatenation is not pre-checked.

Median of 3 runs on a 1-core Linux machine, `4 3 2 1 --operator semua --maks-solusi 0`, in seconds:

| Language | Before | After |
|---|---:|---:|
| C++ | 0.59 | 0.28 |
| Rust | 0.43 | 0.20 |
| JavaScript | 1.40 | 0.95 |
| Python | 5.27 | 3.46 |
| R | 42.41 | 21.14 |

- Printed output matches the old code in C++, Rust, JavaScript, Python and R (the benchmark hand plus five other test cases).
- Swift received the same change. It ran in the Windows benchmark, but its output has not been compared with the old code.
- Recompile C++, Rust and Swift before use.

#### Windows benchmark, before and after

**Spread** is (max − min) / median of the new session (lower is more consistent). The earlier session used the old solver and ran each language back to back, so **Change** reflects both the code and the method.

| Language | Spread | Earlier median (s) | New median (s) | Change |
|---|---:|---:|---:|---:|
| Rust | 35.0% | 1.10 | 0.40 | -63.6% |
| Swift | 49.1% | 1.79 | 0.53 | -70.4% |
| C++ | 33.3% | 1.19 | 0.54 | -54.6% |
| JavaScript | 54.5% | 1.64 | 0.88 | -46.3% |
| Python | 45.1% | 10.56 | 5.74 | -45.6% |
| R | 40.9% | 62.99 | 24.37 | -61.3% |

### Faster analysis

Applied to all six `analisis24` programs:

1. **Last-level check.** When two values remain, the result is computed first. The expression text and canonical form are built only if it equals the target. Call counts are unchanged.
2. **`--jobs N`.** Hands are solved in parallel and kept in their original order. The target analysis (chart 3) still runs sequentially.

| Language | Parallelism used |
|---|---|
| Python | processes (`ProcessPoolExecutor`) |
| JavaScript | worker threads |
| C++ | `std::thread` (with MinGW, needs the POSIX thread model) |
| Rust | scoped threads; `Rc` replaced by `Arc` |
| Swift | `DispatchQueue.concurrentPerform` |
| R | `parallel` package (PSOCK cluster) |

Total run time without charts on a 2-core Linux machine, in seconds:

| Language | Before | After, `--jobs 1` | After, `--jobs 2` |
|---|---:|---:|---:|
| C++ | 6.8 | 2.2 | 2.0 |
| Rust | 4.7 | 1.4 | 1.3 |
| JavaScript | 9.8 | 3.4 | 2.5 |
| Python | 48.3 | 16.1 | 9.5 |
| R (`--maks 9`) | 136 | 29 | 21 |

- C++, Rust, JavaScript, Python: median of 3 runs. R: `--maks 9` only; "Before" is a single run.
- Outputs of the old and new code match except timings (Python, JavaScript, C++, Rust with cards 1–13; R with cards 1–9).
- On Windows with `--jobs 4`, all six programs (including Swift) ran with cards 1–13 and printed identical results for sections 1–6. Swift's `tangan.csv` has not been compared.
- These changes do not touch `solver/`.

## ⚠️ Limitations

- With `--maks-solusi`, each printed expression is the shortest found before the search stopped.
- Extreme inputs may miss solutions: C++, Rust, and Swift skip overflowing operations; R skips results above 2^53 and bitwise operations above 2^31.