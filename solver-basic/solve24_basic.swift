// Basic 24 game solver (+ - * /), interactive.
//
// Swift port of solve24_basic.py (the reference implementation).
//
// Build:  swiftc -O solve24_basic.swift -o solve24_basic_swift      (add .exe on Windows)
// Usage:  ./solve24_basic_swift
//
// Enter four cards separated by spaces: integers or A, J, Q, K (A = 1, J = 11,
// Q = 12, K = 13). Press Enter to go again, or type q then Enter to quit.
//
// Arithmetic uses exact 64-bit fractions. An operation that would overflow is
// skipped, so very large inputs may miss some solutions.

import Foundation

let PETA: [String: Int] = ["A": 1, "J": 11, "Q": 12, "K": 13]
let TARGET = 24

// =============================================================== FRACTIONS ===
func gcd(_ a: Int, _ b: Int) -> Int {
    var a = abs(a), b = abs(b)
    while b != 0 { (a, b) = (b, a % b) }
    return a
}

/// Exact fraction; always reduced, with a positive denominator.
struct Pecahan: Equatable {
    let n: Int
    let d: Int

    /// Returns nil if normalizing the sign would overflow. The caller must ensure `d != 0`.
    static func buat(_ n: Int, _ d: Int) -> Pecahan? {
        var n = n, d = d
        if n == Int.min || d == Int.min { return nil }
        if d < 0 { n = -n; d = -d }
        let g = gcd(n, d)
        if g > 1 { n /= g; d /= g }
        return Pecahan(n: n, d: d)
    }
}

// Each operation returns nil on overflow.
func tambah(_ a: Pecahan, _ b: Pecahan) -> Pecahan? {
    let (p, o1) = a.n.multipliedReportingOverflow(by: b.d)
    let (q, o2) = b.n.multipliedReportingOverflow(by: a.d)
    let (s, o3) = p.addingReportingOverflow(q)
    let (d, o4) = a.d.multipliedReportingOverflow(by: b.d)
    if o1 || o2 || o3 || o4 { return nil }
    return Pecahan.buat(s, d)
}

func kurang(_ a: Pecahan, _ b: Pecahan) -> Pecahan? {
    let (p, o1) = a.n.multipliedReportingOverflow(by: b.d)
    let (q, o2) = b.n.multipliedReportingOverflow(by: a.d)
    let (s, o3) = p.subtractingReportingOverflow(q)
    let (d, o4) = a.d.multipliedReportingOverflow(by: b.d)
    if o1 || o2 || o3 || o4 { return nil }
    return Pecahan.buat(s, d)
}

func kali(_ a: Pecahan, _ b: Pecahan) -> Pecahan? {
    let (n, o1) = a.n.multipliedReportingOverflow(by: b.n)
    let (d, o2) = a.d.multipliedReportingOverflow(by: b.d)
    if o1 || o2 { return nil }
    return Pecahan.buat(n, d)
}

/// The caller must ensure `b.n != 0`.
func bagi(_ a: Pecahan, _ b: Pecahan) -> Pecahan? {
    let (n, o1) = a.n.multipliedReportingOverflow(by: b.d)
    let (d, o2) = a.d.multipliedReportingOverflow(by: b.n)
    if o1 || o2 { return nil }
    return Pecahan.buat(n, d)
}

// ================================================================= SOLVER ===
/// Expression node; `op` is nil for a single number.
final class Node {
    let nilai: Pecahan
    let op: Character?
    let operand: [Node]
    let teks: String

    init(nilai: Pecahan, op: Character?, operand: [Node], teks: String) {
        self.nilai = nilai
        self.op = op
        self.operand = operand
        self.teks = teks
    }
}

/// Node text, wrapped in parentheses unless it is a single number.
func kurung(_ n: Node) -> String { n.op == nil && !n.teks.hasPrefix("-") ? n.teks : "(" + n.teks + ")" }

/// Combine two nodes with `op` and return a new Node.
///
/// For + and *, operands are flattened and sorted so a+b equals b+a and
/// (a+b)+c equals a+(b+c). Returns nil on division by zero or overflow.
func gabung(_ op: Character, _ x: Node, _ y: Node) -> Node? {
    if op == "+" || op == "*" {
        var bagian: [Node] = []
        for t in [x, y] {
            if t.op == op { bagian.append(contentsOf: t.operand) } else { bagian.append(t) }
        }
        bagian.sort { $0.teks < $1.teks }
        var nilai = Pecahan(n: op == "+" ? 0 : 1, d: 1)
        for t in bagian {
            guard let v = (op == "+") ? tambah(nilai, t.nilai) : kali(nilai, t.nilai) else { return nil }
            nilai = v
        }
        return Node(nilai: nilai, op: op, operand: bagian,
                    teks: bagian.map(kurung).joined(separator: " \(op) "))
    }
    if op == "/" && y.nilai.n == 0 { return nil }
    guard let nilai = (op == "-") ? kurang(x.nilai, y.nilai) : bagi(x.nilai, y.nilai) else { return nil }
    return Node(nilai: nilai, op: op, operand: [x, y], teks: kurung(x) + " \(op) " + kurung(y))
}

// Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
// rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
// negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
final class Bentuk {
    let jenis: Character // "S" rantai +/-, "P" rantai */, "a" atom
    let nilai: Pecahan
    let kunci: String
    let bagian: [(Int, Bentuk)]
    let neg: Bool

    init(_ jenis: Character, _ nilai: Pecahan, _ kunci: String, _ bagian: [(Int, Bentuk)] = [], _ neg: Bool = false) {
        self.jenis = jenis
        self.nilai = nilai
        self.kunci = kunci
        self.bagian = bagian
        self.neg = neg
    }
}

func kunciUnik(_ b: Bentuk) -> String { (b.neg ? "-" : "") + b.kunci }

func rangkai(_ jenis: Character, _ nilai: Pecahan, _ bagian: [(Int, Bentuk)],
             _ plus: String, _ minus: String, _ neg: Bool = false) -> Bentuk {
    let urut = bagian.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.kunci < $1.1.kunci }
    let isi = urut.map { ($0.0 < 0 ? minus : plus) + $0.1.kunci }.joined()
    return Bentuk(jenis, nilai, "\(jenis)(\(isi))", urut, neg)
}

func rangkaiJumlah(_ nilai: Pecahan, _ bagian: [(Int, Bentuk)]) -> Bentuk {
    rangkai("S", nilai, bagian.map { ($0.1.nilai.n == 0 ? 1 : $0.0, $0.1) }, "+", "-")
}

/// Suku-suku yang disumbangkan `b` ke sebuah rantai +/-.
func suku(_ b: Bentuk, _ tanda: Int) -> [(Int, Bentuk)] {
    if b.jenis == "S" { return b.bagian.map { (tanda * $0.0, $0.1) } }
    if b.neg { return [(-tanda, Bentuk(b.jenis, Pecahan(n: -b.nilai.n, d: b.nilai.d), b.kunci, b.bagian))] }
    return [(tanda, b)]
}

/// Faktor yang disumbangkan `b` ke sebuah rantai */, beserta status tanda terbalik.
func faktor(_ b: Bentuk, _ pangkat: Int) -> ([(Int, Bentuk)], Bool) {
    if b.jenis == "P" { return (b.bagian.map { (pangkat * $0.0, $0.1) }, b.neg) }
    if b.jenis == "S" && b.nilai.n <= 0 {
        let balik = rangkaiJumlah(Pecahan(n: -b.nilai.n, d: b.nilai.d), b.bagian.map { (-$0.0, $0.1) })
        if b.nilai.n < 0 || balik.kunci < b.kunci { return ([(pangkat, balik)], true) }
    }
    return ([(pangkat, b)], false)
}

/// Bentuk kanonik dari node ekspresi.
func bentuk(_ n: Node) -> Bentuk {
    func daun(_ kunci: String) -> Bentuk { Bentuk("a", n.nilai, kunci) }
    var bagian: [(Int, Bentuk)] = []
    if n.op == "+" || n.op == "-" {
        for (i, t) in n.operand.enumerated() {
            bagian += suku(bentuk(t), n.op == "-" && i > 0 ? -1 : 1)
        }
        return rangkaiJumlah(n.nilai, bagian)
    }
    if n.op == "*" || n.op == "/" {
        var neg = false
        for (i, t) in n.operand.enumerated() {
            let (f, balik) = faktor(bentuk(t), n.op == "/" && i > 0 ? -1 : 1)
            bagian += f
            neg = neg != balik
        }
        return rangkai("P", n.nilai, bagian.map { ($0.1.nilai.n == $0.1.nilai.d ? 1 : $0.0, $0.1) },
                       "*", "/", neg && n.nilai.n != 0)
    }
    return daun(n.teks)
}

/// Simpan teks terpendek untuk tiap bentuk kanonik.
func simpan(_ hasil: inout [String: String], _ n: Node) {
    let k = kunciUnik(bentuk(n))
    if let lama = hasil[k], (lama.utf8.count, lama) <= (n.teks.utf8.count, n.teks) { return }
    hasil[k] = n.teks
}

func rek(_ items: [Node], _ target: Int, _ hasil: inout [String: String]) {
    if items.count == 1 {
        let v = items[0].nilai
        if v.d == 1 && v.n == target { simpan(&hasil, items[0]) }
        return
    }
    let ops: [Character] = ["+", "*", "-", "-", "/", "/"]
    for i in 0..<items.count {
        for j in (i + 1)..<items.count {
            let a = items[i], b = items[j]
            var sisa: [Node] = []
            for k in 0..<items.count where k != i && k != j { sisa.append(items[k]) }
            for m in 0..<6 {
                let balik = (m == 3 || m == 5)
                guard let n = gabung(ops[m], balik ? b : a, balik ? a : b) else { continue }
                sisa.append(n)
                rek(sisa, target, &hasil)
                sisa.removeLast()
            }
        }
    }
}

/// Sorted list of unique expressions over `nums` that evaluate to `target`.
///
/// At each step two numbers are picked and combined with every operator (the
/// reversed order is tried for - and /) until one value remains.
func solve24(_ nums: [Int], _ target: Int = TARGET) -> [String] {
    var hasil: [String: String] = [:] // bentuk kanonik -> teks terpendek
    let items = nums.map {
        Node(nilai: Pecahan(n: $0, d: 1), op: nil, operand: [], teks: String($0))
    }
    rek(items, target, &hasil)
    return hasil.values.sorted()
}

// ============================================================ INTERACTION ===
/// Validate one input line, find the solutions, and print them.
func proses(_ teks: String) {
    var angka: [Int] = []
    for token in teks.split(whereSeparator: { $0.isWhitespace }) {
        if let v = PETA[token.uppercased()] {
            angka.append(v)
        } else if let v = Int(token) {
            angka.append(v)
        } else {
            angka = []
            break
        }
    }
    if angka.count != 4 {
        print("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).")
        return
    }
    let solusi = solve24(angka)
    print(solusi.isEmpty ? "Tidak ada solusi." : "Ditemukan \(solusi.count) solusi unik:")
    for s in solusi {
        print("  \(s) = \(TARGET)")
    }
}

/// Print a prompt without a newline and read one line; nil on end of input.
func tanya(_ prompt: String) -> String? {
    print(prompt, terminator: "")
    fflush(nil)
    return readLine()
}

while true {
    guard let baris = tanya("Masukkan 4 angka (spasi): ") else { print(); break }
    proses(baris)
    guard let lanjut = tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ")
    else { print(); break }
    if lanjut.lowercased().hasPrefix("q") { break }
    print()
}
