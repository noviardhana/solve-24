//! Analysis of the 24 game over all four-card hands with values 1..max.
//!
//! Seven analyses:
//!   1. Hand difficulty (number of unique solutions per hand)
//!   2. Hands solvable only through fractional intermediate values
//!   3. Solvability against targets 1..100
//!   4. Operator usage (+, -, *, /)
//!   5. Solution complexity (parenthesis pairs and expression-tree depth)
//!   6. Effect of card range and repeated cards
//!   7. Solver computational cost
//!
//! Hand weighting (--bobot option):
//!   dek      each value has 4 physical cards (52-card deck). This is the default.
//!   seragam  every value combination is equally likely.
//!
//! Charts are written directly as SVG; only the Rust standard library is needed.
//! The text summary is also saved to <folder>/ringkasan_rs.txt.
//!
//! Build:  rustc --edition 2021 -O analisis/analisis24.rs
//! Usage:  ./analisis24
//!         ./analisis24 --bobot seragam --maks 9 --folder hasil/hasil_seragam
//!         ./analisis24 --tanpa-grafik
//!         ./analisis24 --jobs 4
//!
//! Percentages in the output are weighted, except analysis 7 (solver cost),
//! which is computed per hand type without weights.

use std::cmp::Ordering;
use std::collections::{BTreeMap, BTreeSet};
use std::fmt::Write as _;
use std::fs;
use std::path::Path;
use std::process;
use std::sync::atomic::{AtomicUsize, Ordering as Urutan};
use std::sync::Arc;
use std::time::Instant;

const OPERATOR: [char; 4] = ['+', '-', '*', '/'];
const NAMA_POLA: [&str; 5] = ["semua beda", "satu pasang", "dua pasang", "tiga kembar", "empat kembar"];

// =============================================================== FRACTIONS ===
fn gcd(a: i64, b: i64) -> i64 {
    let (mut a, mut b) = (a.abs(), b.abs());
    while b != 0 {
        let t = a % b;
        a = b;
        b = t;
    }
    a
}

/// Exact fraction; always reduced, with a positive denominator.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
struct Frac {
    n: i64,
    d: i64,
}

impl Frac {
    fn new(a: i64, b: i64) -> Frac {
        let (mut n, mut d) = (a, b);
        if d < 0 {
            n = -n;
            d = -d;
        }
        let g = gcd(n, d);
        if g > 1 {
            n /= g;
            d /= g;
        }
        Frac { n, d }
    }
    fn int(a: i64) -> Frac {
        Frac { n: a, d: 1 }
    }
    fn sama(&self, x: i64) -> bool {
        self.d == 1 && self.n == x
    }
    fn add(self, o: Frac) -> Frac {
        Frac::new(self.n * o.d + o.n * self.d, self.d * o.d)
    }
    fn sub(self, o: Frac) -> Frac {
        Frac::new(self.n * o.d - o.n * self.d, self.d * o.d)
    }
    fn mul(self, o: Frac) -> Frac {
        Frac::new(self.n * o.n, self.d * o.d)
    }
    /// The caller must ensure `o.n != 0`.
    fn div(self, o: Frac) -> Frac {
        Frac::new(self.n * o.d, self.d * o.n)
    }
}

impl Ord for Frac {
    fn cmp(&self, o: &Frac) -> Ordering {
        (self.n as i128 * o.d as i128).cmp(&(o.n as i128 * self.d as i128))
    }
}

impl PartialOrd for Frac {
    fn partial_cmp(&self, o: &Frac) -> Option<Ordering> {
        Some(self.cmp(o))
    }
}

// ================================================================= SOLVER ===
// Canonical (strict) form of a node, used to count unique solutions.
// Each node is a sign times a non-negative body. + and - chains become one
// sum, * and / chains one product. Dividing by 1 equals multiplying by 1,
// subtracting 0 equals adding 0, and sign pairs cancel, so
// (a-b)*(c-d) equals (b-a)*(d-c).
#[derive(Clone)]
struct Butir {
    teks: String,
    netral: bool, // a 0 term or a 1 factor
}

struct Bentuk {
    tanda: i64,
    jenis: char,       // '\0' number, '+' sum, '*' product
    atas: Vec<Butir>,  // added terms or numerator factors
    bawah: Vec<Butir>, // subtracted terms or denominator factors
    teks: String,
}

/// Canonical form of `x op y`, whose value is `nilai`.
fn bentuk(op: char, x: &Node, y: &Node, nilai: Frac) -> Bentuk {
    let jenis = if op == '+' || op == '-' { '+' } else { '*' };
    let (mut atas, mut bawah) = (Vec::<Butir>::new(), Vec::<Butir>::new());
    let mut tanda = 1;
    for (i, anak) in [x, y].iter().enumerate() {
        let k = &anak.kanon;
        let mut balik = i == 1 && (op == '-' || op == '/');
        if jenis == '+' {
            balik = anak.nilai.n != 0 && ((k.tanda < 0) != balik);
        } else {
            tanda *= k.tanda;
        }
        let (u, v) = if k.jenis == jenis {
            (k.atas.clone(), k.bawah.clone())
        } else {
            let netral = if jenis == '+' { anak.nilai.n == 0 } else { anak.nilai.n.abs() == anak.nilai.d };
            let teks = if k.jenis == '\0' { k.teks.clone() } else { format!("({})", k.teks) };
            (vec![Butir { teks, netral }], Vec::new())
        };
        let (ke_atas, ke_bawah) = if balik { (v, u) } else { (u, v) };
        atas.extend(ke_atas);
        bawah.extend(ke_bawah);
    }
    atas.extend(bawah.iter().filter(|t| t.netral).cloned());
    bawah.retain(|t| !t.netral);
    atas.sort_by(|a, b| a.teks.cmp(&b.teks));
    bawah.sort_by(|a, b| a.teks.cmp(&b.teks));

    let tulis = |a: &[Butir], b: &[Butir]| -> String {
        let (sambung, lawan) = if jenis == '+' { (" + ", " - ") } else { (" * ", " / ") };
        let mut s = a.iter().map(|t| t.teks.as_str()).collect::<Vec<_>>().join(sambung);
        for t in b {
            s += lawan;
            s += &t.teks;
        }
        s
    };

    if jenis == '+' {
        if nilai.n < 0 {
            std::mem::swap(&mut atas, &mut bawah);
            tanda = -1;
        } else if nilai.n == 0 && !bawah.is_empty() && tulis(&bawah, &atas) < tulis(&atas, &bawah) {
            std::mem::swap(&mut atas, &mut bawah);
        }
    } else if nilai.n == 0 {
        tanda = 1;
    }
    let teks = tulis(&atas, &bawah);
    Bentuk { tanda, jenis, atas, bawah, teks }
}

struct Node {
    nilai: Frac,
    op: char, // '\0' for a single number
    operand: Vec<Arc<Node>>,
    teks: String,
    frac: bool, // contains a non-integer intermediate value
    kedalaman: i32,
    kanon: Bentuk,
}

fn kurung(n: &Node) -> String {
    if n.op == '\0' {
        n.teks.clone()
    } else {
        format!("({})", n.teks)
    }
}

/// Combine x and y with op. For + and *, operands are flattened and sorted so
/// equivalent expressions produce the same text. Returns None on division by zero.
fn gabung(op: char, x: &Arc<Node>, y: &Arc<Node>) -> Option<Arc<Node>> {
    let mut anak: Vec<Arc<Node>> = Vec::new();
    let mut teks = String::new();
    let nilai;
    if op == '+' || op == '*' {
        for t in [x, y] {
            if t.op == op {
                anak.extend(t.operand.iter().cloned());
            } else {
                anak.push(Arc::clone(t));
            }
        }
        anak.sort_by(|a, b| a.teks.cmp(&b.teks)); // sort_by is stable
        let mut v = Frac::int(if op == '+' { 0 } else { 1 });
        for t in &anak {
            v = if op == '+' { v.add(t.nilai) } else { v.mul(t.nilai) };
        }
        nilai = v;
        for (i, t) in anak.iter().enumerate() {
            if i > 0 {
                teks.push(' ');
                teks.push(op);
                teks.push(' ');
            }
            teks.push_str(&kurung(t));
        }
    } else {
        if op == '/' && y.nilai.n == 0 {
            return None;
        }
        anak = vec![Arc::clone(x), Arc::clone(y)];
        nilai = if op == '-' { x.nilai.sub(y.nilai) } else { x.nilai.div(y.nilai) };
        teks = format!("{} {} {}", kurung(x), op, kurung(y));
    }
    let mut frac = nilai.d != 1;
    let mut dalam = 0;
    for t in &anak {
        frac = frac || t.frac;
        dalam = dalam.max(t.kedalaman);
    }
    let kanon = bentuk(op, x, y, nilai);
    Some(Arc::new(Node { nilai, op, operand: anak, teks, frac, kedalaman: 1 + dalam, kanon }))
}

fn rek(
    items: &[Arc<Node>],
    target: i64,
    hasil: &mut BTreeMap<String, Arc<Node>>,
    unik: &mut BTreeSet<String>,
    panggilan: &mut i64,
) {
    *panggilan += 1;
    if items.len() == 1 {
        if items[0].nilai.sama(target) {
            hasil.insert(items[0].teks.clone(), Arc::clone(&items[0]));
            let k = &items[0].kanon;
            unik.insert(if k.tanda > 0 { k.teks.clone() } else { format!("-({})", k.teks) });
        }
        return;
    }
    const OPS: [char; 6] = ['+', '*', '-', '-', '/', '/'];
    for i in 0..items.len() {
        for j in (i + 1)..items.len() {
            let (a, b) = (&items[i], &items[j]);
            let mut sisa: Vec<Arc<Node>> = items
                .iter()
                .enumerate()
                .filter(|(k, _)| *k != i && *k != j)
                .map(|(_, x)| Arc::clone(x))
                .collect();
            for (m, &op) in OPS.iter().enumerate() {
                let balik = m == 3 || m == 5;
                let (x, y) = if balik { (b, a) } else { (a, b) };
                if items.len() == 2 {
                    // Last level: check the value first; build the node only on a hit.
                    if op == '/' && y.nilai.n == 0 {
                        continue;
                    }
                    let v = match op {
                        '+' => x.nilai.add(y.nilai),
                        '*' => x.nilai.mul(y.nilai),
                        '-' => x.nilai.sub(y.nilai),
                        _ => x.nilai.div(y.nilai),
                    };
                    if !v.sama(target) {
                        *panggilan += 1;
                        continue;
                    }
                }
                let n = gabung(op, x, y);
                if let Some(n) = n {
                    sisa.push(n);
                    rek(&sisa, target, hasil, unik, panggilan);
                    sisa.pop();
                }
            }
        }
    }
}

/// Expressions with distinct text that evaluate to the target, the unique
/// canonical solutions, and the call count.
fn solve24(kartu: &[i64], target: i64) -> (Vec<Arc<Node>>, Vec<String>, i64) {
    let items: Vec<Arc<Node>> = kartu
        .iter()
        .map(|&x| {
            Arc::new(Node { nilai: Frac::int(x), op: '\0', operand: vec![], teks: x.to_string(), frac: false, kedalaman: 0,
                kanon: Bentuk { tanda: 1, jenis: '\0', atas: vec![], bawah: vec![], teks: x.to_string() } })
        })
        .collect();
    let mut hasil = BTreeMap::new();
    let mut panggilan = 0;
    let mut unik = BTreeSet::new();
    rek(&items, target, &mut hasil, &mut unik, &mut panggilan);
    (hasil.into_values().collect(), unik.into_iter().collect(), panggilan)
}

type Memo = BTreeMap<Vec<Frac>, Arc<BTreeSet<Frac>>>;

/// Set of all values reachable from `items` (sorted), memoized.
fn terjangkau(items: &[Frac], memo: &mut Memo) -> Arc<BTreeSet<Frac>> {
    if let Some(ada) = memo.get(items) {
        return Arc::clone(ada);
    }
    let mut hasil = BTreeSet::new();
    if items.len() == 1 {
        hasil.insert(items[0]);
    } else {
        for i in 0..items.len() {
            for j in (i + 1)..items.len() {
                let (a, b) = (items[i], items[j]);
                let mut kandidat = BTreeSet::new();
                kandidat.insert(a.add(b));
                kandidat.insert(a.mul(b));
                kandidat.insert(a.sub(b));
                kandidat.insert(b.sub(a));
                if b.n != 0 {
                    kandidat.insert(a.div(b));
                }
                if a.n != 0 {
                    kandidat.insert(b.div(a));
                }
                for n in kandidat {
                    let mut baru: Vec<Frac> = items
                        .iter()
                        .enumerate()
                        .filter(|(k, _)| *k != i && *k != j)
                        .map(|(_, x)| *x)
                        .collect();
                    let pos = baru.partition_point(|x| *x <= n);
                    baru.insert(pos, n);
                    let sub = terjangkau(&baru, memo);
                    hasil.extend(sub.iter().copied());
                }
            }
        }
    }
    let hasil = Arc::new(hasil);
    memo.insert(items.to_vec(), Arc::clone(&hasil));
    hasil
}

// ============================================================ DATA & WEIGHTING
struct Jenis {
    kartu: Vec<i64>,
    bobot: i64,
}

struct Tangan {
    kartu: Vec<i64>,
    bobot: i64,
    solusi: Vec<Arc<Node>>,
    unik: Vec<String>,
    waktu: f64, // seconds
    panggilan: i64,
}

impl Tangan {
    fn solvable(&self) -> bool {
        !self.solusi.is_empty()
    }
    fn hanya_pecahan(&self) -> bool {
        self.solvable() && self.solusi.iter().all(|s| s.frac)
    }
    fn kurung_min(&self) -> i64 {
        self.solusi.iter().map(|s| s.teks.matches('(').count() as i64).min().unwrap_or(1000)
    }
    fn kedalaman_min(&self) -> i64 {
        self.solusi.iter().map(|s| s.kedalaman as i64).min().unwrap_or(1000)
    }
    /// Index into NAMA_POLA.
    fn pola(&self) -> usize {
        let mut hitung: BTreeMap<i64, usize> = BTreeMap::new();
        for &v in &self.kartu {
            *hitung.entry(v).or_insert(0) += 1;
        }
        let terbanyak = hitung.values().copied().max().unwrap_or(0);
        match hitung.len() {
            4 => 0,
            3 => 1,
            2 => {
                if terbanyak == 2 {
                    2
                } else {
                    3
                }
            }
            _ => 4,
        }
    }
}

/// Number of physical hands from a 52-card deck: product of C(4, m) per value.
fn bobot_dek(kartu: &[i64]) -> i64 {
    const C4: [i64; 5] = [1, 4, 6, 4, 1];
    let mut hitung: BTreeMap<i64, usize> = BTreeMap::new();
    for &v in kartu {
        *hitung.entry(v).or_insert(0) += 1;
    }
    hitung.values().map(|&m| C4[m]).product()
}

fn semua_tangan(maks: i64, bobot: &str) -> Vec<Jenis> {
    let mut daftar = Vec::new();
    for a in 1..=maks {
        for b in a..=maks {
            for c in b..=maks {
                for d in c..=maks {
                    let k = vec![a, b, c, d];
                    let w = if bobot == "dek" { bobot_dek(&k) } else { 1 };
                    daftar.push(Jenis { kartu: k, bobot: w });
                }
            }
        }
    }
    daftar
}

fn selesaikan(j: &Jenis, target: i64) -> Tangan {
    let t0 = Instant::now();
    let (solusi, unik, panggilan) = solve24(&j.kartu, target);
    let waktu = t0.elapsed().as_secs_f64();
    Tangan { kartu: j.kartu.clone(), bobot: j.bobot, solusi, unik, waktu, panggilan }
}

/// Solves every hand, using `jobs` threads. The order of `daftar` is kept.
fn kumpulkan_data(daftar: &[Jenis], target: i64, jobs: usize) -> Vec<Tangan> {
    if jobs <= 1 {
        return daftar.iter().map(|j| selesaikan(j, target)).collect();
    }
    let berikut = AtomicUsize::new(0);
    let kerja = || {
        let mut bagian = Vec::new();
        loop {
            let i = berikut.fetch_add(1, Urutan::Relaxed);
            match daftar.get(i) {
                Some(j) => bagian.push((i, selesaikan(j, target))),
                None => return bagian,
            }
        }
    };
    let mut semua: Vec<(usize, Tangan)> = std::thread::scope(|s| {
        let pekerja: Vec<_> = (0..jobs.min(daftar.len())).map(|_| s.spawn(&kerja)).collect();
        pekerja.into_iter().flat_map(|p| p.join().expect("thread gagal")).collect()
    });
    semua.sort_by_key(|(i, _)| *i);
    semua.into_iter().map(|(_, t)| t).collect()
}

fn persen(bagian: f64, total: f64) -> f64 {
    if total != 0.0 {
        100.0 * bagian / total
    } else {
        0.0
    }
}

/// Sum of the weights of hands that satisfy the predicate.
fn bobot_jika<F: Fn(&Tangan) -> bool>(data: &[Tangan], syarat: F) -> i64 {
    data.iter().filter(|t| syarat(t)).map(|t| t.bobot).sum()
}

// ========================================================= SEVEN ANALYSES ===
struct Ringkas {
    rata: f64,
    maks: f64,
    panggilan: f64,
}

struct Pola {
    nama: &'static str,
    muncul: f64,
    solvable: f64,
}

struct Hasil {
    dist: BTreeMap<usize, i64>, // solution count -> weight
    jenis_tersulit: usize,
    jenis_pecahan: usize,
    rasio_pecahan: BTreeMap<i64, f64>,
    target: BTreeMap<i64, f64>,
    pemakaian: [i64; 4],
    bisa_tanpa: [i64; 4],
    wajib: [i64; 4],
    bobot_solvable: i64,
    kurung_min: BTreeMap<i64, i64>,
    dalam_min: BTreeMap<i64, i64>,
    per_jangkauan: Vec<(i64, f64)>,
    per_pola: Vec<Pola>,
    komputasi: Vec<(&'static str, Ringkas)>,
}

fn analisis_target(daftar: &[Jenis]) -> BTreeMap<i64, f64> {
    let mut hitung: BTreeMap<i64, i64> = BTreeMap::new();
    let mut total = 0i64;
    let mut memo = Memo::new();
    for j in daftar {
        let k: Vec<Frac> = j.kartu.iter().map(|&x| Frac::int(x)).collect();
        let nilai = terjangkau(&k, &mut memo);
        for tg in 1..=100 {
            if nilai.contains(&Frac::int(tg)) {
                *hitung.entry(tg).or_insert(0) += j.bobot;
            }
        }
        total += j.bobot;
    }
    (1..=100).map(|tg| (tg, persen(hitung.get(&tg).copied().unwrap_or(0) as f64, total as f64))).collect()
}

fn ringkas<F: Fn(&Tangan) -> bool>(data: &[Tangan], syarat: F) -> Ringkas {
    let mut r = Ringkas { rata: 0.0, maks: 0.0, panggilan: 0.0 };
    let mut n = 0;
    for t in data.iter().filter(|t| syarat(t)) {
        n += 1;
        r.rata += t.waktu * 1000.0;
        r.maks = r.maks.max(t.waktu * 1000.0);
        r.panggilan += t.panggilan as f64;
    }
    if n > 0 {
        r.rata /= n as f64;
        r.panggilan /= n as f64;
    }
    r
}

fn jalankan_analisis(data: &[Tangan], daftar: &[Jenis], maks: i64) -> Hasil {
    let mut h = Hasil {
        dist: BTreeMap::new(),
        jenis_tersulit: 0,
        jenis_pecahan: 0,
        rasio_pecahan: BTreeMap::new(),
        target: BTreeMap::new(),
        pemakaian: [0; 4],
        bisa_tanpa: [0; 4],
        wajib: [0; 4],
        bobot_solvable: bobot_jika(data, |t| t.solvable()),
        kurung_min: BTreeMap::new(),
        dalam_min: BTreeMap::new(),
        per_jangkauan: Vec::new(),
        per_pola: Vec::new(),
        komputasi: Vec::new(),
    };

    // (1), (2), (4), (5)
    for t in data {
        *h.dist.entry(t.unik.len()).or_insert(0) += t.bobot;
        if t.unik.len() == 1 {
            h.jenis_tersulit += 1;
        }
        if !t.solvable() {
            continue;
        }
        if t.hanya_pecahan() {
            h.jenis_pecahan += 1;
        }
        for (i, op) in OPERATOR.iter().enumerate() {
            let token = format!(" {} ", op);
            let mut muncul = 0i64;
            let mut ada_tanpa = false;
            for s in &t.solusi {
                if !s.teks.contains(token.as_str()) {
                    ada_tanpa = true;
                }
            }
            for s in &t.unik {
                muncul += s.matches(token.as_str()).count() as i64;
            }
            h.pemakaian[i] += t.bobot * muncul;
            if ada_tanpa {
                h.bisa_tanpa[i] += t.bobot;
            } else {
                h.wajib[i] += t.bobot;
            }
        }
        *h.kurung_min.entry(t.kurung_min()).or_insert(0) += t.bobot;
        *h.dalam_min.entry(t.kedalaman_min()).or_insert(0) += t.bobot;
    }
    for v in 1..=maks {
        let punya = |t: &Tangan| t.solvable() && t.kartu.contains(&v);
        h.rasio_pecahan.insert(
            v,
            persen(
                bobot_jika(data, |t| punya(t) && t.hanya_pecahan()) as f64,
                bobot_jika(data, punya) as f64,
            ),
        );
    }

    // (3)
    h.target = analisis_target(daftar);

    // (6); cards are sorted, so kartu[3] is the highest value
    for n in [9, 10, 13] {
        if n > maks {
            continue;
        }
        h.per_jangkauan.push((
            n,
            persen(
                bobot_jika(data, |t| t.kartu[3] <= n && t.solvable()) as f64,
                bobot_jika(data, |t| t.kartu[3] <= n) as f64,
            ),
        ));
    }
    let total = bobot_jika(data, |_| true) as f64;
    for (i, nama) in NAMA_POLA.iter().enumerate() {
        let semua = bobot_jika(data, |t| t.pola() == i) as f64;
        let bisa = bobot_jika(data, |t| t.pola() == i && t.solvable()) as f64;
        h.per_pola.push(Pola { nama, muncul: persen(semua, total), solvable: persen(bisa, semua) });
    }

    // (7)
    h.komputasi = vec![
        ("solvable", ringkas(data, |t| t.solvable())),
        ("tidak solvable", ringkas(data, |t| !t.solvable())),
        ("semua", ringkas(data, |_| true)),
    ];
    h
}

// ================================================================= OUTPUT ===
fn angka(x: f64, desimal: usize) -> String {
    format!("{:.*}", desimal, x)
}

/// Map keys sorted by value, descending; ties keep key order.
fn urut_menurun(m: &BTreeMap<i64, f64>) -> Vec<i64> {
    let mut kunci: Vec<i64> = m.keys().copied().collect();
    kunci.sort_by(|a, b| m[b].partial_cmp(&m[a]).unwrap_or(Ordering::Equal));
    kunci
}

fn cetak_ringkasan(h: &Hasil, data: &[Tangan], target: i64) -> String {
    let mut s = String::new();
    let total: i64 = data.iter().map(|t| t.bobot).sum();
    let jenis_ok = data.iter().filter(|t| t.solvable()).count();
    let n = h.bobot_solvable as f64;
    writeln!(
        s,
        "Jenis kombinasi kartu: {} | solvable untuk {}: {} jenis; berbobot {}%",
        data.len(),
        target,
        jenis_ok,
        angka(persen(n, total as f64), 1)
    )
    .unwrap();

    let satu = h.dist.get(&1).copied().unwrap_or(0) as f64;
    let jumlah: f64 = h.dist.iter().map(|(&k, &v)| k as f64 * v as f64).sum();
    let maks_solusi = h.dist.keys().next_back().copied().unwrap_or(0);
    write!(
        s,
        "\n[1] Kesulitan\n  kombinasi kartu dengan tepat 1 solusi: {} jenis, {}% dari kombinasi solvable\n  rata-rata solusi per kombinasi solvable: {}; maksimum: {}\n",
        h.jenis_tersulit,
        angka(persen(satu, n), 1),
        angka(if n > 0.0 { jumlah / n } else { 0.0 }, 1),
        maks_solusi
    )
    .unwrap();

    let bobot_pecahan = bobot_jika(data, |t| t.hanya_pecahan()) as f64;
    write!(
        s,
        "\n[2] Hanya lewat pecahan\n  {} jenis kombinasi kartu, {}% dari kombinasi solvable\n  kartu dengan porsi tertinggi: ",
        h.jenis_pecahan,
        angka(persen(bobot_pecahan, n), 1)
    )
    .unwrap();
    let tinggi = urut_menurun(&h.rasio_pecahan);
    let teks: Vec<String> =
        tinggi.iter().take(3).map(|k| format!("{} ({}%)", k, angka(h.rasio_pecahan[k], 1))).collect();
    s.push_str(&teks.join(", "));

    let urut = urut_menurun(&h.target);
    s.push_str("\n\n[3] Target 1-100\n");
    if let Some(nilai) = h.target.get(&target) {
        let posisi = urut.iter().position(|&x| x == target).unwrap_or(0);
        writeln!(s, "  target {}: {}% (peringkat {} dari {})", target, angka(*nilai, 1), posisi + 1, h.target.len())
            .unwrap();
    }
    let daftar_target = |awal: usize| -> String {
        urut.iter()
            .skip(awal)
            .take(5)
            .map(|k| format!("{} ({}%)", k, angka(h.target[k], 1)))
            .collect::<Vec<_>>()
            .join(", ")
    };
    writeln!(s, "  tertinggi: {}", daftar_target(0)).unwrap();
    writeln!(s, "  terendah : {}", daftar_target(urut.len().saturating_sub(5))).unwrap();

    let jumlah_pakai: i64 = h.pemakaian.iter().sum();
    s.push_str("\n[4] Operator (porsi pemakaian | bisa tanpa | wajib, dari kombinasi solvable)\n");
    for (i, op) in OPERATOR.iter().enumerate() {
        writeln!(
            s,
            "  {}: {:5.1}% | {:5.1}% | {:5.1}%",
            op,
            persen(h.pemakaian[i] as f64, jumlah_pakai as f64),
            persen(h.bisa_tanpa[i] as f64, n),
            persen(h.wajib[i] as f64, n)
        )
        .unwrap();
    }

    let cetak_map = |m: &BTreeMap<i64, i64>| -> String {
        let isi: Vec<String> = m.iter().map(|(k, &v)| format!("{}: '{}%'", k, angka(persen(v as f64, n), 1))).collect();
        format!("{{{}}}", isi.join(", "))
    };
    s.push_str("\n[5] Kompleksitas (solusi paling sederhana, % kombinasi solvable)\n");
    writeln!(s, "  pasang kurung minimum: {}", cetak_map(&h.kurung_min)).unwrap();
    writeln!(s, "  kedalaman minimum    : {}", cetak_map(&h.dalam_min)).unwrap();

    s.push_str("\n[6] Jangkauan & kartu kembar\n  jangkauan: ");
    let j: Vec<String> = h.per_jangkauan.iter().map(|(m, v)| format!("1-{}: {}%", m, angka(*v, 1))).collect();
    s.push_str(&j.join(", "));
    s.push_str("\n  pola     : ");
    let p: Vec<String> = h
        .per_pola
        .iter()
        .map(|p| format!("{}: {}% solvable (muncul {}%)", p.nama, angka(p.solvable, 1), angka(p.muncul, 2)))
        .collect();
    s.push_str(&p.join(", "));

    s.push_str("\n\n[7] Komputasi (per jenis kombinasi kartu, tanpa bobot)\n");
    for (nama, k) in &h.komputasi {
        writeln!(
            s,
            "  {:<15} rata-rata {:.2} ms, maks {:.2} ms, panggilan rata-rata {:.0}",
            nama, k.rata, k.maks, k.panggilan
        )
        .unwrap();
    }
    s
}

fn simpan_csv(data: &[Tangan], path: &Path) -> Result<(), String> {
    let mut f = String::from("tangan,bobot,jumlah_solusi,hanya_pecahan,kurung_min,kedalaman_min,waktu_ms,panggilan\r\n");
    for t in data {
        let kartu: Vec<String> = t.kartu.iter().map(|k| k.to_string()).collect();
        let (km, kd) = if t.solvable() {
            (t.kurung_min().to_string(), t.kedalaman_min().to_string())
        } else {
            (String::new(), String::new())
        };
        write!(
            f,
            "{},{},{},{},{},{},{},{}\r\n",
            kartu.join(" "),
            t.bobot,
            t.unik.len(),
            t.hanya_pecahan() as i32,
            km,
            kd,
            angka(t.waktu * 1000.0, 3),
            t.panggilan
        )
        .unwrap();
    }
    fs::write(path, f).map_err(|e| format!("tidak bisa menulis {}: {}", path.display(), e))
}

// ============================================================ SVG CHARTS ====
const BIRU: &str = "#2a78d6";
const MERAH: &str = "#e34948";

#[derive(Default)]
struct Panel {
    judul: String,
    label_x: String,
    label_y: String,
    label: Vec<String>, // X-axis labels (one per value)
    nilai: Vec<f64>,
    garis: bool,         // false: bars; true: line
    sorot: Option<usize>, // index of the highlighted point (line chart)
    nama_sorot: String,
}

fn teks_svg(x: f64, y: f64, isi: &str, atribut: &str) -> String {
    format!("<text x=\"{}\" y=\"{}\" {}>{}</text>\n", angka(x, 1), angka(y, 1), atribut, isi)
}

fn garis_svg(x1: f64, y1: f64, x2: f64, y2: f64, warna: &str) -> String {
    format!(
        "<line x1=\"{}\" y1=\"{}\" x2=\"{}\" y2=\"{}\" stroke=\"{}\"/>\n",
        angka(x1, 1),
        angka(y1, 1),
        angka(x2, 1),
        angka(y2, 1),
        warna
    )
}

/// A "round" Y-axis step (1, 2, 2.5, 5 x 10^k), giving about 5 gridlines.
fn langkah_bagus(maks: f64) -> f64 {
    let kasar = maks / 5.0;
    let pangkat = 10f64.powf(kasar.log10().floor());
    for f in [1.0, 2.0, 2.5, 5.0] {
        if kasar <= f * pangkat {
            return f * pangkat;
        }
    }
    10.0 * pangkat
}

fn gambar_panel(p: &Panel, x0: f64, lebar: f64, tinggi: f64) -> String {
    // Long labels on many bars are tilted so they do not overlap.
    let miring = p.label.len() > 3 && p.label.iter().any(|s| s.len() > 8);
    let kiri = x0 + 62.0;
    let kanan = x0 + lebar - 14.0;
    let atas = 40.0;
    let bawah = tinggi - if miring { 78.0 } else { 52.0 };
    let n = p.nilai.len();

    let mut maks = p.nilai.iter().copied().fold(0.0, f64::max);
    if maks <= 0.0 {
        maks = 1.0;
    }
    let langkah = langkah_bagus(maks * 1.05);
    let mut puncak = (maks * 1.05 / langkah).ceil() * langkah;
    // Percentage charts never need to exceed 100.
    if p.label_y.contains('%') && maks <= 100.0 && puncak > 100.0 {
        puncak = 100.0;
    }
    let desimal = if (langkah - langkah.round()).abs() < 1e-9 {
        0
    } else {
        ((-langkah.log10()).ceil() as i64 + 1).max(1) as usize
    };
    let pos_y = |v: f64| bawah - v / puncak * (bawah - atas);

    let mut s = teks_svg((kiri + kanan) / 2.0, 22.0, &p.judul, "text-anchor=\"middle\" font-size=\"13\" font-weight=\"bold\"");
    for i in 0..=((puncak / langkah).round() as i64) {
        let y = pos_y(i as f64 * langkah);
        s += &garis_svg(kiri, y, kanan, y, "#e4e4e0");
        s += &teks_svg(kiri - 6.0, y + 4.0, &angka(i as f64 * langkah, desimal), "text-anchor=\"end\"");
    }

    let slot = if n > 0 { (kanan - kiri) / n as f64 } else { 0.0 };
    let pos_x = |i: usize| kiri + (i as f64 + 0.5) * slot;
    // If labels are too crowded, show only every `lompat`-th label.
    let lompat: usize = if p.garis {
        10
    } else if slot > 0.0 && slot < 24.0 {
        (24.0 / slot).ceil() as usize
    } else {
        1
    };

    let mut titik = String::new();
    for i in 0..n {
        let (x, y) = (pos_x(i), pos_y(p.nilai[i]));
        let tip = format!("<title>{}: {}</title>", p.label[i], angka(p.nilai[i], 1));
        if p.garis {
            write!(titik, "{},{} ", angka(x, 2), angka(y, 2)).unwrap();
        } else {
            write!(
                s,
                "<rect x=\"{}\" y=\"{}\" width=\"{}\" height=\"{}\" fill=\"{}\">{}</rect>\n",
                angka(x - slot * 0.4, 2),
                angka(y, 2),
                angka(slot * 0.8, 2),
                angka(bawah - y, 2),
                BIRU,
                tip
            )
            .unwrap();
        }
        // Line chart: labels at 1, 10, 20, ...; bar chart: every `lompat`-th.
        let tampil = if p.garis { i == 0 || (i + 1) % lompat == 0 } else { i % lompat == 0 };
        if tampil {
            if miring {
                let atribut = format!(
                    "text-anchor=\"end\" transform=\"rotate(-25 {} {})\"",
                    angka(x, 1),
                    angka(bawah + 16.0, 1)
                );
                s += &teks_svg(x, bawah + 16.0, &p.label[i], &atribut);
            } else {
                s += &teks_svg(x, bawah + 16.0, &p.label[i], "text-anchor=\"middle\"");
            }
        }
    }
    if p.garis {
        write!(s, "<polyline points=\"{}\" fill=\"none\" stroke=\"{}\" stroke-width=\"2\"/>\n", titik, BIRU).unwrap();
        // Transparent circles so each point shows its value on hover.
        for i in 0..n {
            write!(
                s,
                "<circle cx=\"{}\" cy=\"{}\" r=\"4\" fill=\"transparent\"><title>{}: {}</title></circle>\n",
                angka(pos_x(i), 2),
                angka(pos_y(p.nilai[i]), 2),
                p.label[i],
                angka(p.nilai[i], 1)
            )
            .unwrap();
        }
    }
    if let Some(sr) = p.sorot.filter(|&i| i < n) {
        write!(
            s,
            "<circle cx=\"{}\" cy=\"{}\" r=\"5\" fill=\"{}\"><title>{}: {}</title></circle>\n",
            angka(pos_x(sr), 2),
            angka(pos_y(p.nilai[sr]), 2),
            MERAH,
            p.nama_sorot,
            angka(p.nilai[sr], 1)
        )
        .unwrap();
        write!(s, "<circle cx=\"{}\" cy=\"{}\" r=\"5\" fill=\"{}\"/>\n", angka(kanan - 40.0, 1), angka(atas + 10.0, 1), MERAH)
            .unwrap();
        s += &teks_svg(kanan - 30.0, atas + 14.0, &p.nama_sorot, "");
    }
    s += &garis_svg(kiri, bawah, kanan, bawah, "#555555");

    if !p.label_x.is_empty() {
        s += &teks_svg((kiri + kanan) / 2.0, tinggi - 12.0, &p.label_x, "text-anchor=\"middle\"");
    }
    if !p.label_y.is_empty() {
        let (x, y) = (x0 + 16.0, (atas + bawah) / 2.0);
        let atribut = format!("text-anchor=\"middle\" transform=\"rotate(-90 {} {})\"", angka(x, 1), angka(y, 1));
        s += &teks_svg(x, y, &p.label_y, &atribut);
    }
    s
}

/// One SVG file holding one or more panels side by side.
fn simpan_svg(path: &Path, panel: &[Panel], lebar: i32) -> Result<(), String> {
    let tinggi = 400;
    let mut f = format!(
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"{l}\" height=\"{t}\" viewBox=\"0 0 {l} {t}\" font-family=\"sans-serif\" font-size=\"11\" fill=\"#222222\">\n<rect width=\"100%\" height=\"100%\" fill=\"#ffffff\"/>\n",
        l = lebar,
        t = tinggi
    );
    let w = lebar as f64 / panel.len() as f64;
    for (i, p) in panel.iter().enumerate() {
        f += &gambar_panel(p, i as f64 * w, w, tinggi as f64);
    }
    f.push_str("</svg>\n");
    fs::write(path, f).map_err(|e| format!("tidak bisa menulis {}: {}", path.display(), e))
}

fn buat_panel(judul: &str, label_x: &str, label_y: &str, isi: Vec<(String, f64)>) -> Panel {
    Panel {
        judul: judul.to_string(),
        label_x: label_x.to_string(),
        label_y: label_y.to_string(),
        label: isi.iter().map(|(l, _)| l.clone()).collect(),
        nilai: isi.iter().map(|(_, v)| *v).collect(),
        ..Panel::default()
    }
}

fn buat_grafik(h: &Hasil, data: &[Tangan], folder: &Path, target: i64) -> Result<(), String> {
    let total = bobot_jika(data, |_| true) as f64;
    let n = h.bobot_solvable as f64;

    // Fill empty solution counts with zero so the X axis stays numeric.
    let awal = h.dist.keys().next().copied().unwrap_or(0);
    let akhir = h.dist.keys().next_back().copied().unwrap_or(0);
    let dist_penuh: Vec<(String, f64)> = (awal..=akhir)
        .map(|i| (i.to_string(), persen(h.dist.get(&i).copied().unwrap_or(0) as f64, total)))
        .collect();
    simpan_svg(
        &folder.join("1_kesulitan.svg"),
        &[buat_panel("1. Jumlah solusi unik per kombinasi kartu", "Jumlah solusi", "% kombinasi", dist_penuh)],
        800,
    )?;

    let pecahan: Vec<(String, f64)> = h.rasio_pecahan.iter().map(|(k, v)| (k.to_string(), *v)).collect();
    simpan_svg(
        &folder.join("2_pecahan.svg"),
        &[buat_panel("2. % kombinasi solvable yang hanya lewat pecahan, per kartu", "Nilai kartu", "%", pecahan)],
        800,
    )?;

    let tg_isi: Vec<(String, f64)> = h.target.iter().map(|(k, v)| (k.to_string(), *v)).collect();
    let mut tg = buat_panel("3. % kombinasi solvable menurut target", "Target", "%", tg_isi);
    tg.garis = true;
    if (1..=100).contains(&target) {
        tg.sorot = Some((target - 1) as usize);
        tg.nama_sorot = target.to_string();
    }
    simpan_svg(&folder.join("3_target.svg"), &[tg], 900)?;

    let jumlah_pakai: i64 = h.pemakaian.iter().sum();
    let a_isi: Vec<(String, f64)> = OPERATOR
        .iter()
        .enumerate()
        .map(|(i, op)| (op.to_string(), persen(h.pemakaian[i] as f64, jumlah_pakai as f64)))
        .collect();
    let b_isi: Vec<(String, f64)> =
        OPERATOR.iter().enumerate().map(|(i, op)| (op.to_string(), persen(h.wajib[i] as f64, n))).collect();
    simpan_svg(
        &folder.join("4_operator.svg"),
        &[
            buat_panel("4a. Porsi pemakaian operator", "", "%", a_isi),
            buat_panel("4b. % kombinasi yang WAJIB memakainya", "", "%", b_isi),
        ],
        900,
    )?;

    let kurung: Vec<(String, f64)> = h.kurung_min.iter().map(|(k, v)| (k.to_string(), persen(*v as f64, n))).collect();
    let dalam: Vec<(String, f64)> = h.dalam_min.iter().map(|(k, v)| (k.to_string(), persen(*v as f64, n))).collect();
    simpan_svg(
        &folder.join("5_kompleksitas.svg"),
        &[
            buat_panel("5a. Pasang kurung minimum", "Pasang kurung", "% kombinasi solvable", kurung),
            buat_panel("5b. Kedalaman pohon minimum", "Kedalaman", "% kombinasi solvable", dalam),
        ],
        900,
    )?;

    let j_isi: Vec<(String, f64)> = h.per_jangkauan.iter().map(|(m, v)| (format!("1-{}", m), *v)).collect();
    let q_isi: Vec<(String, f64)> = h.per_pola.iter().map(|p| (p.nama.to_string(), p.solvable)).collect();
    simpan_svg(
        &folder.join("6_jangkauan.svg"),
        &[
            buat_panel("6a. % solvable menurut jangkauan kartu", "", "%", j_isi),
            buat_panel("6b. % solvable menurut pola kartu kembar", "", "%", q_isi),
        ],
        1000,
    )?;

    let w_isi: Vec<(String, f64)> = h.komputasi.iter().take(2).map(|(k, r)| (k.to_string(), r.rata)).collect();
    let c_isi: Vec<(String, f64)> = h.komputasi.iter().take(2).map(|(k, r)| (k.to_string(), r.panggilan)).collect();
    simpan_svg(
        &folder.join("7_komputasi.svg"),
        &[
            buat_panel("7a. Waktu rata-rata per kombinasi kartu", "", "ms", w_isi),
            buat_panel("7b. Panggilan rekursi rata-rata", "", "Panggilan", c_isi),
        ],
        800,
    )?;
    Ok(())
}

// =================================================================== MAIN ===
const BANTUAN: &str = "Analisis permainan 24
  --maks N          nilai kartu tertinggi, 1..100 (default 13)
  --target N        target utama (default 24)
  --bobot MODE      dek | seragam (default dek)
  --folder NAMA     folder keluaran (default hasil/hasil_rs)
  --jobs N          jumlah thread (default 1)
  --tanpa-grafik    lewati pembuatan grafik
";

fn baca_int(opsi: &str, s: &str) -> Result<i64, String> {
    s.parse::<i64>().map_err(|_| format!("nilai {} harus bilangan bulat: {}", opsi, s))
}

fn jalankan() -> Result<(), String> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let (mut maks, mut target, mut jobs) = (13i64, 24i64, 1i64);
    let (mut bobot, mut folder) = (String::from("dek"), String::from("hasil/hasil_rs"));
    let mut grafik = true;
    let mut i = 0;
    while i < args.len() {
        let opsi = args[i].as_str();
        match opsi {
            "-h" | "--help" => {
                print!("{}", BANTUAN);
                return Ok(());
            }
            "--tanpa-grafik" => grafik = false,
            "--maks" | "--target" | "--bobot" | "--folder" | "--jobs" => {
                i += 1;
                let v = args.get(i).ok_or_else(|| format!("{} butuh nilai", opsi))?;
                match opsi {
                    "--maks" => maks = baca_int(opsi, v)?,
                    "--target" => target = baca_int(opsi, v)?,
                    "--bobot" => bobot = v.clone(),
                    "--jobs" => jobs = baca_int(opsi, v)?,
                    _ => folder = v.clone(),
                }
            }
            _ => return Err(format!("opsi tidak dikenal: {}", opsi)),
        }
        i += 1;
    }
    if !(1..=100).contains(&maks) {
        return Err("--maks harus 1..100".into());
    }
    if bobot != "dek" && bobot != "seragam" {
        return Err("--bobot harus dek atau seragam".into());
    }

    if jobs < 1 {
        return Err("--jobs minimal 1".into());
    }

    let dir = Path::new(&folder);
    fs::create_dir_all(dir).map_err(|e| format!("tidak bisa membuat folder {}: {}", folder, e))?;
    let daftar = semua_tangan(maks, &bobot);
    let data = kumpulkan_data(&daftar, target, jobs as usize);
    let hasil = jalankan_analisis(&data, &daftar, maks);

    let teks = format!("Pembobotan: {} | kartu 1-{}\n{}", bobot, maks, cetak_ringkasan(&hasil, &data, target));
    print!("{}", teks);
    fs::write(dir.join("ringkasan_rs.txt"), &teks).map_err(|e| format!("tidak bisa menulis ringkasan_rs.txt: {}", e))?;
    simpan_csv(&data, &dir.join("tangan.csv"))?;
    if grafik {
        buat_grafik(&hasil, &data, dir, target)?;
    }
    println!("\nHasil disimpan di folder '{}'.", folder);
    Ok(())
}

fn main() {
    if let Err(e) = jalankan() {
        eprintln!("Galat: {}", e);
        process::exit(1);
    }
}
