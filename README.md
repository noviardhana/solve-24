<div align="center">

# 🃏 24 Game: Solver and Statistical Analysis

**Four cards. One target. Six languages.**

![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white)
![JavaScript](https://img.shields.io/badge/JavaScript-F7DF1E?logo=javascript&logoColor=black)
![C++](https://img.shields.io/badge/C++17-00599C?logo=cplusplus&logoColor=white)
![Rust](https://img.shields.io/badge/Rust-000000?logo=rust&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-F05138?logo=swift&logoColor=white)
![R](https://img.shields.io/badge/R-276DC3?logo=r&logoColor=white)

[Quick Start](#-quick-start) · [Solver](#-solver) · [Analysis](#-analysis) · [Dashboard](#-dashboard) · [Results](#-results) · [Performance](#-performance) · [How It Works](#-how-it-works) · [Changes](#-changes) · [Limitations](#%EF%B8%8F-limitations)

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

`4 3 2 1`, all operators, no limit, measured with [enum operators](#enum-operators-c-rust-swift) in C++, Rust, and Swift and the [faster Python and R solvers](#faster-python-and-r-solvers). Wall-clock time of 10 round-robin runs on Windows, including process startup, after one warm-up round.

| Rank | Language | Median (s) | Min–max (s) | Relative time | Relative speed |
|---:|---|---:|---:|---:|---:|
| 1 | Rust | 0.35 | 0.34–0.37 | 1.00× | 100.0% |
| 2 | C++ | 0.39 | 0.39–0.42 | 1.11× | 89.7% |
| 3 | Swift | 0.62 | 0.60–0.64 | 1.77× | 56.5% |
| 4 | JavaScript | 0.87 | 0.84–0.92 | 2.49× | 40.2% |
| 5 | Python | 1.55 | 1.51–1.61 | 4.43× | 22.6% |
| 6 | R | 15.77 | 15.63–16.59 | 45.06× | 2.2% |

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

Newest first. All timings are from Windows, in seconds.

### Faster Python and R solvers

- **Python:** `Fraction` replaced by integer pairs, a prefilter for unary operators on the last combination, and cached canonical forms.
- **R:** the same prefilter and cache, plus a shortcut for sorting two nodes.

| Language | Before | After | Change |
|---|---:|---:|---:|
| Python | 6.48 | 1.55 | -76.1% |
| R | 27.41 | 15.77 | -42.5% |

Median of 10 runs in separate sessions. The four unchanged solvers measured 3–18% faster in the newer session, so part of the gain comes from the session.

### Enum operators (C++, Rust, Swift)

Operators are stored as an `enum` instead of a string. The command line is unchanged.

| Language | Before | After | Change |
|---|---:|---:|---:|
| C++ | 0.54 | 0.40 | -25.9% |
| Rust | 0.40 | 0.39 | -2.5% |
| Swift | 0.53 | 0.73 | +37.7% |

- Median of 10 runs in separate sessions. JavaScript, Python, and R did not change, yet were 12–21% slower in the newer session, so the two are not directly comparable.
- The cause of Swift's larger slowdown has not been investigated.

### Faster solver

Applied to all six `solve24` solvers. **Last-level check:** when two values remain, the result (and its unary variants) is computed first. The expression is built only if it can equal the target. Concatenation is not pre-checked.

| Language | Before | After | Change |
|---|---:|---:|---:|
| Rust | 1.10 | 0.40 | -63.6% |
| Swift | 1.79 | 0.53 | -70.4% |
| C++ | 1.19 | 0.54 | -54.6% |
| JavaScript | 1.64 | 0.88 | -46.3% |
| Python | 10.56 | 5.74 | -45.6% |
| R | 62.99 | 24.37 | -61.3% |

The earlier session ran each language back to back instead of round-robin, so **Change** reflects both the code and the method.

### Faster analysis

Applied to all six `analisis24` programs:

- **Last-level check.** The expression text and canonical form are built only if the result equals the target. Call counts are unchanged.
- **`--jobs N`.** Hands are solved in parallel and kept in their original order. The target analysis (chart 3) still runs sequentially.

| Language | Parallelism used |
|---|---|
| Python | processes (`ProcessPoolExecutor`) |
| JavaScript | worker threads |
| C++ | `std::thread` (with MinGW, needs the POSIX thread model) |
| Rust | scoped threads; `Rc` replaced by `Arc` |
| Swift | `DispatchQueue.concurrentPerform` |
| R | `parallel` package (PSOCK cluster) |

With `--jobs 4` and cards 1–13, all six programs printed identical results for sections 1–6. Swift's `tangan.csv` has not been compared.

### Benchmark scripts

- `bench_solver.py` runs in round-robin order, rotating the starting language, and can be started from any folder.
- `bench_analisis.py` benchmarks the six analyses and prints the Markdown tables used in this file and in [ANALYSIS.md](ANALYSIS.md).

## ⚠️ Limitations

### Search

- With `--maks-solusi`, each printed expression is the shortest found before the search stopped.

### Numeric range

Extreme intermediate values may cause solutions to be missed.

| Language | What is skipped |
|---|---|
| C++, Rust, Swift | Operations that overflow |
| R | Results above 2^53; bitwise operations above 2^31 |

### Differences between languages

All operators, `--maks-solusi 0`, unique solutions.

Reference (Python and JavaScript):

| Case | Unique solutions |
|---|---:|
| `1 2 3 4`, target 1 | 79,970 |
| `7 2 9 4`, target -3 | 5,699 |
| `3 4 9 10`, target 24 | 83,722 |

Solutions missing compared with the reference:

| Language | `1 2 3 4`, target 1 | `7 2 9 4`, target -3 | `3 4 9 10`, target 24 |
|---|---:|---:|---:|
| C++ | 0 | 0 | 86 |
| Rust | 0 | 0 | 86 |
| Swift | 3 | 8 | 180 |
| R | 12 | 8 | 229 |

**Cause**

- The missing solutions examined are `ceil` expressions over very small fractions, such as `ceil((1 / (2 * 4)!) ^ 3!)`, whose denominators exceed the numeric range.
- **C++, Rust:** 86 fewer than Python for `3 4 9 10`. Overflow is the likely cause, but it has not been investigated.
- **R:** limited to 2^53.
- **Swift:** limited to 64-bit `Int`. Simulating this limit in Python reproduces the first two Swift counts.

**Other hands**

Differences also occur with other hands. In a simulation of both limits on a random sample of 55 of the 1,820 hands (target 24):

| Simulated limit | Hands with fewer solutions | Largest gap |
|---|---:|---:|
| Swift (64-bit) | 25 | 180 |
| R (2^53) | 28 | 229 |

**Not verified**

- Equal counts do not guarantee identical lists. Lists from JavaScript, C++, Rust, and Swift have not been compared with Python's.
- The sample results are simulations. Of the sampled hands, only `3 4 9 10` was confirmed with the Swift and R solvers (gaps of 180 and 229, as simulated). Other hands and targets were not checked.
