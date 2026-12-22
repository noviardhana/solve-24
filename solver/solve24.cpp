// Solver permainan 24 dengan operator yang diperluas.
//
// Operator biner : tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor,
//                  dan (bitwise AND), atau (bitwise OR), gabung (penyambungan angka)
// Operator unary : faktorial, akar (akar kuadrat), floor, ceil
//
// Kelompok siap pakai: DASAR (empat operasi biasa) dan SEMUA (semuanya).
//
// Aturan dan batasan (agar hasil tetap eksak dan pencarian terkendali):
//   - Semua nilai berupa pecahan eksak (struct Frac berbasis __int128, butuh g++/clang).
//     Operasi yang meluap (overflow) dianggap tidak valid dan dilewati.
//   - pangkat: eksponen harus bilangan bulat, |eksponen| <= MAKS_EKSPONEN; a^1 dan
//     1^b dilewati karena hanya mengulang nilai yang sama.
//   - modulo, fpb, kpk, xor, dan, atau: operand harus bilangan bulat >= 0
//     (fpb dan kpk >= 1, modulo dengan pembagi > 0).
//   - faktorial: bilangan bulat 3..MAKS_FAKTORIAL (0!, 1!, 2! hanya mengulang nilai).
//   - akar: hanya jika hasilnya rasional (kuadrat sempurna); 0 dan 1 dilewati.
//   - floor dan ceil: hanya berguna pada nilai non-bulat.
//   - gabung: hanya untuk kartu asli (atau hasil gabungan kartu), mis. 1 dan 2
//     menjadi 12 atau 21. Pada teks, angka gabungan ditulis seperti angka biasa.
//   - Operator unary tidak ditumpuk (tidak ada akar dari faktorial dan sebagainya).
//   - Nilai antara dengan |nilai| > BATAS_NILAI dibuang.
//
// Tanpa kartu di argumen, program berjalan interaktif: setelah hasil keluar, tekan
// Enter untuk input lagi atau ketik q untuk keluar.
//
// Kompilasi (C++17) dan pemakaian:
//     g++ -O2 -std=c++17 solve24.cpp -o solve24
//     solve24                                   (tanya 4 angka, semua operator)
//     solve24 8 8 3 3 --operator dasar
//     solve24 1 1 1 4 --operator tambah kurang kali bagi faktorial
//     solve24 A Q K 8 --tampil 50 --maks-solusi 0

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <limits>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <unordered_map>
#include <unordered_set>
#include <vector>

using namespace std;
using i64 = int64_t;
using big = __int128;  // butuh g++ atau clang (tidak didukung MSVC)

// ------------------------------------------------------------- konstanta ------

const vector<string> BINER = {"tambah", "kurang", "kali", "bagi", "pangkat", "modulo",
                              "fpb", "kpk", "xor", "dan", "atau", "gabung"};
const vector<string> UNARY = {"faktorial", "akar", "floor", "ceil"};
const vector<string> DASAR = {"tambah", "kurang", "kali", "bagi"};

const big BATAS_NILAI = 10000000;
const big MAKS_EKSPONEN = 10;
const big MAKS_FAKTORIAL = 10;
const big BIG_MIN = (big)((unsigned __int128)1 << 127);

big babs(big x) { return x < 0 ? -x : x; }

bool berisi(const vector<string>& v, const string& s) {
    return find(v.begin(), v.end(), s) != v.end();
}

vector<string> semua() {
    vector<string> h = BINER;
    h.insert(h.end(), UNARY.begin(), UNARY.end());
    return h;
}

// Operator sebagai angka agar perbandingan murah. Urutan sama dengan BINER lalu UNARY.
enum class Op { Angka, Tambah, Kurang, Kali, Bagi, Pangkat, Modulo, Fpb, Kpk, Xor, Dan, Atau, Gabung,
                Faktorial, Akar, Floor, Ceil };

string nama(Op op) {
    int i = (int)op - 1;
    return i < (int)BINER.size() ? BINER[i] : UNARY[i - BINER.size()];
}

bool adalah_unary(Op op) { return op >= Op::Faktorial; }

bool komutatif(Op op) {
    switch (op) {
        case Op::Tambah: case Op::Kali: case Op::Fpb: case Op::Kpk:
        case Op::Xor: case Op::Dan: case Op::Atau: return true;
        default: return false;
    }
}

bool atomik(Op op) {
    return op == Op::Angka || op == Op::Gabung || op == Op::Fpb || op == Op::Kpk || adalah_unary(op);
}

string simbol(Op op) {
    if (op == Op::Tambah) return "+";
    if (op == Op::Kurang) return "-";
    if (op == Op::Kali) return "*";
    if (op == Op::Bagi) return "/";
    if (op == Op::Pangkat) return "^";
    if (op == Op::Modulo) return "%";
    if (op == Op::Dan) return "&";
    if (op == Op::Atau) return "|";
    return nama(op);  // xor
}

// ------------------------------------------- aritmetika bulat yang aman -------

big fpb_int(big a, big b) {
    unsigned __int128 x = a < 0 ? 0 - (unsigned __int128)a : (unsigned __int128)a;
    unsigned __int128 y = b < 0 ? 0 - (unsigned __int128)b : (unsigned __int128)b;
    while (y) { unsigned __int128 t = x % y; x = y; y = t; }
    return (big)x;
}

optional<big> kali_aman(big a, big b) {
    big r;
    if (__builtin_mul_overflow(a, b, &r)) return nullopt;
    return r;
}

optional<big> tambah_aman(big a, big b) {
    big r;
    if (__builtin_add_overflow(a, b, &r)) return nullopt;
    return r;
}

/// Akar kuadrat bulat (dibulatkan ke bawah) untuk n >= 0.
big akar_bulat(big n) {
    big x = (big)sqrt((double)n);
    while (x > 0) {
        auto s = kali_aman(x, x);
        if (s && *s <= n) break;
        --x;
    }
    while (true) {
        auto s = kali_aman(x + 1, x + 1);
        if (!s || *s > n) break;
        ++x;
    }
    return x;
}

// ---------------------------------------------------------------- pecahan ------

/// Pecahan dalam bentuk paling sederhana dengan penyebut > 0.
struct Frac {
    big n = 0, d = 1;

    // Buat pecahan; nullopt jika penyebut 0 atau nilai di luar jangkauan aman.
    static optional<Frac> buat(big n, big d = 1) {
        if (d == 0 || n == BIG_MIN || d == BIG_MIN) return nullopt;
        big tanda = d < 0 ? -1 : 1;
        big g = fpb_int(n, d);
        return Frac{tanda * n / g, tanda * d / g};
    }

    bool bulat() const { return d == 1; }
    bool nol() const { return n == 0; }
    bool satu() const { return n == 1 && d == 1; }
    bool operator==(const Frac& o) const { return n == o.n && d == o.d; }
    double ke_double() const { return (double)n / (double)d; }
    big lantai() const { return n / d - ((n % d != 0 && n < 0) ? 1 : 0); }
    big atap() const { return n / d + ((n % d != 0 && n > 0) ? 1 : 0); }

    // true jika |nilai| > BATAS_NILAI.
    bool lampaui_batas() const {
        auto p = kali_aman(BATAS_NILAI, d);
        return p && babs(n) > *p;
    }

    optional<Frac> tambah(const Frac& o) const {
        big g = fpb_int(d, o.d);
        auto x = kali_aman(n, o.d / g);
        auto y = kali_aman(o.n, d / g);
        auto dd = kali_aman(d, o.d / g);
        if (!x || !y || !dd) return nullopt;
        auto s = tambah_aman(*x, *y);
        if (!s) return nullopt;
        return buat(*s, *dd);
    }

    optional<Frac> kurang(const Frac& o) const {
        return tambah(Frac{-o.n, o.d});
    }

    optional<Frac> kali(const Frac& o) const {
        big g1 = fpb_int(n, o.d), g2 = fpb_int(o.n, d);
        auto nn = kali_aman(n / g1, o.n / g2);
        auto dd = kali_aman(d / g2, o.d / g1);
        if (!nn || !dd) return nullopt;
        return buat(*nn, *dd);
    }

    optional<Frac> bagi(const Frac& o) const {
        if (o.nol()) return nullopt;
        auto kebalikan = buat(o.d, o.n);
        if (!kebalikan) return nullopt;
        return kali(*kebalikan);
    }

    optional<Frac> pangkat(big e) const {
        optional<Frac> basis = e >= 0 ? optional<Frac>(*this) : buat(d, n);
        if (!basis) return nullopt;
        Frac h{1, 1};
        for (big k = 0; k < babs(e); ++k) {
            auto t = h.kali(*basis);
            if (!t) return nullopt;
            h = *t;
        }
        return h;
    }
};

// ------------------------------------------------------------ operasi nilai ---

/// Hitung a^b sesuai batasan modul; nullopt jika tidak diizinkan.
optional<Frac> hitung_pangkat(const Frac& a, const Frac& b) {
    if (!b.bulat() || a.satu()) return nullopt;
    big e = b.n;
    if (babs(e) > MAKS_EKSPONEN || e == 1 || (a.nol() && e <= 0)) return nullopt;
    if (!a.nol() && (double)e * log10(std::fabs(a.ke_double())) > log10((double)BATAS_NILAI))
        return nullopt;
    return a.pangkat(e);
}

/// Hitung `a op b`; nullopt jika tidak valid.
optional<Frac> hitung_biner(Op op, const Frac& a, const Frac& b) {
    if (op == Op::Tambah) return a.tambah(b);
    if (op == Op::Kurang) return a.kurang(b);
    if (op == Op::Kali) return a.kali(b);
    if (op == Op::Bagi) return a.bagi(b);
    if (op == Op::Pangkat) return hitung_pangkat(a, b);
    // Operator lain butuh bilangan bulat >= 0.
    if (!a.bulat() || !b.bulat() || a.n < 0 || b.n < 0) return nullopt;
    big i = a.n, j = b.n;
    if (op == Op::Modulo) return j > 0 ? Frac::buat(i % j) : nullopt;
    if (op == Op::Fpb || op == Op::Kpk) {
        if (i == 0 || j == 0) return nullopt;
        big g = fpb_int(i, j);
        if (op == Op::Fpb) return Frac::buat(g);
        auto k = kali_aman(i / g, j);
        return k ? Frac::buat(*k) : nullopt;
    }
    if (op == Op::Xor) return Frac::buat(i ^ j);
    if (op == Op::Dan) return Frac::buat(i & j);
    if (op == Op::Atau) return Frac::buat(i | j);
    return nullopt;
}

/// Hitung operator unary `op` pada `a`; nullopt jika tidak valid atau sepele.
optional<Frac> hitung_unary(Op op, const Frac& a) {
    if (op == Op::Faktorial) {
        if (!a.bulat() || a.n < 3 || a.n > MAKS_FAKTORIAL) return nullopt;
        big h = 1;
        for (big k = 2; k <= a.n; ++k) h *= k;
        return Frac::buat(h);
    }
    if (op == Op::Akar) {
        if (a.n <= 0 || a.satu()) return nullopt;
        big rn = akar_bulat(a.n), rd = akar_bulat(a.d);
        if (rn * rn != a.n || rd * rd != a.d) return nullopt;
        return Frac::buat(rn, rd);
    }
    // floor dan ceil
    if (a.bulat()) return nullopt;
    return Frac::buat(op == Op::Floor ? a.lantai() : a.atap());
}

// ---------------------------------------------------------------- node ---------

struct Node;
using N = shared_ptr<const Node>;

struct Node {
    Frac nilai;
    Op op;  // Op::Angka berarti kartu asli
    vector<N> operand;
    string teks;
};

N buat_node(Frac nilai, Op op, vector<N> operand, string teks) {
    return make_shared<const Node>(Node{nilai, op, move(operand), move(teks)});
}

bool urut_teks(const N& a, const N& b) { return a->teks < b->teks; }

/// Teks node, diberi kurung jika bukan bentuk atomik atau berupa angka negatif.
string kurung(const N& n) {
    return atomik(n->op) && n->teks[0] != '-' ? n->teks : "(" + n->teks + ")";
}

/// Ubah teks menjadi bilangan bulat seperti int() di Python; nullopt jika tidak valid.
optional<i64> parse_bulat(const string& s) {
    size_t i = 0;
    while (i < s.size() && isspace((unsigned char)s[i])) ++i;
    size_t akhir = s.size();
    while (akhir > i && isspace((unsigned char)s[akhir - 1])) --akhir;
    string t = s.substr(i, akhir - i);
    if (t.empty()) return nullopt;
    size_t awal = (t[0] == '+' || t[0] == '-') ? 1 : 0;
    if (awal == t.size()) return nullopt;
    for (size_t k = awal; k < t.size(); ++k)
        if (!isdigit((unsigned char)t[k])) return nullopt;
    try {
        size_t pos;
        long long v = stoll(t, &pos);
        return (i64)v;
    } catch (...) {
        return nullopt;
    }
}

/// Gabungkan node `x` dan `y` dengan operator biner `op`; nullptr jika tidak valid.
///
/// Operator komutatif sekaligus asosiatif diratakan dan diurutkan agar ekspresi
/// setara (a+b dan b+a, (a+b)+c dan a+(b+c)) memiliki teks yang sama.
N gabung(Op op, const N& x, const N& y) {
    if (op == Op::Gabung) {
        auto boleh = [](const N& t) { return t->op == Op::Angka || t->op == Op::Gabung; };
        if (!boleh(x) || !boleh(y)) return nullptr;
        string teks = x->teks + y->teks;
        auto v = parse_bulat(teks);
        if (!v || *v > BATAS_NILAI) return nullptr;
        auto f = Frac::buat(*v);
        if (!f) return nullptr;
        return buat_node(*f, Op::Gabung, {x, y}, teks);
    }

    auto nilai = hitung_biner(op, x->nilai, y->nilai);
    if (!nilai || nilai->lampaui_batas()) return nullptr;
    vector<N> anak;
    string teks;
    if (komutatif(op)) {
        for (const N& t : {x, y}) {
            if (t->op == op) anak.insert(anak.end(), t->operand.begin(), t->operand.end());
            else anak.push_back(t);
        }
        stable_sort(anak.begin(), anak.end(), urut_teks);
        bool fungsi = (op == Op::Fpb || op == Op::Kpk);
        string pemisah = fungsi ? ", " : " " + simbol(op) + " ";
        for (size_t k = 0; k < anak.size(); ++k) {
            if (k) teks += pemisah;
            teks += fungsi ? anak[k]->teks : kurung(anak[k]);
        }
        if (fungsi) teks = nama(op) + "(" + teks + ")";
    } else {
        anak = {x, y};
        teks = kurung(x) + " " + simbol(op) + " " + kurung(y);
    }
    return buat_node(*nilai, op, move(anak), move(teks));
}

/// Kembalikan `n` beserta variannya setelah dikenai satu operator unary.
///
/// Node yang sudah berupa hasil unary tidak ditumpuk lagi.
vector<N> varian(const N& n, const vector<Op>& unary) {
    vector<N> hasil = {n};
    if (adalah_unary(n->op)) return hasil;
    for (Op op : unary) {
        auto nilai = hitung_unary(op, n->nilai);
        if (!nilai || nilai->lampaui_batas()) continue;
        string teks = op == Op::Faktorial ? kurung(n) + "!"
                    : (op == Op::Akar ? "sqrt" : nama(op)) + "(" + n->teks + ")";
        hasil.push_back(buat_node(*nilai, op, {n}, teks));
    }
    return hasil;
}

// ------------------------------------------------------------- bentuk unik ---
// Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
// rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
// negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
struct Bentuk;
using B = shared_ptr<const Bentuk>;
using Bagian = vector<pair<int, B>>;

struct Bentuk {
    char jenis;  // 'S' rantai +/-, 'P' rantai */, 'a' atom
    Frac nilai;
    string kunci;
    Bagian bagian;
    bool neg;
};

string kunci_unik(const Bentuk& b) { return (b.neg ? "-" : "") + b.kunci; }

Bentuk rangkai(char jenis, Frac nilai, Bagian bagian, char plus, char minus, bool neg = false) {
    sort(bagian.begin(), bagian.end(), [](const auto& a, const auto& b) {
        return a.first != b.first ? a.first > b.first : a.second->kunci < b.second->kunci;
    });
    string kunci = string(1, jenis) + "(";
    for (const auto& [arah, t] : bagian) kunci += (arah < 0 ? minus : plus) + t->kunci;
    return Bentuk{jenis, nilai, kunci + ")", move(bagian), neg};
}

B bagikan(Bentuk b) { return make_shared<const Bentuk>(move(b)); }

Bentuk rangkai_jumlah(Frac nilai, Bagian bagian) {
    for (auto& [s, t] : bagian)
        if (t->nilai.n == 0) s = 1;
    return rangkai('S', nilai, move(bagian), '+', '-');
}

/// Tambahkan suku-suku yang disumbangkan `b` ke sebuah rantai +/-.
void suku(const Bentuk& b, int tanda, Bagian& keluar) {
    if (b.jenis == 'S') {
        for (const auto& [s, t] : b.bagian) keluar.push_back({tanda * s, t});
    } else if (b.neg) {
        Bentuk m = b;
        m.nilai.n = -m.nilai.n;
        m.neg = false;
        keluar.push_back({-tanda, bagikan(m)});
    } else {
        keluar.push_back({tanda, bagikan(b)});
    }
}

/// Tambahkan faktor dari `b` ke rantai */; true jika tandanya terbalik.
bool faktor(const Bentuk& b, int pangkat, Bagian& keluar) {
    if (b.jenis == 'P') {
        for (const auto& [e, t] : b.bagian) keluar.push_back({pangkat * e, t});
        return b.neg;
    }
    if (b.jenis == 'S' && b.nilai.n <= 0) {
        Bagian lawan = b.bagian;
        for (auto& [s, t] : lawan) s = -s;
        Frac v = b.nilai;
        v.n = -v.n;
        Bentuk balik = rangkai_jumlah(v, move(lawan));
        if (b.nilai.n < 0 || balik.kunci < b.kunci) {
            keluar.push_back({pangkat, bagikan(move(balik))});
            return true;
        }
    }
    keluar.push_back({pangkat, bagikan(b)});
    return false;
}

/// Bentuk kanonik dari node ekspresi.
Bentuk bentuk(const N& n) {
    Bagian bagian;
    if (n->op == Op::Tambah || n->op == Op::Kurang) {
        for (size_t i = 0; i < n->operand.size(); ++i)
            suku(bentuk(n->operand[i]), n->op == Op::Kurang && i ? -1 : 1, bagian);
        return rangkai_jumlah(n->nilai, move(bagian));
    }
    if (n->op == Op::Kali || n->op == Op::Bagi) {
        bool neg = false;
        for (size_t i = 0; i < n->operand.size(); ++i)
            neg ^= faktor(bentuk(n->operand[i]), n->op == Op::Bagi && i ? -1 : 1, bagian);
        for (auto& [e, t] : bagian)
            if (t->nilai.n == t->nilai.d) e = 1;
        return rangkai('P', n->nilai, move(bagian), '*', '/', neg && n->nilai.n != 0);
    }
    if (n->op == Op::Angka || n->op == Op::Gabung) return Bentuk{'a', n->nilai, n->teks, {}, false};
    vector<string> args;
    for (const N& t : n->operand) args.push_back(kunci_unik(bentuk(t)));
    if (komutatif(n->op)) sort(args.begin(), args.end());
    string isi;
    for (const string& a : args) isi += (isi.empty() ? "" : ",") + a;
    return Bentuk{'a', n->nilai, nama(n->op) + "(" + isi + ")", {}, false};
}

/// Simpan teks terpendek untuk tiap bentuk kanonik.
void simpan(unordered_map<string, string>& hasil, const N& n) {
    auto [it, baru] = hasil.emplace(kunci_unik(bentuk(n)), n->teks);
    const string& lama = it->second;
    if (!baru && (n->teks.size() != lama.size() ? n->teks.size() < lama.size() : n->teks < lama))
        it->second = n->teks;
}

// --------------------------------------------------------------- pencarian ----

struct Pencari {
    Frac target;
    vector<Op> biner, unary;
    size_t maks_solusi = 0;
    unordered_map<string, string> hasil;  // bentuk kanonik -> teks terpendek
    unordered_set<string> dilihat;
    bool cukup = false;

    // Penggabungan terakhir: apakah `x op y` (atau varian unary-nya) bisa bernilai target?
    bool layak(Op op, const N& x, const N& y) const {
        if (op == Op::Gabung) return true;
        auto v = hitung_biner(op, x->nilai, y->nilai);
        if (!v) return false;
        if (*v == target) return true;
        for (Op u : unary) {
            auto w = hitung_unary(u, *v);
            if (w && *w == target) return true;
        }
        return false;
    }

    void rek(const vector<N>& items) {
        if (items.size() == 1) {
            if (items[0]->nilai == target && dilihat.insert(items[0]->teks).second) {
                simpan(hasil, items[0]);
                if (maks_solusi && hasil.size() >= maks_solusi) cukup = true;
            }
            return;
        }
        for (size_t i = 0; i < items.size(); ++i) {
            for (size_t j = i + 1; j < items.size(); ++j) {
                vector<N> sisa;
                for (size_t k = 0; k < items.size(); ++k)
                    if (k != i && k != j) sisa.push_back(items[k]);
                const N &a = items[i], &b = items[j];
                for (Op op : biner) {
                    vector<pair<N, N>> urutan = {{a, b}};
                    if (!komutatif(op)) urutan.push_back({b, a});
                    for (auto& [x, y] : urutan) {
                        if (sisa.empty() && !layak(op, x, y)) continue;
                        N n = gabung(op, x, y);
                        if (!n) continue;
                        for (const N& v : varian(n, unary)) {
                            vector<N> berikut = sisa;
                            berikut.push_back(v);
                            rek(berikut);
                            if (cukup) return;
                        }
                    }
                }
            }
        }
    }
};

/// Cari ekspresi unik dari `kartu` yang bernilai `target`.
///
/// Hanya operator di daftar yang diizinkan yang dipakai (lihat DASAR, SEMUA).
/// Pencarian berhenti setelah batas solusi tercapai (0 berarti cari semuanya).
/// Hasil diurutkan dari yang terpendek.
vector<string> solve24(const vector<i64>& kartu, i64 target, const vector<string>& op_izin,
                       size_t maks_solusi) {
    auto t = Frac::buat(target);
    if (!t) return {};
    Pencari p;
    p.target = *t;
    p.maks_solusi = maks_solusi;
    for (size_t i = 0; i < BINER.size(); ++i)
        if (berisi(op_izin, BINER[i])) p.biner.push_back(Op(1 + i));
    for (size_t i = 0; i < UNARY.size(); ++i)
        if (berisi(op_izin, UNARY[i])) p.unary.push_back(Op(1 + BINER.size() + i));

    // Setiap kartu bisa dipakai apa adanya atau dengan satu operator unary.
    vector<vector<N>> kombinasi = {{}};
    for (i64 k : kartu) {
        auto f = Frac::buat(k);
        if (!f) return {};
        vector<N> pilihan = varian(buat_node(*f, Op::Angka, {}, to_string(k)), p.unary);
        vector<vector<N>> baru;
        for (auto& awal : kombinasi)
            for (auto& v : pilihan) {
                auto c = awal;
                c.push_back(v);
                baru.push_back(move(c));
            }
        kombinasi = move(baru);
    }
    unordered_set<string> dilihat;
    for (auto& kombo : kombinasi) {
        stable_sort(kombo.begin(), kombo.end(), urut_teks);
        string kunci;
        for (auto& n : kombo) { kunci += n->teks; kunci += '\0'; }
        if (!dilihat.insert(kunci).second) continue;
        p.rek(kombo);
        if (p.cukup) break;
    }
    vector<string> hasil;
    for (const auto& kv : p.hasil) hasil.push_back(kv.second);
    sort(hasil.begin(), hasil.end(), [](const string& a, const string& b) {
        return a.size() != b.size() ? a.size() < b.size() : a < b;
    });
    return hasil;
}

// --------------------------------------------------------------------- CLI ----

/// Ubah daftar teks (angka atau huruf A, J, Q, K) menjadi 4 bilangan bulat.
optional<vector<i64>> baca_kartu(const vector<string>& teks) {
    vector<i64> kartu;
    for (const string& x : teks) {
        string u = x;
        for (char& c : u) c = (char)toupper((unsigned char)c);
        if (u == "A") kartu.push_back(1);
        else if (u == "J") kartu.push_back(11);
        else if (u == "Q") kartu.push_back(12);
        else if (u == "K") kartu.push_back(13);
        else if (auto v = parse_bulat(x)) kartu.push_back(*v);
        else return nullopt;
    }
    if (kartu.size() != 4) return nullopt;
    return kartu;
}

[[noreturn]] void gagal(const string& pesan) {
    cerr << pesan << "\n";
    exit(2);
}

void bantuan() {
    string daftar;
    for (auto& o : semua()) daftar += (daftar.empty() ? "" : " ") + o;
    cout << "Solver permainan 24 dengan operator diperluas\n\n"
            "Pemakaian: solve24 [kartu ...] [opsi]\n\n"
            "  kartu                 4 kartu (angka atau A, J, Q, K)\n"
            "  --target N            target (default 24)\n"
            "  --operator OP ...     'dasar', 'semua', atau nama operator: " << daftar << "\n"
            "  --tampil N            jumlah ekspresi yang dicetak (default 20)\n"
            "  --maks-solusi N       berhenti setelah N solusi (default 1000, 0 = tanpa batas)\n"
            "  -h, --help            tampilkan bantuan ini\n";
}

/// Baca argumen terminal, lalu jalankan sekali atau masuk mode interaktif.
int main(int argc, char* argv[]) {
    vector<string> args(argv + 1, argv + argc);
    i64 target = 24, tampil = 20, maks_solusi = 1000;
    vector<string> ops_teks = {"semua"};
    vector<string> kartu_teks;

    for (size_t i = 0; i < args.size(); ++i) {
        const string a = args[i];
        if (a == "-h" || a == "--help") {
            bantuan();
            return 0;
        } else if (a == "--operator") {
            vector<string> ops;
            while (i + 1 < args.size() && args[i + 1].rfind("--", 0) != 0) ops.push_back(args[++i]);
            if (ops.empty()) gagal("--operator butuh minimal satu nilai.");
            ops_teks = ops;
        } else if (a == "--target" || a == "--tampil" || a == "--maks-solusi") {
            auto v = i + 1 < args.size() ? parse_bulat(args[i + 1]) : nullopt;
            if (!v || (a != "--target" && *v < 0))
                gagal(a + " butuh bilangan bulat (>= 0 untuk --tampil dan --maks-solusi).");
            ++i;
            (a == "--target" ? target : a == "--tampil" ? tampil : maks_solusi) = *v;
        } else if (a.rfind("--", 0) == 0) {
            gagal("Opsi tidak dikenal: " + a);
        } else {
            kartu_teks.push_back(a);
        }
    }

    const bool interaktif = kartu_teks.empty();

    const vector<string> semua_op = semua();
    vector<string> op_izin;
    if (ops_teks == vector<string>{"dasar"}) {
        op_izin = DASAR;
    } else if (ops_teks == vector<string>{"semua"}) {
        op_izin = semua_op;
    } else {
        string tidak_dikenal;
        for (auto& o : ops_teks)
            if (!berisi(semua_op, o)) tidak_dikenal += (tidak_dikenal.empty() ? "" : ", ") + o;
        if (!tidak_dikenal.empty()) {
            cout << "Operator tidak dikenal: " << tidak_dikenal << "\n";
            return 0;
        }
        op_izin = ops_teks;
    }

    // Proses satu tangan: validasi, cari solusi, cetak hasil.
    auto proses = [&](const vector<string>& teks) {
        auto kartu = baca_kartu(teks);
        if (!kartu) {
            cout << "Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).\n";
            return;
        }

        auto solusi = solve24(*kartu, target, op_izin, (size_t)maks_solusi);
        if (solusi.empty()) {
            cout << "Tidak ada solusi.\n";
            return;
        }
        bool kena_batas = maks_solusi && (i64)solusi.size() >= maks_solusi;
        cout << "Ditemukan " << solusi.size() << " solusi unik"
             << (kena_batas ? " (pencarian dihentikan di batas)" : "") << "; terpendek lebih dulu:\n";
        for (i64 k = 0; k < tampil && k < (i64)solusi.size(); ++k)
            cout << "  " << solusi[k] << " = " << target << "\n";
        if ((i64)solusi.size() > tampil)
            cout << "  ... dan " << (i64)solusi.size() - tampil << " lainnya\n";
    };

    // Dengan kartu di argumen: jalankan sekali, lalu selesai (cocok untuk skrip).
    if (!interaktif) {
        proses(kartu_teks);
        return 0;
    }

    // Mode interaktif: ulangi sampai pengguna memilih keluar.
    while (true) {
        cout << "Masukkan 4 angka (spasi): " << flush;
        string baris, kata;
        if (!getline(cin, baris)) break;
        istringstream ss(baris);
        vector<string> teks;
        while (ss >> kata) teks.push_back(kata);
        proses(teks);

        cout << "\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: " << flush;
        string pilihan;
        if (!getline(cin, pilihan)) break;
        if (!pilihan.empty() && (pilihan[0] == 'q' || pilihan[0] == 'Q')) break;
        cout << "\n";
    }
    return 0;
}
