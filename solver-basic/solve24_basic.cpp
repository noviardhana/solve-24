// Solver permainan 24 dasar (tambah, kurang, kali, bagi).
//
// Kompilasi (g++ atau clang, C++17): g++ -O2 -std=c++17 solve24_basic.cpp -o solve24_basic

#include <algorithm>
#include <cctype>
#include <iostream>
#include <map>
#include <memory>
#include <optional>
#include <sstream>
#include <string>
#include <vector>

using namespace std;
using big = __int128;

/// Pecahan eksak yang sederhana, penyebut > 0.
struct Frac {
    big n, d;
};

struct Node;
using N = shared_ptr<const Node>;

struct Node {
    Frac nilai;
    char op;  // 0 berarti angka tunggal
    vector<N> operand;
    string teks;
};

/// Sederhanakan pecahan; nullopt jika penyebut 0.
optional<Frac> pecahan(big n, big d) {
    if (d == 0) return nullopt;
    big x = n < 0 ? -n : n, y = d < 0 ? -d : d;
    while (y) { big t = x % y; x = y; y = t; }
    if (d < 0) x = -x;
    return Frac{n / x, d / x};
}

/// Hitung `x op y`; nullopt jika pembagian dengan nol atau overflow.
optional<Frac> hitung(char op, const Frac& x, const Frac& y) {
    big p, q, r;
    if (op == '*' || op == '/') {
        big atas = op == '*' ? y.n : y.d, bawah = op == '*' ? y.d : y.n;
        if (__builtin_mul_overflow(x.n, atas, &p) || __builtin_mul_overflow(x.d, bawah, &q))
            return nullopt;
        return pecahan(p, q);
    }
    if (__builtin_mul_overflow(x.n, y.d, &p) || __builtin_mul_overflow(y.n, x.d, &q) ||
        __builtin_mul_overflow(x.d, y.d, &r))
        return nullopt;
    big s;
    if (op == '+' ? __builtin_add_overflow(p, q, &s) : __builtin_sub_overflow(p, q, &s))
        return nullopt;
    return pecahan(s, r);
}

/// Kembalikan teks node, diberi tanda kurung jika bukan angka tunggal.
string kurung(const N& n) {
    return n->op == 0 && n->teks[0] != '-' ? n->teks : "(" + n->teks + ")";
}

/// Gabungkan dua node dengan operator `op`, hasilnya Node baru.
///
/// Untuk + dan *, operand diratakan dan diurutkan agar a+b sama dengan b+a
/// dan (a+b)+c sama dengan a+(b+c). Mengembalikan nullptr jika pembagian dengan nol.
N gabung(char op, const N& x, const N& y) {
    auto nilai = hitung(op, x->nilai, y->nilai);
    if (!nilai) return nullptr;
    const string pemisah = string(" ") + op + " ";
    vector<N> operand;
    string teks;
    if (op == '+' || op == '*') {
        for (const N& t : {x, y}) {
            if (t->op == op) operand.insert(operand.end(), t->operand.begin(), t->operand.end());
            else operand.push_back(t);
        }
        stable_sort(operand.begin(), operand.end(),
                    [](const N& a, const N& b) { return a->teks < b->teks; });
        for (const N& t : operand) teks += (teks.empty() ? "" : pemisah) + kurung(t);
    } else {
        operand = {x, y};
        teks = kurung(x) + pemisah + kurung(y);
    }
    return make_shared<const Node>(Node{*nilai, op, operand, teks});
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
    if (n->op == '+' || n->op == '-') {
        for (size_t i = 0; i < n->operand.size(); ++i)
            suku(bentuk(n->operand[i]), n->op == '-' && i ? -1 : 1, bagian);
        return rangkai_jumlah(n->nilai, move(bagian));
    }
    if (n->op == '*' || n->op == '/') {
        bool neg = false;
        for (size_t i = 0; i < n->operand.size(); ++i)
            neg ^= faktor(bentuk(n->operand[i]), n->op == '/' && i ? -1 : 1, bagian);
        for (auto& [e, t] : bagian)
            if (t->nilai.n == t->nilai.d) e = 1;
        return rangkai('P', n->nilai, move(bagian), '*', '/', neg && n->nilai.n != 0);
    }
    return Bentuk{'a', n->nilai, n->teks, {}, false};
}

/// Simpan teks terpendek untuk tiap bentuk kanonik.
void simpan(map<string, string>& hasil, const N& n) {
    auto [it, baru] = hasil.emplace(kunci_unik(bentuk(n)), n->teks);
    const string& lama = it->second;
    if (!baru && (n->teks.size() != lama.size() ? n->teks.size() < lama.size() : n->teks < lama))
        it->second = n->teks;
}

void rek(const vector<N>& items, big target, map<string, string>& hasil) {
    if (items.size() == 1) {
        const Frac& v = items[0]->nilai;
        if (v.n == target && v.d == 1) simpan(hasil, items[0]);
        return;
    }
    for (size_t i = 0; i < items.size(); ++i) {
        for (size_t j = i + 1; j < items.size(); ++j) {
            const N &a = items[i], &b = items[j];
            vector<N> sisa;
            for (size_t k = 0; k < items.size(); ++k)
                if (k != i && k != j) sisa.push_back(items[k]);
            const pair<char, pair<N, N>> langkah[] = {
                {'+', {a, b}}, {'*', {a, b}}, {'-', {a, b}},
                {'-', {b, a}}, {'/', {a, b}}, {'/', {b, a}}};
            for (const auto& [op, xy] : langkah) {
                if (N n = gabung(op, xy.first, xy.second)) {
                    vector<N> berikut = sisa;
                    berikut.push_back(n);
                    rek(berikut, target, hasil);
                }
            }
        }
    }
}

/// Kembalikan daftar terurut ekspresi unik dari `nums` yang bernilai `target`.
///
/// Pada setiap langkah, dua angka dipilih lalu digabung dengan semua operator
/// (urutan terbalik dicoba untuk - dan /), sampai tersisa satu nilai.
vector<string> solve24(const vector<long long>& nums, long long target = 24) {
    vector<N> items;
    for (long long x : nums)
        items.push_back(make_shared<const Node>(Node{{x, 1}, 0, {}, to_string(x)}));
    map<string, string> hasil;  // bentuk kanonik -> teks terpendek
    rek(items, target, hasil);
    vector<string> teks;
    for (const auto& kv : hasil) teks.push_back(kv.second);
    sort(teks.begin(), teks.end());
    return teks;
}

/// Ubah teks (angka atau huruf A, J, Q, K) menjadi bilangan bulat.
optional<long long> baca_angka(string teks) {
    if (teks.size() == 1) {
        switch (toupper((unsigned char)teks[0])) {
            case 'A': return 1;
            case 'J': return 11;
            case 'Q': return 12;
            case 'K': return 13;
        }
    }
    try {
        size_t pos;
        long long v = stoll(teks, &pos);
        if (pos != teks.size()) return nullopt;
        return v;
    } catch (...) {
        return nullopt;
    }
}

/// Validasi satu baris input, cari solusinya, lalu cetak hasilnya.
void proses(const string& baris) {
    istringstream ss(baris);
    string kata;
    vector<long long> angka;
    bool valid = true;
    while (ss >> kata) {
        if (auto v = baca_angka(kata)) angka.push_back(*v);
        else valid = false;
    }
    if (!valid || angka.size() != 4) {
        cout << "Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).\n";
        return;
    }

    auto solusi = solve24(angka);
    if (solusi.empty()) cout << "Tidak ada solusi.\n";
    else cout << "Ditemukan " << solusi.size() << " solusi unik:\n";
    for (const auto& s : solusi) cout << "  " << s << " = 24\n";
}

int main() {
    string baris, pilihan;
    while (true) {
        cout << "Masukkan 4 angka (spasi): " << flush;
        if (!getline(cin, baris)) break;
        proses(baris);
        cout << "\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: " << flush;
        if (!getline(cin, pilihan)) break;
        if (!pilihan.empty() && (pilihan[0] == 'q' || pilihan[0] == 'Q')) break;
        cout << "\n";
    }
    return 0;
}
