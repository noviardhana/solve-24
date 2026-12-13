//! Solver permainan 24 dasar (tambah, kurang, kali, bagi).
//!
//! Kompilasi: rustc -O solve24_basic.rs

use std::collections::BTreeMap;
use std::io::{self, Write};
use std::rc::Rc;

/// Pecahan eksak (pembilang, penyebut) yang sederhana, penyebut > 0.
type Frac = (i128, i128);

struct Node {
    nilai: Frac,
    op: Option<char>,
    operand: Vec<Rc<Node>>,
    teks: String,
}

type N = Rc<Node>;

/// Sederhanakan pecahan; None jika penyebut 0.
fn pecahan(n: i128, d: i128) -> Option<Frac> {
    if d == 0 {
        return None;
    }
    let (mut x, mut y) = (n.unsigned_abs(), d.unsigned_abs());
    while y != 0 {
        (x, y) = (y, x % y);
    }
    let g = x as i128 * d.signum();
    Some((n / g, d / g))
}

/// Hitung `x op y`; None jika pembagian dengan nol atau overflow.
fn hitung(op: char, (a, b): Frac, (c, d): Frac) -> Option<Frac> {
    match op {
        '+' => pecahan(a.checked_mul(d)?.checked_add(c.checked_mul(b)?)?, b.checked_mul(d)?),
        '-' => pecahan(a.checked_mul(d)?.checked_sub(c.checked_mul(b)?)?, b.checked_mul(d)?),
        '*' => pecahan(a.checked_mul(c)?, b.checked_mul(d)?),
        _ => pecahan(a.checked_mul(d)?, b.checked_mul(c)?),
    }
}

/// Kembalikan teks node, diberi tanda kurung jika bukan angka tunggal.
fn kurung(n: &Node) -> String {
    if n.op.is_none() && !n.teks.starts_with('-') { n.teks.clone() } else { format!("({})", n.teks) }
}

/// Gabungkan dua node dengan operator `op`, hasilnya Node baru.
///
/// Untuk + dan *, operand diratakan dan diurutkan agar a+b sama dengan b+a
/// dan (a+b)+c sama dengan a+(b+c). Mengembalikan None jika pembagian dengan nol.
fn gabung(op: char, x: &N, y: &N) -> Option<N> {
    let nilai = hitung(op, x.nilai, y.nilai)?;
    let (operand, teks) = if op == '+' || op == '*' {
        let mut bagian: Vec<N> = Vec::new();
        for t in [x, y] {
            if t.op == Some(op) {
                bagian.extend(t.operand.iter().cloned());
            } else {
                bagian.push(t.clone());
            }
        }
        bagian.sort_by(|a, b| a.teks.cmp(&b.teks));
        let isi: Vec<String> = bagian.iter().map(|t| kurung(t)).collect();
        let teks = isi.join(&format!(" {op} "));
        (bagian, teks)
    } else {
        (vec![x.clone(), y.clone()], format!("{} {op} {}", kurung(x), kurung(y)))
    };
    Some(Rc::new(Node { nilai, op: Some(op), operand, teks }))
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
        if t.nilai.0 == 0 {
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
        b.nilai = (-b.nilai.0, b.nilai.1);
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
    if b.jenis == 'S' && b.nilai.0 <= 0 {
        let lawan = b.bagian.iter().map(|(s, t)| (-s, t.clone())).collect();
        let balik = rangkai_jumlah((-b.nilai.0, b.nilai.1), lawan);
        if b.nilai.0 < 0 || balik.kunci < b.kunci {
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
    if matches!(n.op, Some('+' | '-')) {
        for (i, t) in n.operand.iter().enumerate() {
            suku(bentuk(t), if n.op == Some('-') && i > 0 { -1 } else { 1 }, &mut bagian);
        }
        return rangkai_jumlah(n.nilai, bagian);
    }
    if matches!(n.op, Some('*' | '/')) {
        let mut neg = false;
        for (i, t) in n.operand.iter().enumerate() {
            neg ^= faktor(bentuk(t), if n.op == Some('/') && i > 0 { -1 } else { 1 }, &mut bagian);
        }
        for (e, t) in &mut bagian {
            if t.nilai.0 == t.nilai.1 {
                *e = 1;
            }
        }
        return rangkai('P', n.nilai, bagian, '*', '/', neg && n.nilai.0 != 0);
    }
    Bentuk { jenis: 'a', nilai: n.nilai, kunci: n.teks.clone(), bagian: Vec::new(), neg: false }
}

/// Simpan teks terpendek untuk tiap bentuk kanonik.
fn simpan(hasil: &mut BTreeMap<String, String>, n: &Node) {
    let lama = hasil.entry(kunci_unik(&bentuk(n))).or_insert_with(|| n.teks.clone());
    if (n.teks.len(), &n.teks) < (lama.len(), &*lama) {
        lama.clone_from(&n.teks);
    }
}

fn rek(items: &[N], target: i128, hasil: &mut BTreeMap<String, String>) {
    if items.len() == 1 {
        if items[0].nilai == (target, 1) {
            simpan(hasil, &items[0]);
        }
        return;
    }
    for i in 0..items.len() {
        for j in (i + 1)..items.len() {
            let (a, b) = (&items[i], &items[j]);
            let sisa: Vec<N> = items.iter().enumerate()
                .filter(|(k, _)| *k != i && *k != j)
                .map(|(_, t)| t.clone())
                .collect();
            for (op, x, y) in [('+', a, b), ('*', a, b), ('-', a, b),
                               ('-', b, a), ('/', a, b), ('/', b, a)] {
                if let Some(n) = gabung(op, x, y) {
                    let mut berikut = sisa.clone();
                    berikut.push(n);
                    rek(&berikut, target, hasil);
                }
            }
        }
    }
}

/// Kembalikan daftar terurut ekspresi unik dari `nums` yang bernilai `target`.
///
/// Pada setiap langkah, dua angka dipilih lalu digabung dengan semua operator
/// (urutan terbalik dicoba untuk - dan /), sampai tersisa satu nilai.
fn solve24(nums: &[i64], target: i128) -> Vec<String> {
    let items: Vec<N> = nums.iter()
        .map(|&x| Rc::new(Node { nilai: (x.into(), 1), op: None, operand: vec![], teks: x.to_string() }))
        .collect();
    let mut hasil = BTreeMap::new(); // bentuk kanonik -> teks terpendek
    rek(&items, target, &mut hasil);
    let mut teks: Vec<String> = hasil.into_values().collect();
    teks.sort();
    teks
}

/// Ubah teks (angka atau huruf A, J, Q, K) menjadi bilangan bulat.
fn baca_angka(teks: &str) -> Option<i64> {
    match teks.to_uppercase().as_str() {
        "A" => Some(1),
        "J" => Some(11),
        "Q" => Some(12),
        "K" => Some(13),
        _ => teks.parse().ok(),
    }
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

/// Validasi satu baris input, cari solusinya, lalu cetak hasilnya.
fn proses(baris: &str) {
    let angka: Option<Vec<i64>> = baris.split_whitespace().map(baca_angka).collect();
    let Some(angka) = angka.filter(|a| a.len() == 4) else {
        println!("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).");
        return;
    };

    let solusi = solve24(&angka, 24);
    if solusi.is_empty() {
        println!("Tidak ada solusi.");
    } else {
        println!("Ditemukan {} solusi unik:", solusi.len());
    }
    for s in &solusi {
        println!("  {s} = 24");
    }
}

fn main() {
    while let Some(baris) = tanya("Masukkan 4 angka (spasi): ") {
        proses(&baris);
        match tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ") {
            Some(p) if !p.starts_with(['q', 'Q']) => println!(),
            _ => break,
        }
    }
}
