"""Solver permainan 24 dengan operator yang diperluas.

Operator biner : tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor,
                 dan (bitwise AND), atau (bitwise OR), gabung (penyambungan angka)
Operator unary : faktorial, akar (akar kuadrat), floor, ceil

Kelompok siap pakai: DASAR (empat operasi biasa) dan SEMUA (semuanya).

Aturan dan batasan (agar hasil tetap eksak dan pencarian terkendali):
  - Semua nilai berupa pecahan (p, q) bilangan bulat, jadi pembagian selalu eksak.
  - pangkat: eksponen harus bilangan bulat, |eksponen| <= MAKS_EKSPONEN; a^1 dan
    1^b dilewati karena hanya mengulang nilai yang sama.
  - modulo, fpb, kpk, xor, dan, atau: operand harus bilangan bulat >= 0
    (fpb dan kpk >= 1, modulo dengan pembagi > 0).
  - faktorial: bilangan bulat 3..MAKS_FAKTORIAL (0!, 1!, 2! hanya mengulang nilai).
  - akar: hanya jika hasilnya rasional (kuadrat sempurna); 0 dan 1 dilewati.
  - floor dan ceil: hanya berguna pada nilai non-bulat.
  - gabung: hanya untuk kartu asli (atau hasil gabungan kartu), mis. 1 dan 2
    menjadi 12 atau 21. Pada teks, angka gabungan ditulis seperti angka biasa.
  - Operator unary tidak ditumpuk (tidak ada akar dari faktorial dan sebagainya).
  - Nilai antara dengan |nilai| > BATAS_NILAI dibuang.

Tanpa kartu di argumen, program berjalan interaktif: setelah hasil keluar, tekan
Enter untuk input lagi atau ketik q untuk keluar.

Pemakaian:
    python3 solve24.py                           # tanya 4 angka, semua operator
    python3 solve24.py 8 8 3 3 --operator dasar
    python3 solve24.py 1 1 1 4 --operator tambah kurang kali bagi faktorial
    python3 solve24.py A Q K 8 --tampil 50 --maks-solusi 0
"""
import argparse
from collections import namedtuple
from itertools import combinations, product
from math import factorial, gcd, isqrt, lcm, log10

Node = namedtuple("Node", "nilai op operand teks")

BINER = ("tambah", "kurang", "kali", "bagi", "pangkat", "modulo",
         "fpb", "kpk", "xor", "dan", "atau", "gabung")
UNARY = ("faktorial", "akar", "floor", "ceil")
DASAR = ("tambah", "kurang", "kali", "bagi")
SEMUA = BINER + UNARY

SIMBOL = {"tambah": "+", "kurang": "-", "kali": "*", "bagi": "/", "pangkat": "^",
          "modulo": "%", "xor": "xor", "dan": "&", "atau": "|"}
KOMUTATIF_ASOSIATIF = {"tambah", "kali", "fpb", "kpk", "xor", "dan", "atau"}
ATOMIK = {None, "gabung", "faktorial", "akar", "floor", "ceil", "fpb", "kpk"}
PETA = {"A": 1, "J": 11, "Q": 12, "K": 13}

BATAS_NILAI = 10 ** 7
MAKS_EKSPONEN = 10
MAKS_FAKTORIAL = 10


class _Cukup(Exception):
    """Dipakai internal untuk menghentikan pencarian saat batas solusi tercapai."""


# ------------------------------------------------------------ operasi nilai ---
# Nilai disimpan sebagai tuple (p, q) yang sudah disederhanakan, dengan q > 0.
def pecahan(p, q):
    """Sederhanakan p/q; q tidak boleh 0."""
    if q != 1:
        g = gcd(p, q)
        if q < 0:
            g = -g
        p //= g
        q //= g
    return p, q


def terlalu_besar(v):
    return abs(v[0]) > BATAS_NILAI * v[1]


def hitung_pangkat(a, b):
    """Hitung a^b sesuai batasan modul; None jika tidak diizinkan."""
    p, q = a
    e, penyebut = b
    if penyebut != 1 or p == q or abs(e) > MAKS_EKSPONEN or e == 1 or (p == 0 and e <= 0):
        return None
    if p != 0 and e * log10(abs(p / q)) > log10(BATAS_NILAI):
        return None
    return (p ** e, q ** e) if e >= 0 else pecahan(q ** -e, p ** -e)


def hitung_biner(op, a, b):
    """Hitung `a op b`; None jika tidak valid."""
    p, q = a
    r, s = b
    if op == "tambah":
        return pecahan(p * s + r * q, q * s)
    if op == "kurang":
        return pecahan(p * s - r * q, q * s)
    if op == "kali":
        return pecahan(p * r, q * s)
    if op == "bagi":
        return pecahan(p * s, q * r) if r else None
    if op == "pangkat":
        return hitung_pangkat(a, b)
    if q != 1 or s != 1 or p < 0 or r < 0:
        return None
    if op == "modulo":
        return (p % r, 1) if r else None
    if op == "fpb":
        return (gcd(p, r), 1) if p and r else None
    if op == "kpk":
        return (lcm(p, r), 1) if p and r else None
    if op == "xor":
        return p ^ r, 1
    if op == "dan":
        return p & r, 1
    return p | r, 1


def hitung_unary(op, a):
    """Hitung operator unary `op` pada `a`; None jika tidak valid atau sepele."""
    p, q = a
    if op == "faktorial":
        if q == 1 and 3 <= p <= MAKS_FAKTORIAL:
            return factorial(p), 1
    elif op == "akar":
        if p > 0 and p != q:
            rn, rd = isqrt(p), isqrt(q)
            if rn * rn == p and rd * rd == q:
                return rn, rd
    elif q != 1:
        return p // q + (op == "ceil"), 1
    return None


# ---------------------------------------------------------------- node ---------
def kurung(n):
    """Teks node, diberi kurung jika bukan bentuk atomik atau berupa angka negatif."""
    return n.teks if n.op in ATOMIK and not n.teks.startswith("-") else f"({n.teks})"


def gabung(op, x, y):
    """Gabungkan node `x` dan `y` dengan operator biner `op`; None jika tidak valid.

    Operator komutatif sekaligus asosiatif diratakan dan diurutkan agar ekspresi
    setara (a+b dan b+a, (a+b)+c dan a+(b+c)) memiliki teks yang sama.
    """
    if op == "gabung":
        if x.op not in (None, "gabung") or y.op not in (None, "gabung") or y.teks.startswith("-"):
            return None
        nilai = int(x.teks + y.teks)
        return Node((nilai, 1), "gabung", (x, y), x.teks + y.teks) if nilai <= BATAS_NILAI else None

    nilai = hitung_biner(op, x.nilai, y.nilai)
    if nilai is None or terlalu_besar(nilai):
        return None
    if op in KOMUTATIF_ASOSIATIF:
        anak = tuple(sorted((p for t in (x, y) for p in (t.operand if t.op == op else (t,))),
                            key=lambda t: t.teks))
        if op in ("fpb", "kpk"):
            teks = f"{op}({', '.join(t.teks for t in anak)})"
        else:
            teks = f" {SIMBOL[op]} ".join(map(kurung, anak))
    else:
        anak = (x, y)
        teks = f"{kurung(x)} {SIMBOL[op]} {kurung(y)}"
    return Node(nilai, op, anak, teks)


def varian(n, unary):
    """Kembalikan `n` beserta variannya setelah dikenai satu operator unary.

    Node yang sudah berupa hasil unary tidak ditumpuk lagi.
    """
    hasil = [n]
    if n.op in UNARY:
        return hasil
    for op in unary:
        nilai = hitung_unary(op, n.nilai)
        if nilai is not None and not terlalu_besar(nilai):
            teks = kurung(n) + "!" if op == "faktorial" else f"{'sqrt' if op == 'akar' else op}({n.teks})"
            hasil.append(Node(nilai, op, (n,), teks))
    return hasil


# ------------------------------------------------------------- bentuk unik ---
# Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
# rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
# negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
Bentuk = namedtuple("Bentuk", "jenis nilai kunci bagian neg")


def _rangkai(jenis, nilai, bagian, simbol, neg=False):
    bagian = tuple(sorted(bagian, key=lambda p: (-p[0], p[1].kunci)))
    isi = "".join(simbol[arah < 0] + t.kunci for arah, t in bagian)
    return Bentuk(jenis, nilai, f"{jenis}({isi})", bagian, neg)


def _suku(b, tanda):
    """Suku-suku yang disumbangkan `b` ke sebuah rantai +/-."""
    if b.jenis == "S":
        return [(tanda * s, t) for s, t in b.bagian]
    if b.neg:
        return [(-tanda, b._replace(nilai=(-b.nilai[0], b.nilai[1]), neg=False))]
    return [(tanda, b)]


def _faktor(b, pangkat):
    """(faktor-faktor, tanda terbalik?) yang disumbangkan `b` ke sebuah rantai */."""
    if b.jenis == "P":
        return [(pangkat * e, t) for e, t in b.bagian], b.neg
    if b.jenis == "S" and b.nilai[0] <= 0:
        p, q = b.nilai
        balik = _rangkai("S", (-p, q), [(1 if t.nilai[0] == 0 else -s, t) for s, t in b.bagian], "+-")
        if p < 0 or balik.kunci < b.kunci:
            return [(pangkat, balik)], True
    return [(pangkat, b)], False


def bentuk(n, cache):
    """Bentuk kanonik dari node ekspresi, disimpan di `cache` menurut teksnya."""
    b = cache.get(n.teks)
    if b is None:
        b = cache[n.teks] = _bentuk(n, cache)
    return b


def _bentuk(n, cache):
    if n.op in ("tambah", "kurang"):
        suku = []
        for i, t in enumerate(n.operand):
            suku += _suku(bentuk(t, cache), -1 if n.op == "kurang" and i else 1)
        return _rangkai("S", n.nilai, [(1 if t.nilai[0] == 0 else s, t) for s, t in suku], "+-")
    if n.op in ("kali", "bagi"):
        faktor, neg = [], False
        for i, t in enumerate(n.operand):
            f, balik = _faktor(bentuk(t, cache), -1 if n.op == "bagi" and i else 1)
            faktor += f
            neg ^= balik
        return _rangkai("P", n.nilai, [(1 if t.nilai[0] == t.nilai[1] else e, t) for e, t in faktor], "*/",
                        neg and n.nilai[0] != 0)
    if n.op is None or n.op == "gabung":
        return Bentuk("a", n.nilai, n.teks, (), False)
    args = [kunci_unik_dari(bentuk(t, cache)) for t in n.operand]
    if n.op in KOMUTATIF_ASOSIATIF:
        args.sort()
    return Bentuk("a", n.nilai, f"{n.op}({','.join(args)})", (), False)


def kunci_unik_dari(b):
    return ("-" if b.neg else "") + b.kunci


# --------------------------------------------------------------- pencarian ----
def solve24(kartu, target=24, operator=SEMUA, maks_solusi=None):
    """Cari ekspresi unik dari `kartu` yang bernilai `target`.

    Hanya operator di daftar yang diizinkan yang dipakai (lihat DASAR, SEMUA).
    Pencarian berhenti setelah batas solusi tercapai (None atau 0 berarti cari semuanya).
    Hasil diurutkan dari yang terpendek.
    """
    biner = [o for o in BINER if o in operator]
    unary = [o for o in UNARY if o in operator]
    hasil = {}  # bentuk kanonik -> teks terpendek
    dilihat = set()
    cache = {}
    # Saringan penggabungan terakhir: nilai bulat yang bisa menjadi target lewat unary.
    asal = set()
    if "faktorial" in unary:
        asal.update(n for n in range(3, MAKS_FAKTORIAL + 1) if factorial(n) == target)
    if "akar" in unary and target > 1:
        asal.add(target * target)
    ada_floor, ada_ceil = "floor" in unary, "ceil" in unary

    def pasangan(a, b):
        for op in biner:
            yield op, a, b
            if op not in KOMUTATIF_ASOSIATIF:
                yield op, b, a

    def layak(op, x, y):
        """Penggabungan terakhir: apakah `x op y` (atau varian unary-nya) bisa bernilai target?"""
        if op == "gabung":
            return True
        nilai = hitung_biner(op, x.nilai, y.nilai)
        if nilai is None:
            return False
        p, q = nilai
        if q == 1:
            return p == target or p in asal
        return (ada_floor and p // q == target) or (ada_ceil and p // q + 1 == target)

    def rek(items):
        if len(items) == 1:
            n = items[0]
            if n.nilai == (target, 1) and n.teks not in dilihat:
                dilihat.add(n.teks)
                k = kunci_unik_dari(bentuk(n, cache))
                if k not in hasil or (len(n.teks), n.teks) < (len(hasil[k]), hasil[k]):
                    hasil[k] = n.teks
                if maks_solusi and len(hasil) >= maks_solusi:
                    raise _Cukup
            return
        for i, j in combinations(range(len(items)), 2):
            sisa = [t for k, t in enumerate(items) if k not in (i, j)]
            for op, x, y in pasangan(items[i], items[j]):
                if not sisa and not layak(op, x, y):
                    continue  # jangan susun teks untuk hasil yang pasti dibuang
                if (n := gabung(op, x, y)) is not None:
                    for v in varian(n, unary):
                        rek(sisa + [v])

    # dict (bukan set) agar urutan pencarian, dan hasil saat dibatasi, selalu sama.
    awal = dict.fromkeys(tuple(sorted(c, key=lambda t: t.teks))
            for c in product(*(varian(Node((k, 1), None, (), str(k)), unary) for k in kartu)))
    try:
        for items in awal:
            rek(list(items))
    except _Cukup:
        pass
    return sorted(hasil.values(), key=lambda t: (len(t), t))


# --------------------------------------------------------------------- CLI ----
def baca_kartu(teks):
    """Ubah daftar teks (angka atau huruf A, J, Q, K) menjadi 4 bilangan bulat."""
    kartu = [PETA.get(x.upper()) or int(x) for x in teks]
    if len(kartu) != 4:
        raise ValueError
    return kartu


def proses(teks, a, operator):
    """Validasi satu set kartu, cari solusinya, lalu cetak hasilnya."""
    try:
        kartu = baca_kartu(teks)
    except ValueError:
        print("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).")
        return

    solusi = solve24(kartu, a.target, operator, a.maks_solusi)
    if not solusi:
        print("Tidak ada solusi.")
        return
    batas = " (pencarian dihentikan di batas)" if a.maks_solusi and len(solusi) >= a.maks_solusi else ""
    print(f"Ditemukan {len(solusi)} solusi unik{batas}; terpendek lebih dulu:")
    for s in solusi[:a.tampil]:
        print(f"  {s} = {a.target}")
    if len(solusi) > a.tampil:
        print(f"  ... dan {len(solusi) - a.tampil} lainnya")


def main():
    """Baca argumen terminal, lalu jalankan sekali atau masuk mode interaktif."""
    ap = argparse.ArgumentParser(description="Solver permainan 24 dengan operator diperluas")
    ap.add_argument("kartu", nargs="*", help="4 kartu (angka atau A, J, Q, K)")
    ap.add_argument("--target", type=int, default=24, help="target (default 24)")
    ap.add_argument("--operator", nargs="+", default=["semua"],
                    help=f"'dasar', 'semua', atau nama operator: {' '.join(SEMUA)}")
    ap.add_argument("--tampil", type=int, default=20, help="jumlah ekspresi yang dicetak")
    ap.add_argument("--maks-solusi", type=int, default=1000,
                    help="berhenti setelah N solusi (default 1000, 0 = tanpa batas)")
    a = ap.parse_args()
    if a.tampil < 0 or a.maks_solusi < 0:
        ap.error("--tampil dan --maks-solusi harus >= 0")

    operator = DASAR if a.operator == ["dasar"] else SEMUA if a.operator == ["semua"] else a.operator
    tidak_dikenal = [o for o in operator if o not in SEMUA]
    if tidak_dikenal:
        print("Operator tidak dikenal:", ", ".join(tidak_dikenal))
        return

    # Dengan kartu di argumen: jalankan sekali, lalu selesai.
    if a.kartu:
        proses(a.kartu, a, operator)
        return

    # Mode interaktif: ulangi sampai pengguna memilih keluar.
    try:
        while True:
            proses(input("Masukkan 4 angka (spasi): ").split(), a, operator)
            if input("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ").lower().startswith("q"):
                break
            print()
    except (EOFError, KeyboardInterrupt):
        print()


if __name__ == "__main__":
    main()
