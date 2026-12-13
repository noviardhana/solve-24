from fractions import Fraction
from collections import namedtuple
from itertools import combinations
from math import prod

Node = namedtuple("Node", "nilai op operand teks")
PETA = {"A": 1, "J": 11, "Q": 12, "K": 13}


def kurung(n):
    """Kembalikan teks node, diberi tanda kurung jika bukan angka tunggal."""
    return n.teks if n.op is None and not n.teks.startswith("-") else f"({n.teks})"


def gabung(op, x, y):
    """Gabungkan dua node dengan operator `op`, hasilnya Node baru.

    Untuk + dan *, operand diratakan dan diurutkan agar a+b sama dengan b+a
    dan (a+b)+c sama dengan a+(b+c). Mengembalikan None jika pembagian dengan nol.
    """
    if op in "+*":
        bagian = sorted((p for t in (x, y) for p in (t.operand if t.op == op else (t,))),
                        key=lambda t: t.teks)
        nilai = sum(t.nilai for t in bagian) if op == "+" else prod(t.nilai for t in bagian)
        return Node(nilai, op, tuple(bagian), f" {op} ".join(map(kurung, bagian)))
    if op == "/" and y.nilai == 0:
        return None
    nilai = x.nilai - y.nilai if op == "-" else x.nilai / y.nilai
    return Node(nilai, op, (x, y), f"{kurung(x)} {op} {kurung(y)}")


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
        return [(-tanda, b._replace(nilai=-b.nilai, neg=False))]
    return [(tanda, b)]


def _faktor(b, pangkat):
    """(faktor-faktor, tanda terbalik?) yang disumbangkan `b` ke sebuah rantai */."""
    if b.jenis == "P":
        return [(pangkat * e, t) for e, t in b.bagian], b.neg
    if b.jenis == "S" and b.nilai <= 0:
        balik = _rangkai("S", -b.nilai, [(1 if t.nilai == 0 else -s, t) for s, t in b.bagian], "+-")
        if b.nilai < 0 or balik.kunci < b.kunci:
            return [(pangkat, balik)], True
    return [(pangkat, b)], False


def bentuk(n):
    """Bentuk kanonik dari node ekspresi."""
    if n.op in ("+", "-"):
        suku = []
        for i, t in enumerate(n.operand):
            suku += _suku(bentuk(t), -1 if n.op == "-" and i else 1)
        return _rangkai("S", n.nilai, [(1 if t.nilai == 0 else s, t) for s, t in suku], "+-")
    if n.op in ("*", "/"):
        faktor, neg = [], False
        for i, t in enumerate(n.operand):
            f, balik = _faktor(bentuk(t), -1 if n.op == "/" and i else 1)
            faktor += f
            neg ^= balik
        return _rangkai("P", n.nilai, [(1 if t.nilai == 1 else e, t) for e, t in faktor], "*/",
                        neg and n.nilai != 0)
    return Bentuk("a", n.nilai, n.teks, (), False)


def kunci_unik_dari(b):
    return ("-" if b.neg else "") + b.kunci


def solve24(nums, target=24):
    """Kembalikan daftar terurut ekspresi unik dari `nums` yang bernilai `target`.

    Pada setiap langkah, dua angka dipilih lalu digabung dengan semua operator
    (urutan terbalik dicoba untuk - dan /), sampai tersisa satu nilai.
    """
    hasil = {}  # bentuk kanonik -> teks terpendek

    def rek(items):
        if len(items) == 1:
            if items[0].nilai == target:
                teks, k = items[0].teks, kunci_unik_dari(bentuk(items[0]))
                if k not in hasil or (len(teks), teks) < (len(hasil[k]), hasil[k]):
                    hasil[k] = teks
            return
        for i, j in combinations(range(len(items)), 2):
            a, b = items[i], items[j]
            sisa = [t for k, t in enumerate(items) if k not in (i, j)]
            for op, x, y in (("+", a, b), ("*", a, b), ("-", a, b),
                             ("-", b, a), ("/", a, b), ("/", b, a)):
                if (n := gabung(op, x, y)) is not None:
                    rek(sisa + [n])

    rek([Node(Fraction(x), None, (), str(x)) for x in nums])
    return sorted(hasil.values())


def proses(teks):
    """Validasi satu baris input, cari solusinya, lalu cetak hasilnya."""
    try:
        angka = [PETA.get(x.upper()) or int(x) for x in teks.split()]
        if len(angka) != 4:
            raise ValueError
    except ValueError:
        print("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).")
        return
    solusi = solve24(angka)
    print(f"Ditemukan {len(solusi)} solusi unik:" if solusi else "Tidak ada solusi.")
    for s in solusi:
        print(f"  {s} = 24")


if __name__ == "__main__":
    try:
        while True:
            proses(input("Masukkan 4 angka (spasi): "))
            if input("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ").lower().startswith("q"):
                break
            print()
    except (EOFError, KeyboardInterrupt):
        print()
