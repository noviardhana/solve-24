//! Solver permainan 24 dengan operator yang diperluas.
//!
//! Operator biner : tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor,
//!                  dan (bitwise AND), atau (bitwise OR), gabung (penyambungan angka)
//! Operator unary : faktorial, akar (akar kuadrat), floor, ceil
//!
//! Kelompok siap pakai: DASAR (empat operasi biasa) dan SEMUA (semuanya).
//!
//! Aturan dan batasan (agar hasil tetap eksak dan pencarian terkendali):
//!   - Semua nilai berupa pecahan eksak (struct Frac berbasis i128).
//!     Operasi yang meluap (overflow) dianggap tidak valid dan dilewati.
//!   - pangkat: eksponen harus bilangan bulat, |eksponen| <= MAKS_EKSPONEN; a^1 dan
//!     1^b dilewati karena hanya mengulang nilai yang sama.
//!   - modulo, fpb, kpk, xor, dan, atau: operand harus bilangan bulat >= 0
//!     (fpb dan kpk >= 1, modulo dengan pembagi > 0).
//!   - faktorial: bilangan bulat 3..MAKS_FAKTORIAL (0!, 1!, 2! hanya mengulang nilai).
//!   - akar: hanya jika hasilnya rasional (kuadrat sempurna); 0 dan 1 dilewati.
//!   - floor dan ceil: hanya berguna pada nilai non-bulat.
//!   - gabung: hanya untuk kartu asli (atau hasil gabungan kartu), mis. 1 dan 2
//!     menjadi 12 atau 21. Pada teks, angka gabungan ditulis seperti angka biasa.
//!   - Operator unary tidak ditumpuk (tidak ada akar dari faktorial dan sebagainya).
//!   - Nilai antara dengan |nilai| > BATAS_NILAI dibuang.
//!
//! Tanpa kartu di argumen, program berjalan interaktif: setelah hasil keluar, tekan
//! Enter untuk input lagi atau ketik q untuk keluar.
//!
//! Kompilasi dan pemakaian:
//!     rustc -O solve24.rs
//!     ./solve24                                 (tanya 4 angka, semua operator)
//!     ./solve24 8 8 3 3 --operator dasar
//!     ./solve24 1 1 1 4 --operator tambah kurang kali bagi faktorial
//!     ./solve24 A Q K 8 --tampil 50 --maks-solusi 0

use std::collections::{HashMap, HashSet};
use std::io::{self, Write};
use std::process;
use std::rc::Rc;

const BINER: [&str; 12] = ["tambah", "kurang", "kali", "bagi", "pangkat", "modulo",
                           "fpb", "kpk", "xor", "dan", "atau", "gabung"];
const UNARY: [&str; 4] = ["faktorial", "akar", "floor", "ceil"];
const DASAR: [&str; 4] = ["tambah", "kurang", "kali", "bagi"];

const BATAS_NILAI: i128 = 10_000_000;
const MAKS_EKSPONEN: i128 = 10;
const MAKS_FAKTORIAL: i128 = 10;

fn semua() -> Vec<&'static str> {
    BINER.iter().chain(UNARY.iter()).copied().collect()
}

/// Operator sebagai enum agar perbandingan murah. Urutan sama dengan BINER lalu UNARY.
#[derive(Clone, Copy, PartialEq, Eq)]
enum Op { Tambah, Kurang, Kali, Bagi, Pangkat, Modulo, Fpb, Kpk, Xor, Dan, Atau, Gabung,
          Faktorial, Akar, Floor, Ceil }

const SEMUA_OP: [Op; 16] = [Op::Tambah, Op::Kurang, Op::Kali, Op::Bagi, Op::Pangkat, Op::Modulo,
    Op::Fpb, Op::Kpk, Op::Xor, Op::Dan, Op::Atau, Op::Gabung,
    Op::Faktorial, Op::Akar, Op::Floor, Op::Ceil];

impl Op {
    fn nama(self) -> &'static str {
        let i = self as usize;
        if i < BINER.len() { BINER[i] } else { UNARY[i - BINER.len()] }
    }

    fn is_unary(self) -> bool {
        matches!(self, Op::Faktorial | Op::Akar | Op::Floor | Op::Ceil)
    }

    fn is_atomik(self) -> bool {
        self.is_unary() || matches!(self, Op::Gabung | Op::Fpb | Op::Kpk)
    }
}

fn simbol(op: Op) -> &'static str {
    match op {
        Op::Tambah => "+",
        Op::Kurang => "-",
        Op::Kali => "*",
        Op::Bagi => "/",
        Op::Pangkat => "^",
        Op::Modulo => "%",
        Op::Xor => "xor",
        Op::Dan => "&",
        Op::Atau => "|",
        _ => unreachable!("operator tanpa simbol: {}", op.nama()),
    }
}

fn komutatif(op: Op) -> bool {
    matches!(op, Op::Tambah | Op::Kali | Op::Fpb | Op::Kpk | Op::Xor | Op::Dan | Op::Atau)
}

// ---------------------------------------------------------------- pecahan ------

fn fpb_int(a: i128, b: i128) -> i128 {
    let (mut x, mut y) = (a.unsigned_abs(), b.unsigned_abs());
    while y != 0 {
        (x, y) = (y, x % y);
    }
    x as i128
}

/// Akar kuadrat bulat (dibulatkan ke bawah) untuk n >= 0.
fn akar_bulat(n: i128) -> i128 {
    let mut x = (n as f64).sqrt() as i128;
    while x > 0 && x.checked_mul(x).map_or(true, |s| s > n) {
        x -= 1;
    }
    while (x + 1).checked_mul(x + 1).is_some_and(|s| s <= n) {
        x += 1;
    }
    x
}

/// Pecahan dalam bentuk paling sederhana dengan penyebut > 0.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
struct Frac {
    n: i128,
    d: i128,
}

impl Frac {
    /// Buat pecahan baru; None jika penyebut 0 atau nilai di luar jangkauan aman.
    fn new(n: i128, d: i128) -> Option<Frac> {
        if d == 0 || n == i128::MIN || d == i128::MIN {
            return None;
        }
        let tanda = if d < 0 { -1 } else { 1 };
        let g = fpb_int(n, d);
        Some(Frac { n: tanda * n / g, d: tanda * d / g })
    }

    fn bulat(v: i128) -> Option<Frac> {
        Frac::new(v, 1)
    }

    fn is_bulat(&self) -> bool {
        self.d == 1
    }

    fn is_nol(&self) -> bool {
        self.n == 0
    }

    fn is_satu(&self) -> bool {
        self.n == 1 && self.d == 1
    }

    fn ke_f64(&self) -> f64 {
        self.n as f64 / self.d as f64
    }

    fn lantai(&self) -> i128 {
        self.n.div_euclid(self.d)
    }

    fn atap(&self) -> i128 {
        -(-self.n).div_euclid(self.d)
    }

    /// true jika |nilai| > BATAS_NILAI.
    fn lampaui_batas(&self) -> bool {
        match BATAS_NILAI.checked_mul(self.d) {
            Some(p) => self.n.abs() > p,
            None => false,
        }
    }

    fn tambah(&self, o: &Frac) -> Option<Frac> {
        let g = fpb_int(self.d, o.d);
        let x = self.n.checked_mul(o.d / g)?;
        let y = o.n.checked_mul(self.d / g)?;
        Frac::new(x.checked_add(y)?, self.d.checked_mul(o.d / g)?)
    }

    fn kurang(&self, o: &Frac) -> Option<Frac> {
        self.tambah(&Frac::new(-o.n, o.d)?)
    }

    fn kali(&self, o: &Frac) -> Option<Frac> {
        let g1 = fpb_int(self.n, o.d);
        let g2 = fpb_int(o.n, self.d);
        let n = (self.n / g1).checked_mul(o.n / g2)?;
        let d = (self.d / g2).checked_mul(o.d / g1)?;
        Frac::new(n, d)
    }

    fn bagi(&self, o: &Frac) -> Option<Frac> {
        if o.is_nol() {
            return None;
        }
        self.kali(&Frac::new(o.d, o.n)?)
    }

    fn pangkat(&self, e: i128) -> Option<Frac> {
        let basis = if e >= 0 { *self } else { Frac::new(self.d, self.n)? };
        let mut h = Frac::bulat(1)?;
        for _ in 0..e.abs() {
            h = h.kali(&basis)?;
        }
        Some(h)
    }
}

// ------------------------------------------------------------ operasi nilai ---

/// Hitung a^b sesuai batasan modul; None jika tidak diizinkan.
fn hitung_pangkat(a: &Frac, b: &Frac) -> Option<Frac> {
    if !b.is_bulat() || a.is_satu() {
        return None;
    }
    let e = b.n;
    if e.abs() > MAKS_EKSPONEN || e == 1 || (a.is_nol() && e <= 0) {
        return None;
    }
    if !a.is_nol() && e as f64 * a.ke_f64().abs().log10() > (BATAS_NILAI as f64).log10() {
        return None;
    }
    a.pangkat(e)
}

/// Hitung `a op b`; None jika tidak valid.
fn hitung_biner(op: Op, a: &Frac, b: &Frac) -> Option<Frac> {
    match op {
        Op::Tambah => return a.tambah(b),
        Op::Kurang => return a.kurang(b),
        Op::Kali => return a.kali(b),
        Op::Bagi => return a.bagi(b),
        Op::Pangkat => return hitung_pangkat(a, b),
        _ => {}
    }
    // Operator lain butuh bilangan bulat >= 0.
    if !a.is_bulat() || !b.is_bulat() || a.n < 0 || b.n < 0 {
        return None;
    }
    let (i, j) = (a.n, b.n);
    match op {
        Op::Modulo if j > 0 => Frac::bulat(i % j),
        Op::Fpb | Op::Kpk if i != 0 && j != 0 => {
            let g = fpb_int(i, j);
            if op == Op::Fpb { Frac::bulat(g) } else { Frac::bulat((i / g).checked_mul(j)?) }
        }
        Op::Xor => Frac::bulat(i ^ j),
        Op::Dan => Frac::bulat(i & j),
        Op::Atau => Frac::bulat(i | j),
        _ => None,
    }
}

/// Hitung operator unary `op` pada `a`; None jika tidak valid atau sepele.
fn hitung_unary(op: Op, a: &Frac) -> Option<Frac> {
    match op {
        Op::Faktorial => {
            if a.is_bulat() && (3..=MAKS_FAKTORIAL).contains(&a.n) {
                Frac::bulat((1..=a.n).product())
            } else {
                None
            }
        }
        Op::Akar => {
            if a.n <= 0 || a.is_satu() {
                return None;
            }
            let (rn, rd) = (akar_bulat(a.n), akar_bulat(a.d));
            if rn * rn == a.n && rd * rd == a.d { Frac::new(rn, rd) } else { None }
        }
        _ => {
            // floor dan ceil
            if a.is_bulat() {
                None
            } else {
                Frac::bulat(if op == Op::Floor { a.lantai() } else { a.atap() })
            }
        }
    }
}

// ---------------------------------------------------------------- node ---------

struct Node {
    nilai: Frac,
    op: Option<Op>,
    operand: Vec<Rc<Node>>,
    teks: String,
}

type N = Rc<Node>;

fn node(nilai: Frac, op: Option<Op>, operand: Vec<N>, teks: String) -> N {
    Rc::new(Node { nilai, op, operand, teks })
}

/// Teks node, diberi kurung jika bukan bentuk atomik atau berupa angka negatif.
fn kurung(n: &Node) -> String {
    let atomik = n.op.map_or(true, |op| op.is_atomik());
    if atomik && !n.teks.starts_with('-') { n.teks.clone() } else { format!("({})", n.teks) }
}

/// Gabungkan node `x` dan `y` dengan operator biner `op`; None jika tidak valid.
///
/// Operator komutatif sekaligus asosiatif diratakan dan diurutkan agar ekspresi
/// setara (a+b dan b+a, (a+b)+c dan a+(b+c)) memiliki teks yang sama.
fn gabung(op: Op, x: &N, y: &N) -> Option<N> {
    if op == Op::Gabung {
        let boleh = |t: &N| matches!(t.op, None | Some(Op::Gabung));
        if !boleh(x) || !boleh(y) {
            return None;
        }
        let teks = format!("{}{}", x.teks, y.teks);
        let v: i128 = teks.parse().ok()?;
        if v > BATAS_NILAI {
            return None;
        }
        return Some(node(Frac::bulat(v)?, Some(Op::Gabung), vec![x.clone(), y.clone()], teks));
    }

    let nilai = hitung_biner(op, &x.nilai, &y.nilai)?;
    if nilai.lampaui_batas() {
        return None;
    }
    let (anak, teks) = if komutatif(op) {
        let mut anak: Vec<N> = Vec::new();
        for t in [x, y] {
            if t.op == Some(op) {
                anak.extend(t.operand.iter().cloned());
            } else {
                anak.push(t.clone());
            }
        }
        anak.sort_by(|a, b| a.teks.cmp(&b.teks));
        let teks = if op == Op::Fpb || op == Op::Kpk {
            let isi: Vec<&str> = anak.iter().map(|t| t.teks.as_str()).collect();
            format!("{}({})", op.nama(), isi.join(", "))
        } else {
            let isi: Vec<String> = anak.iter().map(|t| kurung(t)).collect();
            isi.join(&format!(" {} ", simbol(op)))
        };
        (anak, teks)
    } else {
        let teks = format!("{} {} {}", kurung(x), simbol(op), kurung(y));
        (vec![x.clone(), y.clone()], teks)
    };
    Some(node(nilai, Some(op), anak, teks))
}

/// Kembalikan `n` beserta variannya setelah dikenai satu operator unary.
///
/// Node yang sudah berupa hasil unary tidak ditumpuk lagi.
fn varian(n: &N, unary: &[Op]) -> Vec<N> {
    let mut hasil = vec![n.clone()];
    if n.op.is_some_and(|op| op.is_unary()) {
        return hasil;
    }
    for &op in unary {
        if let Some(nilai) = hitung_unary(op, &n.nilai) {
            if nilai.lampaui_batas() {
                continue;
            }
            let teks = match op {
                Op::Faktorial => format!("{}!", kurung(n)),
                Op::Akar => format!("sqrt({})", n.teks),
                _ => format!("{}({})", op.nama(), n.teks),
            };
            hasil.push(node(nilai, Some(op), vec![n.clone()], teks));
        }
    }
    hasil
}

// ------------------------------------------------------------- bentuk unik ---
// Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
// rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
// negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
#[derive(Clone)]
struct Bentuk {
    jenis: char, // 'S' rantai +/-, 'P' rantai */, 'a' atom
    nilai: Frac,
    kunci: String,
    bagian: Vec<(i8, Bentuk)>,
    neg: bool,
}

fn kunci_unik(b: &Bentuk) -> String {
    format!("{}{}", if b.neg { "-" } else { "" }, b.kunci)
}

fn rangkai(jenis: char, nilai: Frac, mut bagian: Vec<(i8, Bentuk)>, plus: char, minus: char, neg: bool) -> Bentuk {
    bagian.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.kunci.cmp(&b.1.kunci)));
    let mut kunci = format!("{jenis}(");
    for (arah, t) in &bagian {
        kunci.push(if *arah < 0 { minus } else { plus });
        kunci.push_str(&t.kunci);
    }
    kunci.push(')');
    Bentuk { jenis, nilai, kunci, bagian, neg }
}

fn rangkai_jumlah(nilai: Frac, mut bagian: Vec<(i8, Bentuk)>) -> Bentuk {
    for (s, t) in &mut bagian {
        if t.nilai.n == 0 {
            *s = 1;
        }
    }
    rangkai('S', nilai, bagian, '+', '-', false)
}

/// Tambahkan suku-suku yang disumbangkan `b` ke sebuah rantai +/-.
fn suku(mut b: Bentuk, tanda: i8, keluar: &mut Vec<(i8, Bentuk)>) {
    if b.jenis == 'S' {
        keluar.extend(b.bagian.into_iter().map(|(s, t)| (tanda * s, t)));
    } else if b.neg {
        b.nilai = Frac { n: -b.nilai.n, d: b.nilai.d };
        b.neg = false;
        keluar.push((-tanda, b));
    } else {
        keluar.push((tanda, b));
    }
}

/// Tambahkan faktor dari `b` ke rantai */; true jika tandanya terbalik.
fn faktor(b: Bentuk, pangkat: i8, keluar: &mut Vec<(i8, Bentuk)>) -> bool {
    if b.jenis == 'P' {
        let neg = b.neg;
        keluar.extend(b.bagian.into_iter().map(|(e, t)| (pangkat * e, t)));
        return neg;
    }
    if b.jenis == 'S' && b.nilai.n <= 0 {
        let lawan = b.bagian.iter().map(|(s, t)| (-s, t.clone())).collect();
        let balik = rangkai_jumlah(Frac { n: -b.nilai.n, d: b.nilai.d }, lawan);
        if b.nilai.n < 0 || balik.kunci < b.kunci {
            keluar.push((pangkat, balik));
            return true;
        }
    }
    keluar.push((pangkat, b));
    false
}

/// Bentuk kanonik dari node ekspresi.
fn bentuk(n: &Node) -> Bentuk {
    let mut bagian = Vec::new();
    if matches!(n.op, Some(Op::Tambah | Op::Kurang)) {
        for (i, t) in n.operand.iter().enumerate() {
            suku(bentuk(t), if n.op == Some(Op::Kurang) && i > 0 { -1 } else { 1 }, &mut bagian);
        }
        return rangkai_jumlah(n.nilai, bagian);
    }
    if matches!(n.op, Some(Op::Kali | Op::Bagi)) {
        let mut neg = false;
        for (i, t) in n.operand.iter().enumerate() {
            neg ^= faktor(bentuk(t), if n.op == Some(Op::Bagi) && i > 0 { -1 } else { 1 }, &mut bagian);
        }
        for (e, t) in &mut bagian {
            if t.nilai.n == t.nilai.d {
                *e = 1;
            }
        }
        return rangkai('P', n.nilai, bagian, '*', '/', neg && n.nilai.n != 0);
    }
    let kunci = match n.op {
        None | Some(Op::Gabung) => n.teks.clone(),
        Some(op) => {
            let mut args: Vec<String> = n.operand.iter().map(|t| kunci_unik(&bentuk(t))).collect();
            if komutatif(op) {
                args.sort();
            }
            format!("{}({})", op.nama(), args.join(","))
        }
    };
    Bentuk { jenis: 'a', nilai: n.nilai, kunci, bagian: Vec::new(), neg: false }
}

/// Simpan teks terpendek untuk tiap bentuk kanonik.
fn simpan(hasil: &mut HashMap<String, String>, n: &Node) {
    let lama = hasil.entry(kunci_unik(&bentuk(n))).or_insert_with(|| n.teks.clone());
    if (n.teks.len(), &n.teks) < (lama.len(), &*lama) {
        lama.clone_from(&n.teks);
    }
}

// --------------------------------------------------------------- pencarian ----

struct Pencari {
    target: Frac,
    biner: Vec<Op>,
    unary: Vec<Op>,
    maks_solusi: usize,
    hasil: HashMap<String, String>, // bentuk kanonik -> teks terpendek
    dilihat: HashSet<String>,
    cukup: bool,
}

impl Pencari {
    /// Penggabungan terakhir: apakah `x op y` (atau varian unary-nya) bisa bernilai target?
    fn layak(&self, op: Op, x: &N, y: &N) -> bool {
        if op == Op::Gabung {
            return true;
        }
        hitung_biner(op, &x.nilai, &y.nilai).is_some_and(|v| {
            v == self.target || self.unary.iter().any(|u| hitung_unary(*u, &v) == Some(self.target))
        })
    }

    fn rek(&mut self, items: Vec<N>) {
        if items.len() == 1 {
            let n = &items[0];
            if n.nilai == self.target && self.dilihat.insert(n.teks.clone()) {
                simpan(&mut self.hasil, n);
                if self.maks_solusi != 0 && self.hasil.len() >= self.maks_solusi {
                    self.cukup = true;
                }
            }
            return;
        }
        for i in 0..items.len() {
            for j in (i + 1)..items.len() {
                let sisa: Vec<N> = items.iter().enumerate()
                    .filter(|(k, _)| *k != i && *k != j)
                    .map(|(_, t)| t.clone())
                    .collect();
                let (a, b) = (&items[i], &items[j]);
                for op in self.biner.clone() {
                    let urutan: &[(&N, &N)] = if komutatif(op) { &[(a, b)] } else { &[(a, b), (b, a)] };
                    for &(x, y) in urutan {
                        if sisa.is_empty() && !self.layak(op, x, y) {
                            continue;
                        }
                        let Some(n) = gabung(op, x, y) else { continue };
                        for v in varian(&n, &self.unary) {
                            let mut berikut = sisa.clone();
                            berikut.push(v);
                            self.rek(berikut);
                            if self.cukup {
                                return;
                            }
                        }
                    }
                }
            }
        }
    }
}

/// Cari ekspresi unik dari `kartu` yang bernilai `target`.
///
/// Hanya operator di daftar yang diizinkan yang dipakai (lihat DASAR, SEMUA).
/// Pencarian berhenti setelah batas solusi tercapai (0 berarti cari semuanya).
/// Hasil diurutkan dari yang terpendek.
fn solve24(kartu: &[i128], target: i128, operator: &[&'static str], maks_solusi: usize) -> Vec<String> {
    let Some(target) = Frac::bulat(target) else { return Vec::new() };
    let mut p = Pencari {
        target,
        biner: SEMUA_OP.iter().copied().filter(|o| !o.is_unary() && operator.contains(&o.nama())).collect(),
        unary: SEMUA_OP.iter().copied().filter(|o| o.is_unary() && operator.contains(&o.nama())).collect(),
        maks_solusi,
        hasil: HashMap::new(),
        dilihat: HashSet::new(),
        cukup: false,
    };

    // Setiap kartu bisa dipakai apa adanya atau dengan satu operator unary.
    let mut kombinasi: Vec<Vec<N>> = vec![Vec::new()];
    for &k in kartu {
        let Some(f) = Frac::bulat(k) else { return Vec::new() };
        let pilihan = varian(&node(f, None, Vec::new(), k.to_string()), &p.unary);
        kombinasi = kombinasi.iter()
            .flat_map(|awal| pilihan.iter().map(move |v| {
                let mut c = awal.clone();
                c.push(v.clone());
                c
            }))
            .collect();
    }
    let mut dilihat = HashSet::new();
    for mut kombo in kombinasi {
        kombo.sort_by(|a, b| a.teks.cmp(&b.teks));
        let kunci: Vec<&str> = kombo.iter().map(|t| t.teks.as_str()).collect();
        if !dilihat.insert(kunci.join("\0")) {
            continue;
        }
        p.rek(kombo);
        if p.cukup {
            break;
        }
    }
    let mut hasil: Vec<String> = p.hasil.into_values().collect();
    hasil.sort_by(|a, b| a.len().cmp(&b.len()).then_with(|| a.cmp(b)));
    hasil
}

// --------------------------------------------------------------------- CLI ----

/// Ubah daftar teks (angka atau huruf A, J, Q, K) menjadi 4 bilangan bulat.
fn baca_kartu(teks: &[String]) -> Option<Vec<i128>> {
    let kartu: Option<Vec<i128>> = teks.iter().map(|x| match x.to_uppercase().as_str() {
        "A" => Some(1),
        "J" => Some(11),
        "Q" => Some(12),
        "K" => Some(13),
        _ => x.trim().parse().ok(),
    }).collect();
    kartu.filter(|k| k.len() == 4)
}

fn gagal(pesan: &str) -> ! {
    eprintln!("{pesan}");
    process::exit(2);
}

/// Ubah nilai opsi menjadi angka; keluar dengan pesan jika tidak valid.
fn angka<T: std::str::FromStr>(opsi: &str, v: &str) -> T {
    v.parse().unwrap_or_else(|_| {
        gagal(&format!("{opsi} butuh bilangan bulat (>= 0 untuk --tampil dan --maks-solusi)."))
    })
}

fn bantuan() -> String {
    format!(
        "Solver permainan 24 dengan operator diperluas\n\n\
         Pemakaian: solve24 [kartu ...] [opsi]\n\n\
         \x20 kartu                 4 kartu (angka atau A, J, Q, K)\n\
         \x20 --target N            target (default 24)\n\
         \x20 --operator OP ...     'dasar', 'semua', atau nama operator: {}\n\
         \x20 --tampil N            jumlah ekspresi yang dicetak (default 20)\n\
         \x20 --maks-solusi N       berhenti setelah N solusi (default 1000, 0 = tanpa batas)\n\
         \x20 -h, --help            tampilkan bantuan ini",
        semua().join(" ")
    )
}

/// Cetak pertanyaan lalu baca satu baris; None jika input sudah habis (EOF).
fn tanya(pertanyaan: &str) -> Option<String> {
    print!("{pertanyaan}");
    io::stdout().flush().ok();
    let mut baris = String::new();
    match io::stdin().read_line(&mut baris) {
        Ok(0) | Err(_) => None,
        Ok(_) => Some(baris),
    }
}

/// Validasi satu set kartu, cari solusinya, lalu cetak hasilnya.
fn proses(teks: &[String], target: i128, operator: &[&'static str], tampil: usize, maks_solusi: usize) {
    let Some(kartu) = baca_kartu(teks) else {
        println!("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).");
        return;
    };

    let solusi = solve24(&kartu, target, operator, maks_solusi);
    if solusi.is_empty() {
        println!("Tidak ada solusi.");
        return;
    }
    let batas = if maks_solusi != 0 && solusi.len() >= maks_solusi { " (pencarian dihentikan di batas)" } else { "" };
    println!("Ditemukan {} solusi unik{}; terpendek lebih dulu:", solusi.len(), batas);
    for s in solusi.iter().take(tampil) {
        println!("  {s} = {target}");
    }
    if solusi.len() > tampil {
        println!("  ... dan {} lainnya", solusi.len() - tampil);
    }
}

/// Baca argumen terminal, lalu jalankan sekali atau masuk mode interaktif.
fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let (mut target, mut tampil, mut maks_solusi): (i128, usize, usize) = (24, 20, 1000);
    let mut ops_teks: Vec<String> = vec!["semua".into()];
    let mut kartu_teks: Vec<String> = Vec::new();

    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        match a {
            "-h" | "--help" => {
                println!("{}", bantuan());
                return;
            }
            "--operator" => {
                let mut ops = Vec::new();
                while i + 1 < args.len() && !args[i + 1].starts_with("--") {
                    i += 1;
                    ops.push(args[i].clone());
                }
                if ops.is_empty() {
                    gagal("--operator butuh minimal satu nilai.");
                }
                ops_teks = ops;
            }
            "--target" | "--tampil" | "--maks-solusi" => {
                let v = args.get(i + 1).map(|s| s.as_str()).unwrap_or("");
                i += 1;
                match a {
                    "--target" => target = angka(a, v),
                    "--tampil" => tampil = angka(a, v),
                    _ => maks_solusi = angka(a, v),
                }
            }
            _ if a.starts_with("--") => gagal(&format!("Opsi tidak dikenal: {a}")),
            _ => kartu_teks.push(a.to_string()),
        }
        i += 1;
    }

    let semua_op = semua();
    let operator: Vec<&'static str> = match ops_teks.iter().map(String::as_str).collect::<Vec<_>>()[..] {
        ["dasar"] => DASAR.to_vec(),
        ["semua"] => semua_op.clone(),
        _ => {
            let tidak_dikenal: Vec<&str> = ops_teks.iter().map(String::as_str)
                .filter(|o| !semua_op.contains(o)).collect();
            if !tidak_dikenal.is_empty() {
                println!("Operator tidak dikenal: {}", tidak_dikenal.join(", "));
                return;
            }
            semua_op.iter().copied().filter(|o| ops_teks.iter().any(|t| t == o)).collect()
        }
    };

    // Dengan kartu di argumen: jalankan sekali, lalu selesai.
    if !kartu_teks.is_empty() {
        proses(&kartu_teks, target, &operator, tampil, maks_solusi);
        return;
    }

    // Mode interaktif: ulangi sampai pengguna memilih keluar.
    loop {
        let Some(baris) = tanya("Masukkan 4 angka (spasi): ") else { break };
        let teks: Vec<String> = baris.split_whitespace().map(String::from).collect();
        proses(&teks, target, &operator, tampil, maks_solusi);
        match tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ") {
            Some(p) if !p.starts_with(['q', 'Q']) => println!(),
            _ => break,
        }
    }
}
