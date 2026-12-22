// Analysis of the 24 game over all four-card hands with values 1..max.
//
// Seven analyses:
//   1. Hand difficulty (number of unique solutions per hand)
//   2. Hands solvable only through fractional intermediate values
//   3. Solvability against targets 1..100
//   4. Operator usage (+, -, *, /)
//   5. Solution complexity (parenthesis pairs and expression-tree depth)
//   6. Effect of card range and repeated cards
//   7. Solver computational cost
//
// Hand weighting (--bobot option):
//   dek      each value has 4 physical cards (52-card deck). This is the default.
//   seragam  every value combination is equally likely.
//
// Charts are written directly as SVG; only the C++17 standard library is needed.
//
// Build:  g++ -std=c++17 -O2 -pthread -o analisis24 analisis/analisis24.cpp
// Usage:  ./analisis24
//         ./analisis24 --bobot seragam --maks 9 --folder hasil/hasil_seragam
//         ./analisis24 --tanpa-grafik
//         ./analisis24 --jobs 4
//
// Percentages in the output are weighted, except analysis 7 (solver cost),
// which is computed per hand type without weights.

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <map>
#include <memory>
#include <numeric>
#include <set>
#include <sstream>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

using std::string;
using std::vector;

const string OPERATOR = "+-*/";
const vector<string> NAMA_POLA = {"semua beda", "satu pasang", "dua pasang",
                                  "tiga kembar", "empat kembar"};

// =============================================================== FRACTIONS ===
// Exact fraction; always reduced, with a positive denominator.
struct Pecahan {
    long long n = 0, d = 1;
    Pecahan() = default;
    Pecahan(long long a, long long b = 1) : n(a), d(b) {
        if (d < 0) { n = -n; d = -d; }
        long long g = std::gcd(n, d);
        if (g > 1) { n /= g; d /= g; }
    }
    bool operator<(const Pecahan& o) const { return n * o.d < o.n * d; }
    bool sama(long long x) const { return d == 1 && n == x; }
};
Pecahan operator+(const Pecahan& a, const Pecahan& b) { return {a.n * b.d + b.n * a.d, a.d * b.d}; }
Pecahan operator-(const Pecahan& a, const Pecahan& b) { return {a.n * b.d - b.n * a.d, a.d * b.d}; }
Pecahan operator*(const Pecahan& a, const Pecahan& b) { return {a.n * b.n, a.d * b.d}; }
Pecahan operator/(const Pecahan& a, const Pecahan& b) { return {a.n * b.d, a.d * b.n}; }

// ================================================================= SOLVER ===
// Canonical (strict) form of a node, used to count unique solutions.
// Each node is a sign times a non-negative body. + and - chains become one
// sum, * and / chains one product. Dividing by 1 equals multiplying by 1,
// subtracting 0 equals adding 0, and sign pairs cancel, so
// (a-b)*(c-d) equals (b-a)*(d-c).
struct Butir {
    string teks;
    bool netral;  // a 0 term or a 1 factor
};
struct Bentuk {
    int tanda = 1;
    char jenis = 0;              // 0 number, '+' sum, '*' product
    vector<Butir> atas, bawah;   // added/subtracted terms or numerator/denominator factors
    string teks;
};

struct Node;
using PNode = std::shared_ptr<const Node>;
struct Node {
    Pecahan nilai;
    char op;               // 0 for a single number
    vector<PNode> operand;
    string teks;
    bool frac;             // contains a non-integer intermediate value
    int kedalaman;
    Bentuk kanon;
};

string kurung(const Node& n) { return n.op == 0 ? n.teks : "(" + n.teks + ")"; }

// Canonical form of x op y, whose value is nilai.
Bentuk bentuk(char op, const Node& x, const Node& y, const Pecahan& nilai) {
    Bentuk h;
    h.jenis = (op == '+' || op == '-') ? '+' : '*';
    const Node* dua[2] = {&x, &y};
    for (int i = 0; i < 2; ++i) {
        const Node& anak = *dua[i];
        const Bentuk& k = anak.kanon;
        bool balik = i == 1 && (op == '-' || op == '/');
        if (h.jenis == '+') balik = anak.nilai.n != 0 && ((k.tanda < 0) != balik);
        else h.tanda *= k.tanda;
        vector<Butir> u = k.atas, v = k.bawah;
        if (k.jenis != h.jenis) {
            bool netral = h.jenis == '+' ? anak.nilai.n == 0
                                         : std::llabs(anak.nilai.n) == anak.nilai.d;
            u = {{k.jenis == 0 ? k.teks : "(" + k.teks + ")", netral}};
            v.clear();
        }
        const vector<Butir>& ke_atas = balik ? v : u;
        const vector<Butir>& ke_bawah = balik ? u : v;
        h.atas.insert(h.atas.end(), ke_atas.begin(), ke_atas.end());
        h.bawah.insert(h.bawah.end(), ke_bawah.begin(), ke_bawah.end());
    }
    vector<Butir> sisa;
    for (auto& t : h.bawah) (t.netral ? h.atas : sisa).push_back(t);
    h.bawah = std::move(sisa);
    auto urut = [](const Butir& a, const Butir& b) { return a.teks < b.teks; };
    std::stable_sort(h.atas.begin(), h.atas.end(), urut);
    std::stable_sort(h.bawah.begin(), h.bawah.end(), urut);

    auto tulis = [&h](const vector<Butir>& a, const vector<Butir>& b) {
        string s;
        for (size_t i = 0; i < a.size(); ++i) {
            if (i) s += h.jenis == '+' ? " + " : " * ";
            s += a[i].teks;
        }
        for (const Butir& t : b) s += (h.jenis == '+' ? " - " : " / ") + t.teks;
        return s;
    };

    if (h.jenis == '+') {
        if (nilai.n < 0) {
            std::swap(h.atas, h.bawah);
            h.tanda = -1;
        } else if (nilai.n == 0 && !h.bawah.empty() &&
                   tulis(h.bawah, h.atas) < tulis(h.atas, h.bawah)) {
            std::swap(h.atas, h.bawah);
        }
    } else if (nilai.n == 0) {
        h.tanda = 1;
    }
    h.teks = tulis(h.atas, h.bawah);
    return h;
}

// Combine x and y with op. For + and *, operands are flattened and sorted so
// equivalent expressions produce the same text. Returns nullptr on division by zero.
PNode gabung(char op, const PNode& x, const PNode& y) {
    auto hasil = std::make_shared<Node>();
    hasil->op = op;
    vector<PNode>& anak = hasil->operand;
    if (op == '+' || op == '*') {
        for (const PNode& t : {x, y}) {
            if (t->op == op) anak.insert(anak.end(), t->operand.begin(), t->operand.end());
            else anak.push_back(t);
        }
        std::stable_sort(anak.begin(), anak.end(),
                         [](const PNode& a, const PNode& b) { return a->teks < b->teks; });
        Pecahan v(op == '+' ? 0 : 1);
        for (const PNode& t : anak) v = op == '+' ? v + t->nilai : v * t->nilai;
        hasil->nilai = v;
        for (size_t i = 0; i < anak.size(); ++i) {
            if (i) hasil->teks += string(" ") + op + " ";
            hasil->teks += kurung(*anak[i]);
        }
    } else {
        if (op == '/' && y->nilai.n == 0) return nullptr;
        anak = {x, y};
        hasil->nilai = op == '-' ? x->nilai - y->nilai : x->nilai / y->nilai;
        hasil->teks = kurung(*x) + " " + op + " " + kurung(*y);
    }
    hasil->frac = hasil->nilai.d != 1;
    int dalam = 0;
    for (const PNode& t : anak) {
        hasil->frac = hasil->frac || t->frac;
        dalam = std::max(dalam, t->kedalaman);
    }
    hasil->kedalaman = 1 + dalam;
    hasil->kanon = bentuk(op, *x, *y, hasil->nilai);
    return hasil;
}

void rek(const vector<PNode>& items, int target, std::map<string, PNode>& hasil,
         std::set<string>& unik, long long& panggilan) {
    ++panggilan;
    if (items.size() == 1) {
        if (items[0]->nilai.sama(target)) {
            hasil[items[0]->teks] = items[0];
            const Bentuk& k = items[0]->kanon;
            unik.insert(k.tanda > 0 ? k.teks : "-(" + k.teks + ")");
        }
        return;
    }
    for (size_t i = 0; i < items.size(); ++i) {
        for (size_t j = i + 1; j < items.size(); ++j) {
            const PNode &a = items[i], &b = items[j];
            vector<PNode> sisa;
            for (size_t k = 0; k < items.size(); ++k)
                if (k != i && k != j) sisa.push_back(items[k]);
            const char ops[6] = {'+', '*', '-', '-', '/', '/'};
            for (int m = 0; m < 6; ++m) {
                bool balik = m == 3 || m == 5;
                const PNode &x = balik ? b : a, &y = balik ? a : b;
                if (items.size() == 2) {
                    // Last level: check the value first; build the node only on a hit.
                    if (ops[m] == '/' && y->nilai.n == 0) continue;
                    const Pecahan v = ops[m] == '+'   ? x->nilai + y->nilai
                                      : ops[m] == '*' ? x->nilai * y->nilai
                                      : ops[m] == '-' ? x->nilai - y->nilai
                                                      : x->nilai / y->nilai;
                    if (!v.sama(target)) { ++panggilan; continue; }
                }
                PNode n = gabung(ops[m], x, y);
                if (!n) continue;
                sisa.push_back(n);
                rek(sisa, target, hasil, unik, panggilan);
                sisa.pop_back();
            }
        }
    }
}

// All expressions with distinct text that evaluate to the target; `unik`
// receives the unique canonical solutions.
vector<PNode> solve24(const vector<int>& kartu, int target, std::set<string>& unik,
                      long long& panggilan) {
    vector<PNode> items;
    for (int x : kartu)
        items.push_back(std::make_shared<Node>(
            Node{Pecahan(x), 0, {}, std::to_string(x), false, 0,
                 Bentuk{1, 0, {}, {}, std::to_string(x)}}));
    std::map<string, PNode> hasil;
    panggilan = 0;
    rek(items, target, hasil, unik, panggilan);
    vector<PNode> daftar;
    for (auto& p : hasil) daftar.push_back(p.second);
    return daftar;
}

using Kunci = vector<Pecahan>;  // sorted
struct BandingKunci {
    bool operator()(const Kunci& a, const Kunci& b) const {
        return std::lexicographical_compare(a.begin(), a.end(), b.begin(), b.end());
    }
};
using Memo = std::map<Kunci, std::set<Pecahan>, BandingKunci>;

// Set of all values reachable from items (memoized).
const std::set<Pecahan>& terjangkau(const Kunci& items, Memo& memo) {
    auto ada = memo.find(items);
    if (ada != memo.end()) return ada->second;
    std::set<Pecahan> hasil;
    if (items.size() == 1) hasil.insert(items[0]);
    else {
        for (size_t i = 0; i < items.size(); ++i) {
            for (size_t j = i + 1; j < items.size(); ++j) {
                Pecahan a = items[i], b = items[j];
                std::set<Pecahan> kandidat = {a + b, a * b, a - b, b - a};
                if (b.n != 0) kandidat.insert(a / b);
                if (a.n != 0) kandidat.insert(b / a);
                for (const Pecahan& n : kandidat) {
                    Kunci baru;
                    for (size_t k = 0; k < items.size(); ++k)
                        if (k != i && k != j) baru.push_back(items[k]);
                    baru.insert(std::upper_bound(baru.begin(), baru.end(), n), n);
                    const auto& sub = terjangkau(baru, memo);
                    hasil.insert(sub.begin(), sub.end());
                }
            }
        }
    }
    return memo.emplace(items, std::move(hasil)).first->second;
}

// ============================================================ DATA & WEIGHTING
struct Jenis { vector<int> kartu; long long bobot; };

struct Tangan {
    vector<int> kartu;
    long long bobot;
    vector<PNode> solusi;
    std::set<string> unik;
    double waktu;          // seconds
    long long panggilan;

    bool solvable() const { return !solusi.empty(); }
    bool hanyaPecahan() const {
        return solvable() && std::all_of(solusi.begin(), solusi.end(),
                                         [](const PNode& s) { return s->frac; });
    }
    int kurungMin() const {
        int m = 1000;
        for (auto& s : solusi)
            m = std::min(m, (int)std::count(s->teks.begin(), s->teks.end(), '('));
        return m;
    }
    int kedalamanMin() const {
        int m = 1000;
        for (auto& s : solusi) m = std::min(m, s->kedalaman);
        return m;
    }
    string pola() const {
        std::map<int, int> hitung;
        for (int v : kartu) ++hitung[v];
        int terbanyak = 0;
        for (auto& p : hitung) terbanyak = std::max(terbanyak, p.second);
        if (hitung.size() == 4) return NAMA_POLA[0];
        if (hitung.size() == 3) return NAMA_POLA[1];
        if (hitung.size() == 2) return NAMA_POLA[terbanyak == 2 ? 2 : 3];
        return NAMA_POLA[4];
    }
};

// Number of physical hands from a 52-card deck: product of C(4, m) per value.
long long bobotDek(const vector<int>& kartu) {
    const long long C4[5] = {1, 4, 6, 4, 1};
    std::map<int, int> hitung;
    for (int v : kartu) ++hitung[v];
    long long b = 1;
    for (auto& p : hitung) b *= C4[p.second];
    return b;
}

vector<Jenis> semuaTangan(int maks, const string& bobot) {
    vector<Jenis> daftar;
    for (int a = 1; a <= maks; ++a)
        for (int b = a; b <= maks; ++b)
            for (int c = b; c <= maks; ++c)
                for (int d = c; d <= maks; ++d) {
                    vector<int> k = {a, b, c, d};
                    daftar.push_back({k, bobot == "dek" ? bobotDek(k) : 1});
                }
    return daftar;
}

// Solves every hand, using `jobs` threads. The order of `daftar` is kept.
vector<Tangan> kumpulkanData(const vector<Jenis>& daftar, int target, int jobs = 1) {
    vector<Tangan> data(daftar.size());
    std::atomic<size_t> berikut{0};
    auto kerja = [&] {
      for (size_t i = berikut++; i < daftar.size(); i = berikut++) {
        const Jenis& j = daftar[i];
        auto t0 = std::chrono::steady_clock::now();
        long long panggilan = 0;
        std::set<string> unik;
        vector<PNode> solusi = solve24(j.kartu, target, unik, panggilan);
        std::chrono::duration<double> lama = std::chrono::steady_clock::now() - t0;
        data[i] = {j.kartu, j.bobot, std::move(solusi), std::move(unik), lama.count(), panggilan};
      }
    };
    vector<std::thread> pekerja;
    for (int i = 1; i < jobs && i < (int)daftar.size(); ++i) pekerja.emplace_back(kerja);
    kerja();  // the main thread works too
    for (std::thread& t : pekerja) t.join();
    return data;
}

double persen(double bagian, double total) { return total != 0 ? 100.0 * bagian / total : 0.0; }

// Sum of the weights of hands that satisfy the predicate.
long long bobotJika(const vector<Tangan>& data, const std::function<bool(const Tangan&)>& syarat) {
    long long s = 0;
    for (const Tangan& t : data)
        if (syarat(t)) s += t.bobot;
    return s;
}

// ========================================================= SEVEN ANALYSES ===
struct Ringkas { double rata = 0, maks = 0, panggilan = 0; };
struct Pola { string nama; double muncul, solvable; };

struct Hasil {
    std::map<int, long long> dist;             // solution count -> weight
    int jenisTersulit = 0;
    int jenisPecahan = 0;
    std::map<int, double> rasioPecahan;
    std::map<int, double> target;
    std::map<char, long long> pemakaian, bisaTanpa, wajib;
    long long bobotSolvable = 0;
    std::map<int, long long> kurungMin, dalamMin;
    vector<std::pair<int, double>> perJangkauan;
    vector<Pola> perPola;
    vector<std::pair<string, Ringkas>> komputasi;
};

std::map<int, double> analisisTarget(const vector<Jenis>& daftar) {
    std::map<int, long long> hitung;
    long long total = 0;
    Memo memo;
    for (const Jenis& j : daftar) {
        Kunci k(j.kartu.begin(), j.kartu.end());
        const auto& nilai = terjangkau(k, memo);
        for (int tg = 1; tg <= 100; ++tg)
            if (nilai.count(Pecahan(tg))) hitung[tg] += j.bobot;
        total += j.bobot;
    }
    std::map<int, double> hasil;
    for (int tg = 1; tg <= 100; ++tg) hasil[tg] = persen(hitung[tg], total);
    return hasil;
}

Ringkas ringkas(const vector<Tangan>& data, const std::function<bool(const Tangan&)>& syarat) {
    Ringkas r;
    int n = 0;
    for (const Tangan& t : data) {
        if (!syarat(t)) continue;
        ++n;
        r.rata += t.waktu * 1000;
        r.maks = std::max(r.maks, t.waktu * 1000);
        r.panggilan += t.panggilan;
    }
    if (n) { r.rata /= n; r.panggilan /= n; }
    return r;
}

Hasil jalankanAnalisis(const vector<Tangan>& data, const vector<Jenis>& daftar, int maks) {
    Hasil h;
    auto solvable = [](const Tangan& t) { return t.solvable(); };
    h.bobotSolvable = bobotJika(data, solvable);

    // (1), (2), (4), (5)
    for (const Tangan& t : data) {
        h.dist[(int)t.unik.size()] += t.bobot;
        if (t.unik.size() == 1) ++h.jenisTersulit;
        if (!t.solvable()) continue;
        if (t.hanyaPecahan()) ++h.jenisPecahan;
        for (char op : OPERATOR) {
            const string token = string(" ") + op + " ";
            long long muncul = 0;
            bool adaTanpa = false;
            for (auto& s : t.solusi) {
                if (s->teks.find(token) == string::npos) adaTanpa = true;
            }
            for (const string& s : t.unik)
                for (size_t pos = s.find(token); pos != string::npos;
                     pos = s.find(token, pos + token.size()))
                    ++muncul;
            h.pemakaian[op] += t.bobot * muncul;
            (adaTanpa ? h.bisaTanpa : h.wajib)[op] += t.bobot;
        }
        h.kurungMin[t.kurungMin()] += t.bobot;
        h.dalamMin[t.kedalamanMin()] += t.bobot;
    }
    for (int v = 1; v <= maks; ++v) {
        auto punya = [v](const Tangan& t) {
            return t.solvable() && std::count(t.kartu.begin(), t.kartu.end(), v) > 0;
        };
        h.rasioPecahan[v] = persen(
            bobotJika(data, [&](const Tangan& t) { return punya(t) && t.hanyaPecahan(); }),
            bobotJika(data, punya));
    }

    // (3)
    h.target = analisisTarget(daftar);

    // (6); cards are sorted, so kartu[3] is the highest value
    for (int n : {9, 10, 13}) {
        if (n > maks) continue;
        h.perJangkauan.push_back({n, persen(
            bobotJika(data, [n](const Tangan& t) { return t.kartu[3] <= n && t.solvable(); }),
            bobotJika(data, [n](const Tangan& t) { return t.kartu[3] <= n; }))});
    }
    long long total = bobotJika(data, [](const Tangan&) { return true; });
    for (const string& nama : NAMA_POLA) {
        long long semua = bobotJika(data, [&](const Tangan& t) { return t.pola() == nama; });
        long long bisa = bobotJika(data, [&](const Tangan& t) {
            return t.pola() == nama && t.solvable();
        });
        h.perPola.push_back({nama, persen(semua, total), persen(bisa, semua)});
    }

    // (7)
    h.komputasi = {
        {"solvable", ringkas(data, solvable)},
        {"tidak solvable", ringkas(data, [](const Tangan& t) { return !t.solvable(); })},
        {"semua", ringkas(data, [](const Tangan&) { return true; })}};
    return h;
}

// ================================================================= OUTPUT ===
string angka(double x, int desimal = 1) {
    char buf[64];
    std::snprintf(buf, sizeof buf, "%.*f", desimal, x);
    return buf;
}

// Map keys sorted by value, descending; ties keep key order.
vector<int> urutMenurun(const std::map<int, double>& m) {
    vector<int> kunci;
    for (auto& p : m) kunci.push_back(p.first);
    std::stable_sort(kunci.begin(), kunci.end(),
                     [&](int a, int b) { return m.at(a) > m.at(b); });
    return kunci;
}

// printf into std::cout.
template <class... A>
void cetakf(const char* format, A... a) {
    char buf[256];
    std::snprintf(buf, sizeof buf, format, a...);
    std::cout << buf;
}

void cetakRingkasan(const Hasil& h, const vector<Tangan>& data, int target) {
    long long total = 0;
    int jenisOk = 0;
    for (const Tangan& t : data) {
        total += t.bobot;
        jenisOk += t.solvable();
    }
    long long n = h.bobotSolvable;
    std::cout << "Jenis kombinasi kartu: " << data.size() << " | solvable untuk " << target << ": "
              << jenisOk << " jenis; berbobot " << angka(persen(n, total)) << "%\n";

    long long satu = h.dist.count(1) ? h.dist.at(1) : 0;
    double jumlah = 0;
    for (auto& p : h.dist) jumlah += (double)p.first * p.second;
    std::cout << "\n[1] Kesulitan\n  kombinasi kartu dengan tepat 1 solusi: " << h.jenisTersulit
              << " jenis, " << angka(persen(satu, n)) << "% dari kombinasi solvable\n"
              << "  rata-rata solusi per kombinasi solvable: " << angka(n ? jumlah / n : 0)
              << "; maksimum: " << h.dist.rbegin()->first << "\n";

    long long bobotPecahan = bobotJika(data, [](const Tangan& t) { return t.hanyaPecahan(); });
    std::cout << "\n[2] Hanya lewat pecahan\n  " << h.jenisPecahan << " jenis kombinasi kartu, "
              << angka(persen(bobotPecahan, n)) << "% dari kombinasi solvable\n"
              << "  kartu dengan porsi tertinggi: ";
    vector<int> tinggi = urutMenurun(h.rasioPecahan);
    for (size_t i = 0; i < tinggi.size() && i < 3; ++i)
        std::cout << (i ? ", " : "") << tinggi[i] << " ("
                  << angka(h.rasioPecahan.at(tinggi[i])) << "%)";

    vector<int> urut = urutMenurun(h.target);
    std::cout << "\n\n[3] Target 1-100\n";
    if (h.target.count(target)) {
        auto posisi = std::find(urut.begin(), urut.end(), target) - urut.begin();
        std::cout << "  target " << target << ": " << angka(h.target.at(target))
                  << "% (peringkat " << posisi + 1 << " dari " << h.target.size() << ")\n";
    }
    auto daftarTarget = [&](size_t awal) {
        for (size_t i = awal; i < awal + 5; ++i)
            std::cout << (i > awal ? ", " : "") << urut[i] << " ("
                      << angka(h.target.at(urut[i])) << "%)";
        std::cout << "\n";
    };
    std::cout << "  tertinggi: ";
    daftarTarget(0);
    std::cout << "  terendah : ";
    daftarTarget(urut.size() - 5);

    auto ambil = [](const std::map<char, long long>& m, char k) {
        return m.count(k) ? m.at(k) : 0LL;
    };
    long long jumlahPakai = 0;
    for (auto& p : h.pemakaian) jumlahPakai += p.second;
    std::cout << "\n[4] Operator (porsi pemakaian | bisa tanpa | wajib, dari kombinasi solvable)\n";
    for (char op : OPERATOR)
        cetakf("  %c: %5.1f%% | %5.1f%% | %5.1f%%\n", op,
                    persen(ambil(h.pemakaian, op), jumlahPakai),
                    persen(ambil(h.bisaTanpa, op), n), persen(ambil(h.wajib, op), n));
    
    auto cetakMap = [n](const std::map<int, long long>& m) {
        std::cout << "{";
        bool pertama = true;
        for (auto& p : m) {
            std::cout << (pertama ? "" : ", ") << p.first << ": '" << angka(persen(p.second, n))
                      << "%'";
            pertama = false;
        }
        std::cout << "}\n";
    };
    std::cout << "\n[5] Kompleksitas (solusi paling sederhana, % kombinasi solvable)\n"
              << "  pasang kurung minimum: ";
    cetakMap(h.kurungMin);
    std::cout << "  kedalaman minimum    : ";
    cetakMap(h.dalamMin);

    std::cout << "\n[6] Jangkauan & kartu kembar\n  jangkauan: ";
    for (size_t i = 0; i < h.perJangkauan.size(); ++i)
        std::cout << (i ? ", " : "") << "1-" << h.perJangkauan[i].first << ": "
                  << angka(h.perJangkauan[i].second) << "%";
    std::cout << "\n  pola     : ";
    for (size_t i = 0; i < h.perPola.size(); ++i)
        std::cout << (i ? ", " : "") << h.perPola[i].nama << ": " << angka(h.perPola[i].solvable)
                  << "% solvable (muncul " << angka(h.perPola[i].muncul, 2) << "%)";

    std::cout << "\n\n[7] Komputasi (per jenis kombinasi kartu, tanpa bobot)\n" << std::flush;
    for (auto& k : h.komputasi)
        cetakf("  %-15s rata-rata %.2f ms, maks %.2f ms, panggilan rata-rata %.0f\n",
                    k.first.c_str(), k.second.rata, k.second.maks, k.second.panggilan);
    }

void simpanCsv(const vector<Tangan>& data, const std::filesystem::path& path) {
    std::ofstream f(path, std::ios::binary);
    if (!f) throw std::runtime_error("tidak bisa menulis " + path.string());
    f << "tangan,bobot,jumlah_solusi,hanya_pecahan,kurung_min,kedalaman_min,waktu_ms,panggilan\r\n";
    for (const Tangan& t : data) {
        for (size_t i = 0; i < t.kartu.size(); ++i) f << (i ? " " : "") << t.kartu[i];
        f << ',' << t.bobot << ',' << t.unik.size() << ',' << t.hanyaPecahan() << ',';
        if (t.solvable()) f << t.kurungMin() << ',' << t.kedalamanMin();
        else f << ',';
        f << ',' << angka(t.waktu * 1000, 3) << ',' << t.panggilan << "\r\n";
    }
}

// ============================================================ SVG CHARTS ====
const char* BIRU = "#2a78d6";
const char* MERAH = "#e34948";

struct Panel {
    string judul, labelX, labelY;
    vector<string> label;   // X-axis labels (one per value)
    vector<double> nilai;
    bool garis = false;     // false: bars; true: line
    int sorot = -1;         // index of the highlighted point (line chart)
    string namaSorot;
};

string teksSvg(double x, double y, const string& isi, const string& atribut = "") {
    return "<text x=\"" + angka(x) + "\" y=\"" + angka(y) + "\" " + atribut + ">" + isi +
           "</text>\n";
}

string garisSvg(double x1, double y1, double x2, double y2, const char* warna) {
    return "<line x1=\"" + angka(x1) + "\" y1=\"" + angka(y1) + "\" x2=\"" + angka(x2) +
           "\" y2=\"" + angka(y2) + "\" stroke=\"" + warna + "\"/>\n";
}

// A "round" Y-axis step (1, 2, 2.5, 5 x 10^k), giving about 5 gridlines.
double langkahBagus(double maks) {
    double kasar = maks / 5, pangkat = std::pow(10.0, std::floor(std::log10(kasar)));
    for (double f : {1.0, 2.0, 2.5, 5.0})
        if (kasar <= f * pangkat) return f * pangkat;
    return 10 * pangkat;
}

string gambarPanel(const Panel& p, double x0, double lebar, double tinggi) {
    // Long labels on many bars are tilted so they do not overlap.
    const bool miring = p.label.size() > 3 &&
                        std::any_of(p.label.begin(), p.label.end(),
                                    [](const string& s) { return s.size() > 8; });
    const double kiri = x0 + 62, kanan = x0 + lebar - 14, atas = 40,
                 bawah = tinggi - (miring ? 78 : 52);
    const size_t n = p.nilai.size();

    double maks = 0;
    for (double v : p.nilai) maks = std::max(maks, v);
    if (maks <= 0) maks = 1;
    const double langkah = langkahBagus(maks * 1.05);
    double puncak = std::ceil(maks * 1.05 / langkah) * langkah;
    // Percentage charts never need to exceed 100.
    if (p.labelY.find('%') != string::npos && maks <= 100 && puncak > 100) puncak = 100;
    const int desimal = std::fabs(langkah - std::round(langkah)) < 1e-9 ? 0
                        : std::max(1, (int)std::ceil(-std::log10(langkah)) + 1);
    auto posY = [&](double v) { return bawah - v / puncak * (bawah - atas); };

    string s = teksSvg((kiri + kanan) / 2, 22, p.judul,
                       "text-anchor=\"middle\" font-size=\"13\" font-weight=\"bold\"");
    for (int i = 0; i <= (int)std::lround(puncak / langkah); ++i) {
        double y = posY(i * langkah);
        s += garisSvg(kiri, y, kanan, y, "#e4e4e0");
        s += teksSvg(kiri - 6, y + 4, angka(i * langkah, desimal), "text-anchor=\"end\"");
    }

    const double slot = n ? (kanan - kiri) / n : 0;
    auto posX = [&](size_t i) { return kiri + (i + 0.5) * slot; };
    // If labels are too crowded, show only every `lompat`-th label.
    size_t lompat = 1;
    if (p.garis) lompat = 10;
    else if (slot > 0 && slot < 24) lompat = (size_t)std::ceil(24 / slot);

    string titik;
    for (size_t i = 0; i < n; ++i) {
        const double x = posX(i), y = posY(p.nilai[i]);
        const string tip = "<title>" + p.label[i] + ": " + angka(p.nilai[i]) + "</title>";
        if (p.garis) {
            titik += angka(x, 2) + "," + angka(y, 2) + " ";
        } else {
            s += "<rect x=\"" + angka(x - slot * 0.4, 2) + "\" y=\"" + angka(y, 2) +
                 "\" width=\"" + angka(slot * 0.8, 2) + "\" height=\"" + angka(bawah - y, 2) +
                 "\" fill=\"" + BIRU + "\">" + tip + "</rect>\n";
        }
        // Line chart: labels at 1, 10, 20, ...; bar chart: every `lompat`-th.
        bool tampil = p.garis ? (i == 0 || (i + 1) % lompat == 0) : i % lompat == 0;
        if (tampil) {
            if (miring)
                s += teksSvg(x, bawah + 16, p.label[i],
                             "text-anchor=\"end\" transform=\"rotate(-25 " + angka(x) + " " +
                                 angka(bawah + 16) + ")\"");
            else
                s += teksSvg(x, bawah + 16, p.label[i], "text-anchor=\"middle\"");
        }
    }
    if (p.garis) {
        s += "<polyline points=\"" + titik + "\" fill=\"none\" stroke=\"" + BIRU +
             "\" stroke-width=\"2\"/>\n";
        // Transparent circles so each point shows its value on hover.
        for (size_t i = 0; i < n; ++i)
            s += "<circle cx=\"" + angka(posX(i), 2) + "\" cy=\"" + angka(posY(p.nilai[i]), 2) +
                 "\" r=\"4\" fill=\"transparent\"><title>" + p.label[i] + ": " +
                 angka(p.nilai[i]) + "</title></circle>\n";
    }
    if (p.sorot >= 0 && p.sorot < (int)n) {
        s += "<circle cx=\"" + angka(posX(p.sorot), 2) + "\" cy=\"" +
             angka(posY(p.nilai[p.sorot]), 2) + "\" r=\"5\" fill=\"" + MERAH + "\"><title>" +
             p.namaSorot + ": " + angka(p.nilai[p.sorot]) + "</title></circle>\n";
        s += "<circle cx=\"" + angka(kanan - 40) + "\" cy=\"" + angka(atas + 10) +
             "\" r=\"5\" fill=\"" + MERAH + "\"/>\n";
        s += teksSvg(kanan - 30, atas + 14, p.namaSorot);
    }
    s += garisSvg(kiri, bawah, kanan, bawah, "#555555");

    if (!p.labelX.empty())
        s += teksSvg((kiri + kanan) / 2, tinggi - 12, p.labelX, "text-anchor=\"middle\"");
    if (!p.labelY.empty()) {
        double x = x0 + 16, y = (atas + bawah) / 2;
        s += teksSvg(x, y, p.labelY, "text-anchor=\"middle\" transform=\"rotate(-90 " +
                                         angka(x) + " " + angka(y) + ")\"");
    }
    return s;
}

// One SVG file holding one or more panels side by side.
void simpanSvg(const std::filesystem::path& path, const vector<Panel>& panel, int lebar) {
    const int tinggi = 400;
    std::ofstream f(path, std::ios::binary);
    if (!f) throw std::runtime_error("tidak bisa menulis " + path.string());
    f << "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
      << "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"" << lebar << "\" height=\"" << tinggi
      << "\" viewBox=\"0 0 " << lebar << " " << tinggi
      << "\" font-family=\"sans-serif\" font-size=\"11\" fill=\"#222222\">\n"
      << "<rect width=\"100%\" height=\"100%\" fill=\"#ffffff\"/>\n";
    const double w = (double)lebar / panel.size();
    for (size_t i = 0; i < panel.size(); ++i) f << gambarPanel(panel[i], i * w, w, tinggi);
    f << "</svg>\n";
}

template <class K, class V>
Panel buatPanel(const string& judul, const string& labelX, const string& labelY,
                const std::map<K, V>& m, double pembagi = 0) {
    Panel p;
    p.judul = judul;
    p.labelX = labelX;
    p.labelY = labelY;
    for (auto& kv : m) {
        p.label.push_back(std::to_string(kv.first));
        p.nilai.push_back(pembagi != 0 ? persen(kv.second, pembagi) : (double)kv.second);
    }
    return p;
}

void buatGrafik(const Hasil& h, const vector<Tangan>& data, const std::filesystem::path& folder,
                int target) {
    const double total = bobotJika(data, [](const Tangan&) { return true; });
    const double n = h.bobotSolvable;

    // Fill empty solution counts with zero so the X axis stays numeric.
    std::map<int, long long> distPenuh = h.dist;
    for (int i = h.dist.begin()->first; i <= h.dist.rbegin()->first; ++i) distPenuh.emplace(i, 0);
    simpanSvg(folder / "1_kesulitan.svg",
              {buatPanel("1. Jumlah solusi unik per kombinasi kartu", "Jumlah solusi", "% kombinasi",
                         distPenuh, total)}, 800);

    simpanSvg(folder / "2_pecahan.svg",
              {buatPanel("2. % kombinasi solvable yang hanya lewat pecahan, per kartu",
                         "Nilai kartu", "%", h.rasioPecahan)}, 800);

    Panel tg = buatPanel("3. % kombinasi solvable menurut target", "Target", "%", h.target);
    tg.garis = true;
    tg.sorot = (target >= 1 && target <= 100) ? target - 1 : -1;  // highlight the main target
    tg.namaSorot = std::to_string(target);
    simpanSvg(folder / "3_target.svg", {tg}, 900);

    long long jumlahPakai = 0;
    for (auto& p : h.pemakaian) jumlahPakai += p.second;
    Panel a, b;
    a.judul = "4a. Porsi pemakaian operator";
    b.judul = "4b. % kombinasi yang WAJIB memakainya";
    a.labelY = b.labelY = "%";
    for (char op : OPERATOR) {
        a.label.push_back(string(1, op));
        b.label.push_back(string(1, op));
        a.nilai.push_back(persen(h.pemakaian.count(op) ? h.pemakaian.at(op) : 0, jumlahPakai));
        b.nilai.push_back(persen(h.wajib.count(op) ? h.wajib.at(op) : 0, n));
    }
    simpanSvg(folder / "4_operator.svg", {a, b}, 900);

    simpanSvg(folder / "5_kompleksitas.svg",
              {buatPanel("5a. Pasang kurung minimum", "Pasang kurung", "% kombinasi solvable",
                         h.kurungMin, n),
               buatPanel("5b. Kedalaman pohon minimum", "Kedalaman", "% kombinasi solvable",
                         h.dalamMin, n)}, 900);

    Panel j, q;
    j.judul = "6a. % solvable menurut jangkauan kartu";
    q.judul = "6b. % solvable menurut pola kartu kembar";
    j.labelY = q.labelY = "%";
    for (auto& p : h.perJangkauan) {
        j.label.push_back("1-" + std::to_string(p.first));
        j.nilai.push_back(p.second);
    }
    for (auto& p : h.perPola) {
        q.label.push_back(p.nama);
        q.nilai.push_back(p.solvable);
    }
    simpanSvg(folder / "6_jangkauan.svg", {j, q}, 1000);

    Panel w, c;
    w.judul = "7a. Waktu rata-rata per kombinasi kartu";
    w.labelY = "ms";
    c.judul = "7b. Panggilan rekursi rata-rata";
    c.labelY = "Panggilan";
    for (int i = 0; i < 2; ++i) {
        w.label.push_back(h.komputasi[i].first);
        c.label.push_back(h.komputasi[i].first);
        w.nilai.push_back(h.komputasi[i].second.rata);
        c.nilai.push_back(h.komputasi[i].second.panggilan);
    }
    simpanSvg(folder / "7_komputasi.svg", {w, c}, 800);
}

// =================================================================== MAIN ===
const char* BANTUAN =
    "Analisis permainan 24\n"
    "  --maks N          nilai kartu tertinggi, 1..100 (default 13)\n"
    "  --target N        target utama (default 24)\n"
    "  --bobot MODE      dek | seragam (default dek)\n"
    "  --folder NAMA     folder keluaran (default hasil/hasil_cpp)\n"
    "  --jobs N          jumlah thread (default 1)\n"
    "  --tanpa-grafik    lewati pembuatan grafik\n";

int bacaInt(const string& opsi, const string& s) {
    try {
        size_t pakai = 0;
        int v = std::stoi(s, &pakai);
        if (pakai == s.size()) return v;
    } catch (const std::exception&) {
    }
    throw std::runtime_error("nilai " + opsi + " harus bilangan bulat: " + s);
}

int main(int argc, char** argv) {
    try {
        int maks = 13, target = 24, jobs = 1;
        string bobot = "dek", folder = "hasil/hasil_cpp";
        bool grafik = true;
        for (int i = 1; i < argc; ++i) {
            string opsi = argv[i];
            if (opsi == "-h" || opsi == "--help") { std::cout << BANTUAN; return 0; }
            if (opsi == "--tanpa-grafik") { grafik = false; continue; }
            if (opsi != "--maks" && opsi != "--target" && opsi != "--bobot" && opsi != "--folder" &&
                opsi != "--jobs")
                throw std::runtime_error("opsi tidak dikenal: " + opsi);
            if (++i >= argc) throw std::runtime_error(opsi + " butuh nilai");
            string v = argv[i];
            if (opsi == "--maks") maks = bacaInt(opsi, v);
            else if (opsi == "--target") target = bacaInt(opsi, v);
            else if (opsi == "--bobot") bobot = v;
            else if (opsi == "--jobs") jobs = bacaInt(opsi, v);
            else folder = v;
        }
        if (maks < 1 || maks > 100) throw std::runtime_error("--maks harus 1..100");
        if (bobot != "dek" && bobot != "seragam")
            throw std::runtime_error("--bobot harus dek atau seragam");

        if (jobs < 1) throw std::runtime_error("--jobs minimal 1");

        std::filesystem::create_directories(folder);
        vector<Jenis> daftar = semuaTangan(maks, bobot);
        vector<Tangan> data = kumpulkanData(daftar, target, jobs);
        Hasil hasil = jalankanAnalisis(data, daftar, maks);

        // Capture the summary so it can also be saved to a file.
        std::ostringstream buf;
        std::streambuf* asli = std::cout.rdbuf(buf.rdbuf());
        std::cout << "Pembobotan: " << bobot << " | kartu 1-" << maks << "\n";
        cetakRingkasan(hasil, data, target);
        std::cout.rdbuf(asli);
        std::cout << buf.str();
        std::ofstream(std::filesystem::path(folder) / "ringkasan_cpp.txt") << buf.str();
        simpanCsv(data, std::filesystem::path(folder) / "tangan.csv");
        if (grafik) buatGrafik(hasil, data, folder, target);
        std::cout << "\nHasil disimpan di folder '" << folder << "'.\n";
    } catch (const std::exception& e) {
        std::cerr << "Galat: " << e.what() << "\n";
        return 1;
    }
}
