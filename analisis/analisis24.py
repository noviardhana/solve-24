"""Analysis of the 24 game over all four-card hands with values 1..max.

Seven analyses:
  1. Hand difficulty (number of unique solutions per hand)
  2. Hands solvable only through fractional intermediate values
  3. Solvability against targets 1..100
  4. Operator usage (+, -, *, /)
  5. Solution complexity (parenthesis pairs and expression-tree depth)
  6. Effect of card range and repeated cards
  7. Solver computational cost

Hand weighting (--bobot option):
  dek      each value has 4 physical cards (52-card deck), so hands with
           distinct values occur more often. This is the default.
  seragam  every value combination is equally likely (suits cards drawn
           uniformly with replacement).

Usage:
    python3 analisis/analisis24.py
    python3 analisis/analisis24.py --bobot seragam --maks 9 --folder hasil/hasil_seragam
    python3 analisis/analisis24.py --tanpa-grafik
    python3 analisis/analisis24.py --jobs 4

Percentages in the output are weighted, except analysis 7 (solver cost), which
is computed per hand type without weights.
"""
import argparse
import contextlib
import csv
import io
import operator
import os
import time
from collections import Counter, namedtuple
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from fractions import Fraction
from functools import lru_cache, partial
from itertools import combinations, combinations_with_replacement
from math import comb, prod

OPERATOR = "+-*/"
HITUNG = {"+": operator.add, "-": operator.sub, "*": operator.mul, "/": operator.truediv}
NAMA_POLA = {(1, 1, 1, 1): "semua beda", (2, 1, 1): "satu pasang",
             (2, 2): "dua pasang", (3, 1): "tiga kembar", (4,): "empat kembar"}

# Canonical (strict) form of a node, used to count unique solutions.
# Each node is a sign times a non-negative body. + and - chains become one
# sum, * and / chains one product. Dividing by 1 equals multiplying by 1,
# subtracting 0 equals adding 0, and sign pairs cancel, so
# (a-b)*(c-d) equals (b-a)*(d-c).
# A form is (sign, kind, upper, lower, text). kind is "" (number), "+" or "*".
# upper/lower hold (text, neutral) items: added/subtracted terms of a sum, or
# numerator/denominator factors of a product. neutral marks a 0 term or 1 factor.

# value, op, operands, text, frac (tree contains a non-integer value), tree depth,
# canonical form
Node = namedtuple("Node", "nilai op operand teks frac kedalaman kanon")


def bentuk_angka(x):
    """Canonical form of a single card."""
    return 1, "", (), (), str(x)


def bentuk(op, x, y, nilai):
    """Canonical form of `x op y`, whose value is `nilai`."""
    jenis = "+" if op in "+-" else "*"
    atas, bawah, tanda = [], [], 1
    for anak, balik in ((x, False), (y, op in "-/")):
        s, k, a, b, teks = anak.kanon
        if jenis == "+":
            if anak.nilai != 0 and (s < 0) != balik:
                balik = True
            elif anak.nilai != 0:
                balik = False
        else:
            tanda *= s
        if k == jenis:
            atas += b if balik else a
            bawah += a if balik else b
        else:
            netral = anak.nilai == 0 if jenis == "+" else abs(anak.nilai) == 1
            (bawah if balik else atas).append((f"({teks})" if k else teks, netral))
    atas += [t for t in bawah if t[1]]
    bawah = [t for t in bawah if not t[1]]
    atas.sort()
    bawah.sort()

    def tulis(a, b):
        sambung, lawan = (" + ", " - ") if jenis == "+" else (" * ", " / ")
        return sambung.join(t for t, _ in a) + "".join(lawan + t for t, _ in b)

    if jenis == "+":
        if nilai < 0:
            atas, bawah, tanda = bawah, atas, -1
        elif nilai == 0 and tulis(bawah, atas) < tulis(atas, bawah) and bawah:
            atas, bawah = bawah, atas
    elif nilai == 0:
        tanda = 1
    return tanda, jenis, tuple(atas), tuple(bawah), tulis(atas, bawah)


# ============================================================ SOLVER ========
def kurung(n):
    """Return the node text, wrapped in parentheses unless it is a single number."""
    return n.teks if n.op is None else f"({n.teks})"


def gabung(op, x, y):
    """Combine nodes `x` and `y` with operator `op` and return a new Node.

    For + and *, operands are flattened and sorted (commutative and
    associative) so equivalent expressions produce the same text. The node
    records `frac` (a non-integer value appears in its tree) and `kedalaman`
    (tree depth). Returns None on division by zero.
    """
    if op in "+*":
        anak = tuple(sorted((p for t in (x, y) for p in (t.operand if t.op == op else (t,))),
                            key=lambda t: t.teks))
        nilai = sum(t.nilai for t in anak) if op == "+" else prod(t.nilai for t in anak)
        teks = f" {op} ".join(map(kurung, anak))
    else:
        if op == "/" and y.nilai == 0:
            return None
        anak = (x, y)
        nilai = x.nilai - y.nilai if op == "-" else x.nilai / y.nilai
        teks = f"{kurung(x)} {op} {kurung(y)}"
    frac = nilai.denominator != 1 or any(t.frac for t in anak)
    return Node(nilai, op, anak, teks, frac, 1 + max(t.kedalaman for t in anak),
                bentuk(op, x, y, nilai))


def solve24(kartu, target=24):
    """Find all expressions over `kartu` that evaluate to `target`.

    Returns (list of solution Nodes with distinct text, sorted list of unique
    canonical solutions, number of recursive calls).
    """
    hasil, unik, panggilan = {}, set(), 0

    def rek(items):
        nonlocal panggilan
        panggilan += 1
        if len(items) == 1:
            if items[0].nilai == target:
                hasil[items[0].teks] = items[0]
                s, _, _, _, teks = items[0].kanon
                unik.add(teks if s > 0 else f"-({teks})")
            return
        for i, j in combinations(range(len(items)), 2):
            a, b = items[i], items[j]
            sisa = [t for k, t in enumerate(items) if k not in (i, j)]
            for op, x, y in (("+", a, b), ("*", a, b), ("-", a, b),
                             ("-", b, a), ("/", a, b), ("/", b, a)):
                if len(items) == 2:
                    # Last level: check the value first; build the node only on a hit.
                    if op == "/" and y.nilai == 0:
                        continue
                    if HITUNG[op](x.nilai, y.nilai) != target:
                        panggilan += 1
                        continue
                if (n := gabung(op, x, y)) is not None:
                    rek(sisa + [n])

    rek([Node(Fraction(x), None, (), str(x), False, 0, bentuk_angka(x)) for x in kartu])
    return list(hasil.values()), sorted(unik), panggilan


@lru_cache(maxsize=None)
def terjangkau(items):
    """Return the set of all values reachable from `items` (sorted tuple of Fractions).

    Faster than `solve24` because it does not build expression text; used to
    check many targets at once.
    """
    if len(items) == 1:
        return frozenset(items)
    hasil = set()
    for i, j in combinations(range(len(items)), 2):
        a, b = items[i], items[j]
        sisa = [t for k, t in enumerate(items) if k not in (i, j)]
        kandidat = {a + b, a * b, a - b, b - a}
        if b != 0:
            kandidat.add(a / b)
        if a != 0:
            kandidat.add(b / a)
        for n in kandidat:
            hasil |= terjangkau(tuple(sorted(sisa + [n])))
    return frozenset(hasil)


# ============================================================ DATA & WEIGHTING
@dataclass
class Tangan:
    """One four-card combination with its solver results and weight.

    Attributes: kartu (tuple of values), bobot (number of physical hands, or 1),
    solusi (list of Nodes), unik (unique canonical solutions), waktu (seconds), panggilan (solver recursion count).
    """
    kartu: tuple
    bobot: int
    solusi: list
    unik: list
    waktu: float
    panggilan: int

    @property
    def solvable(self):
        """True if there is at least one solution."""
        return bool(self.solusi)

    @property
    def hanya_pecahan(self):
        """True if solvable and every solution passes through a non-integer value."""
        return self.solvable and all(s.frac for s in self.solusi)

    @property
    def kurung_min(self):
        """Fewest parenthesis pairs among the solutions (solvable hands only)."""
        return min(s.teks.count("(") for s in self.solusi)

    @property
    def kedalaman_min(self):
        """Smallest tree depth among the solutions (solvable hands only)."""
        return min(s.kedalaman for s in self.solusi)

    @property
    def pola(self):
        """Name of the repeat pattern: all different, one pair, two pairs, etc."""
        return NAMA_POLA[tuple(sorted(Counter(self.kartu).values(), reverse=True))]


def bobot_dek(kartu):
    """Number of physical hands from a 52-card deck with values `kartu`.

    Product of C(4, m) over each value that appears m times. Examples:
    (1,2,3,4) -> 256, (3,3,8,8) -> 36, (1,1,1,1) -> 1.
    """
    return prod(comb(4, m) for m in Counter(kartu).values())


def semua_tangan(maks=13, bobot="dek"):
    """List of (kartu, bobot) for all hands with values 1..maks.

    Repeated values are allowed and order is ignored. `bobot` is "dek" or "seragam".
    """
    fungsi = bobot_dek if bobot == "dek" else (lambda kartu: 1)
    return [(k, fungsi(k)) for k in combinations_with_replacement(range(1, maks + 1), 4)]


def selesaikan(jenis, target=24, ringkas=False):
    """Solve one (kartu, bobot) pair and return a `Tangan`.

    With `ringkas`, drop the subtrees of the solutions so that the result is
    cheap to send between processes.
    """
    kartu, bobot = jenis
    t0 = time.perf_counter()
    solusi, unik, panggilan = solve24(kartu, target)
    waktu = time.perf_counter() - t0
    if ringkas:
        solusi = [s._replace(operand=(), kanon=None) for s in solusi]
    return Tangan(kartu, bobot, solusi, unik, waktu, panggilan)


def kumpulkan_data(daftar, target=24, jobs=1):
    """Solve every hand in `daftar`, using `jobs` processes. Order is kept."""
    if jobs <= 1:
        return [selesaikan(j, target) for j in daftar]
    with ProcessPoolExecutor(max_workers=jobs) as pool:
        return list(pool.map(partial(selesaikan, target=target, ringkas=True), daftar, chunksize=8))


def persen(bagian, total):
    """Percentage of `bagian` out of `total` (0 if total is zero)."""
    return 100 * bagian / total if total else 0.0


def bobot_total(data):
    """Sum of the weights of all hands in `data`."""
    return sum(t.bobot for t in data)


# ======================================================== SEVEN ANALYSES ====
def analisis_kesulitan(data):
    """(1) Distribution of the number of unique solutions per hand.

    Returns (Counter of solution count -> weight, list of hands with exactly
    one solution, i.e. the hardest hands).
    """
    dist = Counter()
    for t in data:
        dist[len(t.unik)] += t.bobot
    tersulit = [t.kartu for t in data if len(t.unik) == 1]
    return dist, tersulit


def analisis_pecahan(data):
    """(2) Solvable hands whose solutions ALL pass through a non-integer value.

    Returns (list of fraction-only hands, dict card value -> percentage of
    solvable hands containing that card that are fraction-only).
    """
    ok = [t for t in data if t.solvable]
    hanya = [t.kartu for t in ok if t.hanya_pecahan]
    maks = max(max(t.kartu) for t in data)
    rasio = {}
    for v in range(1, maks + 1):
        punya = [t for t in ok if v in t.kartu]
        rasio[v] = persen(bobot_total([t for t in punya if t.hanya_pecahan]), bobot_total(punya))
    return hanya, rasio


def analisis_target(daftar, targets=range(1, 101)):
    """(3) Weighted percentage of hands that are solvable for each target.

    `daftar` is the result of `semua_tangan`. Returns a dict target -> percent.
    """
    hitung = Counter()
    for kartu, bobot in daftar:
        nilai = terjangkau(tuple(sorted(Fraction(x) for x in kartu)))
        for tg in targets:
            if Fraction(tg) in nilai:
                hitung[tg] += bobot
    terjangkau.cache_clear()
    total = sum(b for _, b in daftar)
    return {tg: persen(hitung[tg], total) for tg in targets}


def analisis_operator(data):
    """(4) Operator usage across unique solution expressions.

    Returns (pemakaian: Counter operator -> weighted occurrences,
    bisa_tanpa: weight of hands solvable without that operator,
    wajib: weight of hands that must use it, total weight of solvable hands).
    """
    ok = [t for t in data if t.solvable]
    pemakaian, bisa_tanpa, wajib = Counter(), Counter(), Counter()
    for t in ok:
        for op in OPERATOR:
            token = f" {op} "
            pemakaian[op] += t.bobot * sum(s.count(token) for s in t.unik)
            if any(token not in s.teks for s in t.solusi):
                bisa_tanpa[op] += t.bobot
            else:
                wajib[op] += t.bobot
    return pemakaian, bisa_tanpa, wajib, bobot_total(ok)


def analisis_kompleksitas(data):
    """(5) Complexity of the simplest solution of each solvable hand.

    Returns (Counter of minimum parenthesis pairs -> weight, Counter of minimum
    tree depth -> weight). Depth: a number = 0, each operator level adds 1
    (consecutive + or * are flattened).
    """
    kurung_min, dalam_min = Counter(), Counter()
    for t in data:
        if t.solvable:
            kurung_min[t.kurung_min] += t.bobot
            dalam_min[t.kedalaman_min] += t.bobot
    return kurung_min, dalam_min


def analisis_jangkauan(data):
    """(6) Solvable percentage by card range and by repeat pattern.

    Returns (dict max card -> solvable percent for 9, 10 and 13 where present
    in the data, dict pattern -> (percent of all hands, solvable percent)).
    """
    maks_data = max(max(t.kartu) for t in data)
    per_jangkauan = {}
    for n in (9, 10, 13):
        if n <= maks_data:
            sub = [t for t in data if max(t.kartu) <= n]
            per_jangkauan[n] = persen(bobot_total([t for t in sub if t.solvable]), bobot_total(sub))
    total = bobot_total(data)
    per_pola = {}
    for pola in NAMA_POLA.values():
        sub = [t for t in data if t.pola == pola]
        per_pola[pola] = (persen(bobot_total(sub), total),
                          persen(bobot_total([t for t in sub if t.solvable]), bobot_total(sub)))
    return per_jangkauan, per_pola


def analisis_komputasi(data):
    """(7) Solver computational cost per hand type (unweighted).

    Returns a dict for the groups 'solvable', 'tidak solvable' (unsolvable) and
    'semua' (all); each group holds the mean time (ms), maximum time (ms) and
    mean number of recursive calls.
    """
    def ringkas(sub):
        if not sub:
            return {"waktu_rata_ms": 0, "waktu_maks_ms": 0, "panggilan_rata": 0}
        w = [t.waktu * 1000 for t in sub]
        return {"waktu_rata_ms": sum(w) / len(w), "waktu_maks_ms": max(w),
                "panggilan_rata": sum(t.panggilan for t in sub) / len(sub)}
    return {"solvable": ringkas([t for t in data if t.solvable]),
            "tidak solvable": ringkas([t for t in data if not t.solvable]),
            "semua": ringkas(data)}


def jalankan_analisis(data, daftar):
    """Run all seven analyses and return the results in one dict."""
    dist, tersulit = analisis_kesulitan(data)
    pecahan, rasio = analisis_pecahan(data)
    return {"dist": dist, "tersulit": tersulit, "pecahan": pecahan, "rasio_pecahan": rasio,
            "target": analisis_target(daftar), "operator": analisis_operator(data),
            "kompleksitas": analisis_kompleksitas(data), "jangkauan": analisis_jangkauan(data),
            "komputasi": analisis_komputasi(data)}


# ============================================================== OUTPUT =======
def cetak_ringkasan(h, data, target):
    """Print a text summary of the seven analyses to the terminal."""
    total = bobot_total(data)
    ok = [t for t in data if t.solvable]
    bobot_ok = bobot_total(ok)
    print(f"Jenis kombinasi kartu: {len(data)} | solvable untuk {target}: {len(ok)} jenis; "
          f"berbobot {persen(bobot_ok, total):.1f}%")

    dist = h["dist"]
    print("\n[1] Kesulitan")
    print(f"  kombinasi kartu dengan tepat 1 solusi: {len(h['tersulit'])} jenis, "
          f"{persen(dist[1], bobot_ok):.1f}% dari kombinasi solvable")
    rata = sum(k * v for k, v in dist.items()) / bobot_ok if bobot_ok else 0.0
    print(f"  rata-rata solusi per kombinasi solvable: {rata:.1f}; maksimum: {max(dist)}")

    rasio = h["rasio_pecahan"]
    print("\n[2] Hanya lewat pecahan")
    print(f"  {len(h['pecahan'])} jenis kombinasi kartu, "
          f"{persen(bobot_total([t for t in ok if t.hanya_pecahan]), bobot_ok):.1f}% dari kombinasi solvable")
    tinggi = sorted(rasio, key=rasio.get, reverse=True)[:3]
    print("  kartu dengan porsi tertinggi:", ", ".join(f"{v} ({rasio[v]:.1f}%)" for v in tinggi))

    tg = h["target"]
    urut = sorted(tg, key=tg.get, reverse=True)
    print("\n[3] Target 1-100")
    if target in tg:
        print(f"  target {target}: {tg[target]:.1f}% (peringkat {urut.index(target) + 1} dari {len(tg)})")
    print("  tertinggi:", ", ".join(f"{t} ({tg[t]:.1f}%)" for t in urut[:5]))
    print("  terendah :", ", ".join(f"{t} ({tg[t]:.1f}%)" for t in urut[-5:]))

    pemakaian, bisa_tanpa, wajib, n = h["operator"]
    jumlah_pakai = sum(pemakaian.values())
    print("\n[4] Operator (porsi pemakaian | bisa tanpa | wajib, dari kombinasi solvable)")
    for op in OPERATOR:
        print(f"  {op}: {persen(pemakaian[op], jumlah_pakai):5.1f}% | "
              f"{persen(bisa_tanpa[op], n):5.1f}% | {persen(wajib[op], n):5.1f}%")

    kur, dal = h["kompleksitas"]
    print("\n[5] Kompleksitas (solusi paling sederhana, % kombinasi solvable)")
    print("  pasang kurung minimum:", {k: f"{persen(v, n):.1f}%" for k, v in sorted(kur.items())})
    print("  kedalaman minimum    :", {k: f"{persen(v, n):.1f}%" for k, v in sorted(dal.items())})

    per_j, per_p = h["jangkauan"]
    print("\n[6] Jangkauan & kartu kembar")
    print("  jangkauan:", ", ".join(f"1-{m}: {v:.1f}%" for m, v in per_j.items()))
    print("  pola     :", ", ".join(f"{p}: {s:.1f}% solvable (muncul {m:.2f}%)"
                                    for p, (m, s) in per_p.items()))

    print("\n[7] Komputasi (per jenis kombinasi kartu, tanpa bobot)")
    for nama, v in h["komputasi"].items():
        print(f"  {nama:<15} rata-rata {v['waktu_rata_ms']:.2f} ms, maks {v['waktu_maks_ms']:.2f} ms, "
              f"panggilan rata-rata {v['panggilan_rata']:.0f}")


def simpan_csv(data, path):
    """Save a per-hand-type summary to CSV for further analysis."""
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["tangan", "bobot", "jumlah_solusi", "hanya_pecahan", "kurung_min",
                    "kedalaman_min", "waktu_ms", "panggilan"])
        for t in data:
            w.writerow([" ".join(map(str, t.kartu)), t.bobot, len(t.unik), int(t.hanya_pecahan),
                        t.kurung_min if t.solvable else "", t.kedalaman_min if t.solvable else "",
                        round(t.waktu * 1000, 3), t.panggilan])


def buat_grafik(h, data, folder, target=24):
    """Create 7 PNG charts in `folder` from analysis results `h` (needs matplotlib).

    `target` is the main target, highlighted on chart 3.
    """
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    def simpan(fig, nama):
        fig.tight_layout()
        fig.savefig(os.path.join(folder, nama), dpi=130)
        plt.close(fig)

    total = bobot_total(data)
    pemakaian, _, wajib, n = h["operator"]
    kur, dal = h["kompleksitas"]
    per_j, per_p = h["jangkauan"]
    k = h["komputasi"]

    fig, ax = plt.subplots(figsize=(8, 4))
    ks = sorted(h["dist"])
    ax.bar(ks, [persen(h["dist"][x], total) for x in ks])
    ax.set(title="1. Jumlah solusi unik per kombinasi kartu", xlabel="Jumlah solusi", ylabel="% kombinasi")
    simpan(fig, "1_kesulitan.png")

    fig, ax = plt.subplots(figsize=(8, 4))
    ax.bar(list(h["rasio_pecahan"]), list(h["rasio_pecahan"].values()))
    ax.set(title="2. % kombinasi solvable yang hanya lewat pecahan, per kartu",
           xlabel="Nilai kartu", ylabel="%")
    simpan(fig, "2_pecahan.png")

    fig, ax = plt.subplots(figsize=(9, 4))
    ax.plot(list(h["target"]), list(h["target"].values()))
    if target in h["target"]:
        ax.scatter([target], [h["target"][target]], color="red", zorder=3, label=str(target))
        ax.legend()
    ax.set(title="3. % kombinasi solvable menurut target", xlabel="Target", ylabel="%")
    simpan(fig, "3_target.png")

    fig, (a1, a2) = plt.subplots(1, 2, figsize=(9, 4))
    a1.bar(list(OPERATOR), [persen(pemakaian[o], sum(pemakaian.values())) for o in OPERATOR])
    a1.set(title="4a. Porsi pemakaian operator", ylabel="%")
    a2.bar(list(OPERATOR), [persen(wajib[o], n) for o in OPERATOR])
    a2.set(title="4b. % kombinasi yang WAJIB memakainya", ylabel="%")
    simpan(fig, "4_operator.png")

    fig, (a1, a2) = plt.subplots(1, 2, figsize=(9, 4))
    a1.bar(sorted(kur), [persen(kur[x], n) for x in sorted(kur)])
    a1.set(title="5a. Pasang kurung minimum", xlabel="Pasang kurung", ylabel="% kombinasi solvable")
    a2.bar(sorted(dal), [persen(dal[x], n) for x in sorted(dal)])
    a2.set(title="5b. Kedalaman pohon minimum", xlabel="Kedalaman", ylabel="% kombinasi solvable")
    simpan(fig, "5_kompleksitas.png")

    fig, (a1, a2) = plt.subplots(1, 2, figsize=(10, 4))
    a1.bar([f"1-{m}" for m in per_j], list(per_j.values()))
    a1.set(title="6a. % solvable menurut jangkauan kartu", ylabel="%")
    a2.bar(list(per_p), [v[1] for v in per_p.values()])
    a2.set(title="6b. % solvable menurut pola kartu kembar", ylabel="%")
    a2.tick_params(axis="x", rotation=20)
    simpan(fig, "6_jangkauan.png")

    nama = ["solvable", "tidak solvable"]
    fig, (a1, a2) = plt.subplots(1, 2, figsize=(8, 4))
    a1.bar(nama, [k[x]["waktu_rata_ms"] for x in nama])
    a1.set(title="7a. Waktu rata-rata per kombinasi kartu", ylabel="ms")
    a2.bar(nama, [k[x]["panggilan_rata"] for x in nama])
    a2.set(title="7b. Panggilan rekursi rata-rata", ylabel="Panggilan")
    simpan(fig, "7_komputasi.png")


def main():
    """Parse arguments, run the analyses, print the summary, save CSV and charts."""
    ap = argparse.ArgumentParser(description="Analisis permainan 24")
    ap.add_argument("--maks", type=int, default=13, help="nilai kartu tertinggi (default 13)")
    ap.add_argument("--target", type=int, default=24, help="target utama (default 24)")
    ap.add_argument("--bobot", choices=["dek", "seragam"], default="dek",
                    help="pembobotan kombinasi kartu (default dek)")
    ap.add_argument("--folder", default="hasil/hasil_py", help="folder keluaran (default hasil/hasil_py)")
    ap.add_argument("--jobs", type=int, default=1, help="jumlah proses (default 1)")
    ap.add_argument("--tanpa-grafik", action="store_true", help="lewati pembuatan grafik")
    a = ap.parse_args()
    if not 1 <= a.maks <= 100:
        ap.error("--maks must be between 1 and 100")
    if a.jobs < 1:
        ap.error("--jobs must be at least 1")

    os.makedirs(a.folder, exist_ok=True)
    daftar = semua_tangan(a.maks, a.bobot)
    data = kumpulkan_data(daftar, a.target, a.jobs)
    hasil = jalankan_analisis(data, daftar)

    buffer = io.StringIO()
    with contextlib.redirect_stdout(buffer):
        print(f"Pembobotan: {a.bobot} | kartu 1-{a.maks}")
        cetak_ringkasan(hasil, data, a.target)
    print(buffer.getvalue(), end="")
    with open(os.path.join(a.folder, "ringkasan_py.txt"), "w", encoding="utf-8") as f:
        f.write(buffer.getvalue())
    simpan_csv(data, os.path.join(a.folder, "tangan.csv"))
    if not a.tanpa_grafik:
        buat_grafik(hasil, data, a.folder, a.target)
    print(f"\nHasil disimpan di folder '{a.folder}'.")


if __name__ == "__main__":
    main()