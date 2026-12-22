<div align="center">

# 🃏 24 Game: Analysis Report

**1,820** hands · **1,362** solvable · **80.5%** weighted · **6** languages

[Summary](#-summary) · [Difficulty](#1--hand-difficulty) · [Fractions](#2--fraction-only-hands) · [Targets](#3--solvability-by-target-1100) · [Operators](#4--operator-usage) · [Complexity](#5--solution-complexity) · [Cards](#6--card-range-and-repeated-cards) · [Cost](#7--computational-cost)

</div>

---

Results from the Python, JavaScript, C++, Rust, Swift, and R implementations using the default settings. Solutions are counted with the strict uniqueness rule described in [README.md](README.md#-how-it-works).

## ⚙️ Setup

| Item | Value |
|---|---|
| Hands analyzed | 1,820 distinct four-card hands |
| Card range | 1–13 |
| Main target | 24 |
| Weighting | 52-card deck (each value has 4 physical cards) |
| Solvable hands | **1,362 of 1,820** |
| Solvable share (weighted) | **80.5%** |

> [!NOTE]
> Percentages are weighted by how often a hand appears in a deck, except analysis 7, which is per hand type and unweighted.

## 📋 Summary

| # | Analysis | Key result |
|---|---|---|
| 1 | Hand difficulty | 450 hands have exactly one solution; average 2.7, maximum 12 |
| 2 | Fraction-only hands | 16 hand types (0.8% of solvable hands, weighted) |
| 3 | Solvability by target | Target 24 ranks 19th of 100 (80.5%) |
| 4 | Operator usage | `−` is required in 55.6% of solvable hands |
| 5 | Solution complexity | 56.9% of simplest solutions need 2 parenthesis pairs |
| 6 | Card range and repeats | Range 1–9: 90.6%; four of a kind: 38.5% |
| 7 | Computational cost | 4,517 recursive calls per hand type; average 6.58 ms (C++) to 561.38 ms (R) |

## 1. 🧩 Hand Difficulty

Number of unique solutions per hand.

- 450 hand types have exactly one solution: 28.8% of solvable hands by weight (33.0% = 450 / 1,362 if every hand type counts equally).
- Solvable hands average 2.7 unique solutions.
- Maximum: 12 solutions (hand `1 5 7 12`).

![Unique solutions per hand](hasil/hasil_py/1_kesulitan.png)

## 2. ➗ Fraction-Only Hands

Hands that can only be solved through fractional intermediate values.

- 16 hand types: 0.8% of solvable hands by weight (1.2% = 16 / 1,362 unweighted).
- Cards with the highest share: 5 (1.3%), 1 (1.2%), 4 (1.0%).

![Hands requiring fractions](hasil/hasil_py/2_pecahan.png)

## 3. 🎯 Solvability by Target (1–100)

- Target 24 is solvable in 80.5% of hands, ranking 19th of 100 targets.
| Rank | Highest | Solvable | Lowest | Solvable |
|---:|---:|---:|---:|---:|
| 1 | 2 | 97.9% | 97 | 24.5% |
| 2 | 3 | 94.2% | 89 | 26.6% |
| 3 | 4 | 92.8% | 94 | 27.2% |
| 4 | 6 | 90.8% | 95 | 29.0% |
| 5 | 5 | 89.5% | 93 | 30.0% |

![Solvability per target](hasil/hasil_py/3_target.png)

## 4. 🔧 Operator Usage

Percentages are of solvable hands.

| Operator | Share of usage | Solvable without it | Required | |
|:---:|---:|---:|---:|:---|
| **+** | 26.6% | 87.4% | 12.6% | `███░░░░░░░░░░░░░░░░░` |
| **−** | 28.9% | 44.4% | 55.6% | `███████████░░░░░░░░░` |
| ***** | 35.2% | 57.4% | 42.6% | `█████████░░░░░░░░░░░` |
| **/** | 9.3% | 88.2% | 11.8% | `██░░░░░░░░░░░░░░░░░░` |

![Operator usage](hasil/hasil_py/4_operator.png)

## 5. 🌳 Solution Complexity

For the simplest solution of each solvable hand.

| Minimum parenthesis pairs | Share |
|---|---|
| 0 | 6.0% |
| 1 | 37.1% |
| 2 | 56.9% |

| Minimum tree depth | Share |
|---|---|
| 1 level | 6.0% |
| 2 levels | 74.5% |
| 3 levels | 19.5% |

![Solution complexity](hasil/hasil_py/5_kompleksitas.png)

## 6. 🃏 Card Range and Repeated Cards

**Effect of card range**

| Range | Solvable | |
|:---|---:|:---|
| 1–9 | 90.6% | `██████████████████░░` |
| 1–10 | 87.5% | `██████████████████░░` |
| 1–13 | 80.5% | `████████████████░░░░` |

**Effect of repeated cards**

| Hand pattern | Solvable | | Frequency |
|:---|---:|:---|---:|
| All different | 84.9% | `█████████████████░░░` | 67.61% |
| One pair | 72.1% | `██████████████░░░░░░` | 30.42% |
| Two pairs | 57.7% | `████████████░░░░░░░░` | 1.04% |
| Three of a kind | 55.1% | `███████████░░░░░░░░░` | 0.92% |
| Four of a kind | 38.5% | `████████░░░░░░░░░░░░` | <0.01% |

![Card range and repeated cards](hasil/hasil_py/6_jangkauan.png)

## 7. ⏱️ Computational Cost

Per hand type, unweighted, fastest first.

| Implementation | Solvable avg. | Unsolvable avg. | Overall average | Maximum | vs C++ |
|---|---:|---:|---:|---:|---:|
| 🥇 C++ | 6.53 ms | 6.72 ms | 6.58 ms | 16.18 ms | 1.0x |
| 🥈 JavaScript | 6.62 ms | 6.75 ms | 6.66 ms | 35.65 ms | 1.0x |
| 🥉 Rust | 7.93 ms | 8.04 ms | 7.95 ms | 32.83 ms | 1.2x |
| Swift | 10.01 ms | 9.80 ms | 9.96 ms | 38.71 ms | 1.5x |
| Python | 64.80 ms | 64.69 ms | 64.77 ms | 368.83 ms | 9.8x |
| R | 562.98 ms | 556.64 ms | 561.38 ms | 1,810.00 ms | 85.3x |

Average recursive calls are consistent across implementations:

| Hand category | Average recursive calls |
|---|---:|
| Solvable | 4,524 |
| Unsolvable | 4,495 |
| All hands | 4,517 |

- Timing is measured per distinct hand type and is unweighted.
- Execution times depend on the machine and runtime environment, so these figures represent the supplied runs rather than universal benchmarks.
- Average times are similar between solvable and unsolvable hands in each implementation.

![Computational cost](hasil/hasil_py/7_komputasi.png)

## 📁 Output Files

| File | Content |
|---|---|
| `hasil/hasil_*/1_…7_*.png` or `.svg` | Charts: PNG from Python and R; SVG from JavaScript, C++, Rust, and Swift (convert with `svg2png.js`) |
| `hasil/hasil_*/tangan.csv` | Per-hand data |
| `hasil/hasil_*/ringkasan_*.txt` | Full text summary, one per language |

`tangan.csv` columns: `tangan` (hand), `bobot` (weight), `jumlah_solusi` (number of solutions), `hanya_pecahan` (fraction-only), `kurung_min` (minimum parentheses), `kedalaman_min` (minimum depth), `waktu_ms` (time in ms), `panggilan` (recursive calls).

## 📝 Notes

- Sections 1–6 are identical across all six summaries. Only the timings in section 7 differ; the recursive-call counts are the same.
- The six `tangan.csv` files are identical for all 1,820 hands, except `waktu_ms`.
- The chart images above are the PNG files from the Python run. R also writes PNG; JavaScript, C++, Rust, and Swift write SVG.