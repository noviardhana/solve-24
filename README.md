<div align="center">

# 🃏 24 Game: Solver and Statistical Analysis

**Four cards. One target. Six languages.**

![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white)
![JavaScript](https://img.shields.io/badge/JavaScript-F7DF1E?logo=javascript&logoColor=black)
![C++](https://img.shields.io/badge/C++17-00599C?logo=cplusplus&logoColor=white)
![Rust](https://img.shields.io/badge/Rust-000000?logo=rust&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-F05138?logo=swift&logoColor=white)
![R](https://img.shields.io/badge/R-276DC3?logo=r&logoColor=white)

[Quick Start](#-quick-start) · [Solver](#-solver) · [Analysis](#-analysis) · [Dashboard](#-dashboard) · [Results](#-results) · [Performance](#-performance) · [How It Works](#-how-it-works)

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
Rscript analisis/analisis24.R      # about 25 minutes

g++ -O2 -std=c++17 analisis/analisis24.cpp -o analisis/analisis24_cpp.exe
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

## 🖥️ Dashboard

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

`4 3 2 1`, all operators, no limit. Wall-clock time of 10 runs on Windows, including process startup, after one warm-up run.

| Rank | Language | Median (s) | Min–max (s) | Relative time | Relative speed |
|---:|---|---:|---:|---:|---:|
| 1 | Rust | 1.10 | 1.06–1.24 | 1.00× | 100.0% |
| 2 | C++ | 1.19 | 1.17–1.33 | 1.08× | 92.4% |
| 3 | JavaScript | 1.64 | 1.49–1.88 | 1.49× | 67.1% |
| 4 | Swift | 1.79 | 1.54–1.89 | 1.63× | 61.5% |
| 5 | Python | 10.56 | 10.21–11.08 | 9.60× | 10.4% |
| 6 | R | 62.99 | 61.11–82.03 | 57.26× | 1.7% |

#### Consistency

**Spread** is (max − min) / median of the latest session (lower is more consistent). **Change** is the latest median compared with the previous session.

| Language | Spread | Previous median (s) | Latest median (s) | Change |
|---|---:|---:|---:|---:|
| Rust | 16.4% | 1.01 | 1.10 | +8.9% |
| C++ | 13.4% | 1.07 | 1.19 | +11.2% |
| JavaScript | 23.8% | 1.81 | 1.64 | -9.4% |
| Swift | 19.6% | 1.62 | 1.79 | +10.5% |
| Python | 8.2% | 11.09 | 10.56 | -4.8% |
| R | 33.2% | 75.45 | 62.99 | -16.5% |

Rust was faster than C++ in both sessions. JavaScript and Swift swapped places between sessions, so their order is not settled.

### Analysis

Mean time per hand type over all 1,820 hands.

| Rank | Language | Mean (ms) | Relative time | Relative speed |
|---:|---|---:|---:|---:|
| 1 | C++ | 6.58 | 1.00× | 100.0% |
| 2 | JavaScript | 6.66 | 1.01× | 98.8% |
| 3 | Rust | 7.95 | 1.21× | 82.8% |
| 4 | Swift | 9.96 | 1.51× | 66.1% |
| 5 | Python | 64.77 | 9.84× | 10.2% |
| 6 | R | 561.38 | 85.32× | 1.2% |

Timings depend on the machine. The two tables measure different workloads and are not comparable.

To repeat the solver benchmark, compile the C++, Rust, and Swift solvers first, then run:

```powershell
py bench_solver.py
```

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
├── distribusi24.py      # Solvable hands and solutions per card value
├── app.py               # Streamlit dashboard
└── svg2png.js           # SVG to PNG converter
```

## ⚠️ Limitations

- With `--maks-solusi`, each printed expression is the shortest found before the search stopped.
- Extreme inputs may miss solutions: C++, Rust, and Swift skip overflowing operations; R skips results above 2^53 and bitwise operations above 2^31.