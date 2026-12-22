// Analysis of the 24 game over all four-card hands with values 1..max.
//
// Swift port of analisis24.py (the reference implementation).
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
// Charts are written directly as SVG; only Foundation is needed.
//
// Build:  swiftc -O analisis/analisis24.swift -o analisis24_swift      (add .exe on Windows)
// Usage:  ./analisis24_swift
//         ./analisis24_swift --bobot seragam --maks 9 --folder hasil/hasil_seragam
//         ./analisis24_swift --tanpa-grafik
//         ./analisis24_swift --jobs 4
//
// Percentages in the output are weighted, except analysis 7 (solver cost),
// which is computed per hand type without weights.
//
// Arithmetic uses 64-bit Int. Swift traps on overflow instead of wrapping, so
// --maks is limited to 1..100, where the values stay far below the Int range.

import Dispatch
import Foundation

let OPERATOR: [Character] = ["+", "-", "*", "/"]
let NAMA_POLA = ["semua beda", "satu pasang", "dua pasang", "tiga kembar", "empat kembar"]

// =============================================================== FRACTIONS ===
func gcd(_ a: Int, _ b: Int) -> Int {
    var a = abs(a), b = abs(b)
    while b != 0 { (a, b) = (b, a % b) }
    return a
}

/// Exact fraction; always reduced, with a positive denominator.
struct Pecahan: Hashable, Comparable {
    var n: Int
    var d: Int

    init(_ n: Int, _ d: Int = 1) {
        var n = n, d = d
        if d < 0 { n = -n; d = -d }
        let g = gcd(n, d)
        if g > 1 { n /= g; d /= g }
        self.n = n
        self.d = d
    }

    static func < (a: Pecahan, b: Pecahan) -> Bool { a.n * b.d < b.n * a.d }
    static func + (a: Pecahan, b: Pecahan) -> Pecahan { Pecahan(a.n * b.d + b.n * a.d, a.d * b.d) }
    static func - (a: Pecahan, b: Pecahan) -> Pecahan { Pecahan(a.n * b.d - b.n * a.d, a.d * b.d) }
    static func * (a: Pecahan, b: Pecahan) -> Pecahan { Pecahan(a.n * b.n, a.d * b.d) }
    /// The caller must ensure `b.n != 0`.
    static func / (a: Pecahan, b: Pecahan) -> Pecahan { Pecahan(a.n * b.d, a.d * b.n) }

    func sama(_ x: Int) -> Bool { d == 1 && n == x }
}

// ================================================================= SOLVER ===
// Canonical (strict) form of a node, used to count unique solutions.
// Each node is a sign times a non-negative body. + and - chains become one
// sum, * and / chains one product. Dividing by 1 equals multiplying by 1,
// subtracting 0 equals adding 0, and sign pairs cancel, so
// (a-b)*(c-d) equals (b-a)*(d-c).
struct Butir {
    var teks: String
    var netral: Bool       // a 0 term or a 1 factor
}

struct Bentuk {
    var tanda = 1
    var jenis: Character? = nil   // nil number, "+" sum, "*" product
    var atas: [Butir] = []        // added terms or numerator factors
    var bawah: [Butir] = []       // subtracted terms or denominator factors
    var teks: String
}

/// Canonical form of `x op y`, whose value is `nilai`.
func bentuk(_ op: Character, _ x: Node, _ y: Node, _ nilai: Pecahan) -> Bentuk {
    let jenis: Character = (op == "+" || op == "-") ? "+" : "*"
    var atas: [Butir] = [], bawah: [Butir] = []
    var tanda = 1
    for (i, anak) in [x, y].enumerated() {
        let k = anak.kanon
        var balik = i == 1 && (op == "-" || op == "/")
        if jenis == "+" {
            balik = anak.nilai.n != 0 && ((k.tanda < 0) != balik)
        } else {
            tanda *= k.tanda
        }
        var u = k.atas, v = k.bawah
        if k.jenis != jenis {
            let netral = jenis == "+" ? anak.nilai.n == 0 : abs(anak.nilai.n) == anak.nilai.d
            u = [Butir(teks: k.jenis == nil ? k.teks : "(" + k.teks + ")", netral: netral)]
            v = []
        }
        atas += balik ? v : u
        bawah += balik ? u : v
    }
    atas += bawah.filter { $0.netral }
    bawah = bawah.filter { !$0.netral }
    atas.sort { $0.teks < $1.teks }
    bawah.sort { $0.teks < $1.teks }

    func tulis(_ a: [Butir], _ b: [Butir]) -> String {
        let sambung = jenis == "+" ? " + " : " * ", lawan = jenis == "+" ? " - " : " / "
        return a.map { $0.teks }.joined(separator: sambung) + b.map { lawan + $0.teks }.joined()
    }

    if jenis == "+" {
        if nilai.n < 0 {
            swap(&atas, &bawah)
            tanda = -1
        } else if nilai.n == 0 && !bawah.isEmpty && tulis(bawah, atas) < tulis(atas, bawah) {
            swap(&atas, &bawah)
        }
    } else if nilai.n == 0 {
        tanda = 1
    }
    return Bentuk(tanda: tanda, jenis: jenis, atas: atas, bawah: bawah, teks: tulis(atas, bawah))
}

/// Expression node; `op` is nil for a single number.
final class Node {
    let nilai: Pecahan
    let op: Character?
    let operand: [Node]
    let teks: String
    let frac: Bool       // contains a non-integer intermediate value
    let kedalaman: Int   // tree depth
    var kanon: Bentuk

    init(nilai: Pecahan, op: Character?, operand: [Node], teks: String, frac: Bool, kedalaman: Int,
         kanon: Bentuk) {
        self.nilai = nilai
        self.op = op
        self.operand = operand
        self.teks = teks
        self.frac = frac
        self.kedalaman = kedalaman
        self.kanon = kanon
    }
}

func kurung(_ n: Node) -> String { n.op == nil ? n.teks : "(" + n.teks + ")" }

/// Combine x and y with op. For + and *, operands are flattened and sorted so
/// equivalent expressions produce the same text. Returns nil on division by zero.
func gabung(_ op: Character, _ x: Node, _ y: Node) -> Node? {
    var anak: [Node] = []
    var nilai: Pecahan
    var teks = ""
    if op == "+" || op == "*" {
        for t in [x, y] {
            if t.op == op { anak.append(contentsOf: t.operand) } else { anak.append(t) }
        }
        anak.sort { $0.teks < $1.teks }
        nilai = Pecahan(op == "+" ? 0 : 1)
        for t in anak { nilai = (op == "+") ? nilai + t.nilai : nilai * t.nilai }
        teks = anak.map(kurung).joined(separator: " \(op) ")
    } else {
        if op == "/" && y.nilai.n == 0 { return nil }
        anak = [x, y]
        nilai = (op == "-") ? x.nilai - y.nilai : x.nilai / y.nilai
        teks = kurung(x) + " \(op) " + kurung(y)
    }
    var frac = nilai.d != 1
    var dalam = 0
    for t in anak {
        frac = frac || t.frac
        dalam = max(dalam, t.kedalaman)
    }
    return Node(nilai: nilai, op: op, operand: anak, teks: teks, frac: frac, kedalaman: 1 + dalam,
                kanon: bentuk(op, x, y, nilai))
}

func rek(_ items: [Node], _ target: Int, _ hasil: inout [String: Node], _ unik: inout Set<String>,
         _ panggilan: inout Int) {
    panggilan += 1
    if items.count == 1 {
        if items[0].nilai.sama(target) {
            hasil[items[0].teks] = items[0]
            let k = items[0].kanon
            unik.insert(k.tanda > 0 ? k.teks : "-(" + k.teks + ")")
        }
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
                let x = balik ? b : a, y = balik ? a : b
                if items.count == 2 {
                    // Last level: check the value first; build the node only on a hit.
                    if ops[m] == "/" && y.nilai.n == 0 { continue }
                    let v: Pecahan
                    switch ops[m] {
                    case "+": v = x.nilai + y.nilai
                    case "*": v = x.nilai * y.nilai
                    case "-": v = x.nilai - y.nilai
                    default: v = x.nilai / y.nilai
                    }
                    if !v.sama(target) {
                        panggilan += 1
                        continue
                    }
                }
                guard let n = gabung(ops[m], x, y) else { continue }
                sisa.append(n)
                rek(sisa, target, &hasil, &unik, &panggilan)
                sisa.removeLast()
            }
        }
    }
}

/// Find all expressions over the cards that evaluate to the target.
/// Returns (solution nodes with distinct text, sorted unique canonical
/// solutions, number of recursive calls).
func solve24(_ kartu: [Int], _ target: Int) -> ([Node], [String], Int) {
    let items = kartu.map {
        Node(nilai: Pecahan($0), op: nil, operand: [], teks: String($0), frac: false, kedalaman: 0,
             kanon: Bentuk(teks: String($0)))
    }
    var hasil: [String: Node] = [:]
    var unik = Set<String>()
    var panggilan = 0
    rek(items, target, &hasil, &unik, &panggilan)
    return (hasil.keys.sorted().map { hasil[$0]! }, unik.sorted(), panggilan)
}

typealias Memo = [[Pecahan]: Set<Pecahan>]

/// Set of all values reachable from `items` (sorted), memoized.
func terjangkau(_ items: [Pecahan], _ memo: inout Memo) -> Set<Pecahan> {
    if let ada = memo[items] { return ada }
    var hasil = Set<Pecahan>()
    if items.count == 1 {
        hasil.insert(items[0])
    } else {
        for i in 0..<items.count {
            for j in (i + 1)..<items.count {
                let a = items[i], b = items[j]
                var kandidat: Set<Pecahan> = [a + b, a * b, a - b, b - a]
                if b.n != 0 { kandidat.insert(a / b) }
                if a.n != 0 { kandidat.insert(b / a) }
                for n in kandidat {
                    var baru: [Pecahan] = []
                    for k in 0..<items.count where k != i && k != j { baru.append(items[k]) }
                    let pos = baru.firstIndex(where: { n < $0 }) ?? baru.count
                    baru.insert(n, at: pos)
                    let sub = terjangkau(baru, &memo)
                    hasil.formUnion(sub)
                }
            }
        }
    }
    memo[items] = hasil
    return hasil
}

// ============================================================ DATA & WEIGHTING
struct Jenis {
    var kartu: [Int]
    var bobot: Int
}

struct Tangan {
    var kartu: [Int]
    var bobot: Int
    var solusi: [Node]
    var unik: [String]
    var waktu: Double      // seconds
    var panggilan: Int

    var solvable: Bool { !solusi.isEmpty }
    var hanyaPecahan: Bool { solvable && solusi.allSatisfy { $0.frac } }
    var kurungMin: Int {
        solusi.map { $0.teks.filter { $0 == "(" }.count }.min() ?? 1000
    }
    var kedalamanMin: Int { solusi.map { $0.kedalaman }.min() ?? 1000 }

    /// Index into NAMA_POLA.
    var pola: Int {
        var hitung: [Int: Int] = [:]
        for v in kartu { hitung[v, default: 0] += 1 }
        let terbanyak = hitung.values.max() ?? 0
        switch hitung.count {
        case 4: return 0
        case 3: return 1
        case 2: return terbanyak == 2 ? 2 : 3
        default: return 4
        }
    }
}

/// Number of physical hands from a 52-card deck: product of C(4, m) per value.
func bobotDek(_ kartu: [Int]) -> Int {
    let c4 = [1, 4, 6, 4, 1]
    var hitung: [Int: Int] = [:]
    for v in kartu { hitung[v, default: 0] += 1 }
    return hitung.values.reduce(1) { $0 * c4[$1] }
}

func semuaTangan(_ maks: Int, _ bobot: String) -> [Jenis] {
    var daftar: [Jenis] = []
    for a in 1...maks {
        for b in a...maks {
            for c in b...maks {
                for d in c...maks {
                    let k = [a, b, c, d]
                    daftar.append(Jenis(kartu: k, bobot: bobot == "dek" ? bobotDek(k) : 1))
                }
            }
        }
    }
    return daftar
}

func selesaikan(_ j: Jenis, _ target: Int) -> Tangan {
    let t0 = DispatchTime.now().uptimeNanoseconds
    let (solusi, unik, panggilan) = solve24(j.kartu, target)
    let lama = Double(DispatchTime.now().uptimeNanoseconds - t0) / 1e9
    return Tangan(kartu: j.kartu, bobot: j.bobot, solusi: solusi, unik: unik, waktu: lama, panggilan: panggilan)
}

/// Solves every hand, using `jobs` parallel workers. The order of `daftar` is kept.
func kumpulkanData(_ daftar: [Jenis], _ target: Int, _ jobs: Int = 1) -> [Tangan] {
    if jobs <= 1 { return daftar.map { selesaikan($0, target) } }
    var hasil = [Tangan?](repeating: nil, count: daftar.count)
    var berikut = 0
    let kunci = NSLock()
    DispatchQueue.concurrentPerform(iterations: min(jobs, daftar.count)) { _ in
        while true {
            kunci.lock()
            let i = berikut
            berikut += 1
            kunci.unlock()
            if i >= daftar.count { return }
            let t = selesaikan(daftar[i], target)
            kunci.lock()
            hasil[i] = t
            kunci.unlock()
        }
    }
    return hasil.map { $0! }
}

func persen(_ bagian: Double, _ total: Double) -> Double { total != 0 ? 100.0 * bagian / total : 0.0 }
func pct(_ bagian: Int, _ total: Int) -> Double { persen(Double(bagian), Double(total)) }

/// Sum of the weights of hands that satisfy the predicate.
func bobotJika(_ data: [Tangan], _ syarat: (Tangan) -> Bool) -> Int {
    var s = 0
    for t in data where syarat(t) { s += t.bobot }
    return s
}

/// Number of non-overlapping occurrences of `token` in `teks`.
func hitungToken(_ teks: String, _ token: String) -> Int {
    teks.components(separatedBy: token).count - 1
}

// ========================================================= SEVEN ANALYSES ===
struct Ringkas {
    var rata = 0.0
    var maks = 0.0
    var panggilan = 0.0
}

struct Pola {
    var nama: String
    var muncul: Double
    var solvable: Double
}

struct Hasil {
    var dist: [Int: Int] = [:]                 // solution count -> weight
    var jenisTersulit = 0
    var jenisPecahan = 0
    var rasioPecahan: [Int: Double] = [:]
    var target: [Int: Double] = [:]
    var pemakaian = [0, 0, 0, 0]               // indexed like OPERATOR
    var bisaTanpa = [0, 0, 0, 0]
    var wajib = [0, 0, 0, 0]
    var bobotSolvable = 0
    var kurungMin: [Int: Int] = [:]
    var dalamMin: [Int: Int] = [:]
    var perJangkauan: [(Int, Double)] = []
    var perPola: [Pola] = []
    var komputasi: [(String, Ringkas)] = []
}

/// (3) Weighted percentage of hands that are solvable for each target 1..100.
func analisisTarget(_ daftar: [Jenis]) -> [Int: Double] {
    var hitung: [Int: Int] = [:]
    var total = 0
    var memo = Memo()
    for j in daftar {
        let nilai = terjangkau(j.kartu.map { Pecahan($0) }, &memo)
        for tg in 1...100 where nilai.contains(Pecahan(tg)) {
            hitung[tg, default: 0] += j.bobot
        }
        total += j.bobot
    }
    var hasil: [Int: Double] = [:]
    for tg in 1...100 { hasil[tg] = pct(hitung[tg] ?? 0, total) }
    return hasil
}

func ringkas(_ data: [Tangan], _ syarat: (Tangan) -> Bool) -> Ringkas {
    var r = Ringkas()
    var n = 0
    for t in data where syarat(t) {
        n += 1
        r.rata += t.waktu * 1000
        r.maks = max(r.maks, t.waktu * 1000)
        r.panggilan += Double(t.panggilan)
    }
    if n > 0 {
        r.rata /= Double(n)
        r.panggilan /= Double(n)
    }
    return r
}

func jalankanAnalisis(_ data: [Tangan], _ daftar: [Jenis], _ maks: Int) -> Hasil {
    var h = Hasil()
    h.bobotSolvable = bobotJika(data) { $0.solvable }

    // (1), (2), (4), (5)
    for t in data {
        h.dist[t.unik.count, default: 0] += t.bobot
        if t.unik.count == 1 { h.jenisTersulit += 1 }
        if !t.solvable { continue }
        if t.hanyaPecahan { h.jenisPecahan += 1 }
        for (i, op) in OPERATOR.enumerated() {
            let token = " \(op) "
            var muncul = 0
            var adaTanpa = false
            for s in t.solusi {
                if hitungToken(s.teks, token) == 0 { adaTanpa = true }
            }
            for s in t.unik { muncul += hitungToken(s, token) }
            h.pemakaian[i] += t.bobot * muncul
            if adaTanpa { h.bisaTanpa[i] += t.bobot } else { h.wajib[i] += t.bobot }
        }
        h.kurungMin[t.kurungMin, default: 0] += t.bobot
        h.dalamMin[t.kedalamanMin, default: 0] += t.bobot
    }
    for v in 1...maks {
        let punya: (Tangan) -> Bool = { $0.solvable && $0.kartu.contains(v) }
        h.rasioPecahan[v] = pct(bobotJika(data) { punya($0) && $0.hanyaPecahan },
                                bobotJika(data, punya))
    }

    // (3)
    h.target = analisisTarget(daftar)

    // (6); cards are sorted, so kartu[3] is the highest value
    for n in [9, 10, 13] where n <= maks {
        h.perJangkauan.append((n, pct(bobotJika(data) { $0.kartu[3] <= n && $0.solvable },
                                      bobotJika(data) { $0.kartu[3] <= n })))
    }
    let total = bobotJika(data) { _ in true }
    for (i, nama) in NAMA_POLA.enumerated() {
        let semua = bobotJika(data) { $0.pola == i }
        let bisa = bobotJika(data) { $0.pola == i && $0.solvable }
        h.perPola.append(Pola(nama: nama, muncul: pct(semua, total), solvable: pct(bisa, semua)))
    }

    // (7)
    h.komputasi = [
        ("solvable", ringkas(data) { $0.solvable }),
        ("tidak solvable", ringkas(data) { !$0.solvable }),
        ("semua", ringkas(data) { _ in true }),
    ]
    return h
}

// ================================================================= OUTPUT ===
func angka(_ x: Double, _ desimal: Int = 1) -> String {
    String(format: "%.\(desimal)f", x)
}

func padKiri(_ s: String, _ lebar: Int) -> String {
    s.count >= lebar ? s : String(repeating: " ", count: lebar - s.count) + s
}

func padKanan(_ s: String, _ lebar: Int) -> String {
    s.count >= lebar ? s : s + String(repeating: " ", count: lebar - s.count)
}

/// Map keys sorted by value, descending; ties keep key order.
func urutMenurun(_ m: [Int: Double]) -> [Int] {
    m.keys.sorted { a, b in
        let va = m[a]!, vb = m[b]!
        return va != vb ? va > vb : a < b
    }
}

func cetakRingkasan(_ h: Hasil, _ data: [Tangan], _ target: Int) -> String {
    var keluaran = ""
    func tulis(_ baris: String) { keluaran += baris + "\n" }
    let total = bobotJika(data) { _ in true }
    let jenisOk = data.filter { $0.solvable }.count
    let n = h.bobotSolvable
    tulis("Jenis kombinasi kartu: \(data.count) | solvable untuk \(target): \(jenisOk) jenis; "
        + "berbobot \(angka(pct(n, total)))%")

    let satu = h.dist[1] ?? 0
    var jumlah = 0.0
    for (k, v) in h.dist { jumlah += Double(k) * Double(v) }
    tulis("\n[1] Kesulitan")
    tulis("  kombinasi kartu dengan tepat 1 solusi: \(h.jenisTersulit) jenis, "
        + "\(angka(pct(satu, n)))% dari kombinasi solvable")
    tulis("  rata-rata solusi per kombinasi solvable: \(angka(n > 0 ? jumlah / Double(n) : 0.0)); "
        + "maksimum: \(h.dist.keys.max() ?? 0)")

    let bobotPecahan = bobotJika(data) { $0.hanyaPecahan }
    tulis("\n[2] Hanya lewat pecahan")
    tulis("  \(h.jenisPecahan) jenis kombinasi kartu, \(angka(pct(bobotPecahan, n)))% dari kombinasi solvable")
    let tinggi = urutMenurun(h.rasioPecahan).prefix(3)
    tulis("  kartu dengan porsi tertinggi: "
        + tinggi.map { "\($0) (\(angka(h.rasioPecahan[$0]!))%)" }.joined(separator: ", "))

    let urut = urutMenurun(h.target)
    tulis("\n[3] Target 1-100")
    if let nilai = h.target[target] {
        let posisi = urut.firstIndex(of: target) ?? 0
        tulis("  target \(target): \(angka(nilai))% (peringkat \(posisi + 1) dari \(h.target.count))")
    }
    let tulisTarget = { (ks: ArraySlice<Int>) -> String in
        ks.map { "\($0) (\(angka(h.target[$0]!))%)" }.joined(separator: ", ")
    }
    tulis("  tertinggi: " + tulisTarget(urut.prefix(5)))
    tulis("  terendah : " + tulisTarget(urut.suffix(5)))

    let jumlahPakai = h.pemakaian.reduce(0, +)
    tulis("\n[4] Operator (porsi pemakaian | bisa tanpa | wajib, dari kombinasi solvable)")
    for (i, op) in OPERATOR.enumerated() {
        tulis("  \(op): \(padKiri(angka(pct(h.pemakaian[i], jumlahPakai)), 5))% | "
            + "\(padKiri(angka(pct(h.bisaTanpa[i], n)), 5))% | "
            + "\(padKiri(angka(pct(h.wajib[i], n)), 5))%")
    }

    let tulisMap = { (m: [Int: Int]) -> String in
        "{" + m.keys.sorted().map { "\($0): '\(angka(pct(m[$0]!, n)))%'" }.joined(separator: ", ") + "}"
    }
    tulis("\n[5] Kompleksitas (solusi paling sederhana, % kombinasi solvable)")
    tulis("  pasang kurung minimum: \(tulisMap(h.kurungMin))")
    tulis("  kedalaman minimum    : \(tulisMap(h.dalamMin))")

    tulis("\n[6] Jangkauan & kartu kembar")
    tulis("  jangkauan: "
        + h.perJangkauan.map { "1-\($0.0): \(angka($0.1))%" }.joined(separator: ", "))
    tulis("  pola     : "
        + h.perPola.map {
            "\($0.nama): \(angka($0.solvable))% solvable (muncul \(angka($0.muncul, 2))%)"
        }.joined(separator: ", "))

    tulis("\n[7] Komputasi (per jenis kombinasi kartu, tanpa bobot)")
    for (nama, v) in h.komputasi {
        tulis("  \(padKanan(nama, 15)) rata-rata \(angka(v.rata, 2)) ms, maks \(angka(v.maks, 2)) ms, "
            + "panggilan rata-rata \(angka(v.panggilan, 0))")
    }
    return keluaran
}

func simpanCsv(_ data: [Tangan], _ berkas: String) throws {
    var s = "tangan,bobot,jumlah_solusi,hanya_pecahan,kurung_min,kedalaman_min,waktu_ms,panggilan\r\n"
    for t in data {
        let km = t.solvable ? String(t.kurungMin) : ""
        let kd = t.solvable ? String(t.kedalamanMin) : ""
        s += t.kartu.map { String($0) }.joined(separator: " ")
        s += ",\(t.bobot),\(t.unik.count),\(t.hanyaPecahan ? 1 : 0),\(km),\(kd),"
        s += "\(angka(t.waktu * 1000, 3)),\(t.panggilan)\r\n"
    }
    try s.write(toFile: berkas, atomically: true, encoding: .utf8)
}

// ============================================================ SVG CHARTS ====
let BIRU = "#2a78d6"
let MERAH = "#e34948"

struct Panel {
    var judul = ""
    var labelX = ""
    var labelY = ""
    var label: [String] = []   // X-axis labels (one per value)
    var nilai: [Double] = []
    var garis = false          // false: bars; true: line
    var sorot = -1             // index of the highlighted point (line chart)
    var namaSorot = ""
}

func teksSvg(_ x: Double, _ y: Double, _ isi: String, _ atribut: String = "") -> String {
    "<text x=\"\(angka(x))\" y=\"\(angka(y))\" \(atribut)>\(isi)</text>\n"
}

func garisSvg(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ warna: String) -> String {
    "<line x1=\"\(angka(x1))\" y1=\"\(angka(y1))\" x2=\"\(angka(x2))\" y2=\"\(angka(y2))\" stroke=\"\(warna)\"/>\n"
}

/// A "round" Y-axis step (1, 2, 2.5, 5 x 10^k), giving about 5 gridlines.
func langkahBagus(_ maks: Double) -> Double {
    let kasar = maks / 5
    let pangkat = pow(10.0, floor(log10(kasar)))
    for f in [1.0, 2.0, 2.5, 5.0] where kasar <= f * pangkat {
        return f * pangkat
    }
    return 10 * pangkat
}

func gambarPanel(_ p: Panel, _ x0: Double, _ lebar: Double, _ tinggi: Double) -> String {
    // Long labels on many bars are tilted so they do not overlap.
    let miring = p.label.count > 3 && p.label.contains { $0.count > 8 }
    let kiri = x0 + 62
    let kanan = x0 + lebar - 14
    let atas = 40.0
    let bawah = tinggi - (miring ? 78.0 : 52.0)
    let n = p.nilai.count

    var maks = p.nilai.max() ?? 0
    if maks <= 0 { maks = 1 }
    let langkah = langkahBagus(maks * 1.05)
    var puncakHitung = (maks * 1.05 / langkah).rounded(.up) * langkah
    // Percentage charts never need to exceed 100.
    if p.labelY.contains("%") && maks <= 100 && puncakHitung > 100 { puncakHitung = 100 }
    let puncak = puncakHitung
    let desimal = abs(langkah - langkah.rounded()) < 1e-9
        ? 0 : max(1, Int((-log10(langkah)).rounded(.up)) + 1)
    func posY(_ v: Double) -> Double { bawah - v / puncak * (bawah - atas) }

    var s = teksSvg((kiri + kanan) / 2, 22, p.judul,
                    "text-anchor=\"middle\" font-size=\"13\" font-weight=\"bold\"")
    for i in 0...Int((puncak / langkah).rounded()) {
        let y = posY(Double(i) * langkah)
        s += garisSvg(kiri, y, kanan, y, "#e4e4e0")
        s += teksSvg(kiri - 6, y + 4, angka(Double(i) * langkah, desimal), "text-anchor=\"end\"")
    }

    let slot = n > 0 ? (kanan - kiri) / Double(n) : 0.0
    func posX(_ i: Int) -> Double { kiri + (Double(i) + 0.5) * slot }
    // If labels are too crowded, show only every `lompat`-th label.
    var lompat = 1
    if p.garis {
        lompat = 10
    } else if slot > 0 && slot < 24 {
        lompat = Int((24 / slot).rounded(.up))
    }

    var titik = ""
    for i in 0..<n {
        let x = posX(i), y = posY(p.nilai[i])
        let tip = "<title>\(p.label[i]): \(angka(p.nilai[i]))</title>"
        if p.garis {
            titik += "\(angka(x, 2)),\(angka(y, 2)) "
        } else {
            s += "<rect x=\"\(angka(x - slot * 0.4, 2))\" y=\"\(angka(y, 2))\" "
                + "width=\"\(angka(slot * 0.8, 2))\" height=\"\(angka(bawah - y, 2))\" "
                + "fill=\"\(BIRU)\">\(tip)</rect>\n"
        }
        // Line chart: labels at 1, 10, 20, ...; bar chart: every `lompat`-th.
        let tampil = p.garis ? (i == 0 || (i + 1) % lompat == 0) : (i % lompat == 0)
        if tampil {
            if miring {
                s += teksSvg(x, bawah + 16, p.label[i],
                             "text-anchor=\"end\" transform=\"rotate(-25 \(angka(x)) \(angka(bawah + 16)))\"")
            } else {
                s += teksSvg(x, bawah + 16, p.label[i], "text-anchor=\"middle\"")
            }
        }
    }
    if p.garis {
        s += "<polyline points=\"\(titik)\" fill=\"none\" stroke=\"\(BIRU)\" stroke-width=\"2\"/>\n"
        // Transparent circles so each point shows its value on hover.
        for i in 0..<n {
            s += "<circle cx=\"\(angka(posX(i), 2))\" cy=\"\(angka(posY(p.nilai[i]), 2))\" "
                + "r=\"4\" fill=\"transparent\"><title>\(p.label[i]): \(angka(p.nilai[i]))</title></circle>\n"
        }
    }
    if p.sorot >= 0 && p.sorot < n {
        s += "<circle cx=\"\(angka(posX(p.sorot), 2))\" cy=\"\(angka(posY(p.nilai[p.sorot]), 2))\" "
            + "r=\"5\" fill=\"\(MERAH)\"><title>\(p.namaSorot): \(angka(p.nilai[p.sorot]))</title></circle>\n"
        s += "<circle cx=\"\(angka(kanan - 40))\" cy=\"\(angka(atas + 10))\" r=\"5\" fill=\"\(MERAH)\"/>\n"
        s += teksSvg(kanan - 30, atas + 14, p.namaSorot)
    }
    s += garisSvg(kiri, bawah, kanan, bawah, "#555555")

    if !p.labelX.isEmpty {
        s += teksSvg((kiri + kanan) / 2, tinggi - 12, p.labelX, "text-anchor=\"middle\"")
    }
    if !p.labelY.isEmpty {
        let x = x0 + 16, y = (atas + bawah) / 2
        s += teksSvg(x, y, p.labelY,
                     "text-anchor=\"middle\" transform=\"rotate(-90 \(angka(x)) \(angka(y)))\"")
    }
    return s
}

/// One SVG file holding one or more panels side by side.
func simpanSvg(_ berkas: String, _ panel: [Panel], _ lebar: Int) throws {
    let tinggi = 400
    var f = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        + "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(lebar)\" height=\"\(tinggi)\" "
        + "viewBox=\"0 0 \(lebar) \(tinggi)\" font-family=\"sans-serif\" font-size=\"11\" fill=\"#222222\">\n"
        + "<rect width=\"100%\" height=\"100%\" fill=\"#ffffff\"/>\n"
    let w = Double(lebar) / Double(panel.count)
    for (i, p) in panel.enumerated() {
        f += gambarPanel(p, Double(i) * w, w, Double(tinggi))
    }
    f += "</svg>\n"
    try f.write(toFile: berkas, atomically: true, encoding: .utf8)
}

/// Build a panel from (label, value) pairs.
func buatPanel(_ judul: String, _ labelX: String, _ labelY: String, _ isi: [(String, Double)]) -> Panel {
    var p = Panel()
    p.judul = judul
    p.labelX = labelX
    p.labelY = labelY
    p.label = isi.map { $0.0 }
    p.nilai = isi.map { $0.1 }
    return p
}

func buatGrafik(_ h: Hasil, _ data: [Tangan], _ folder: String, _ target: Int) throws {
    let di = { (nama: String) -> String in folder + "/" + nama }
    let total = bobotJika(data) { _ in true }
    let n = h.bobotSolvable

    // Fill empty solution counts with zero so the X axis stays numeric.
    let awal = h.dist.keys.min() ?? 0
    let akhir = h.dist.keys.max() ?? 0
    let distPenuh = (awal...akhir).map { (String($0), pct(h.dist[$0] ?? 0, total)) }
    try simpanSvg(di("1_kesulitan.svg"),
                  [buatPanel("1. Jumlah solusi unik per kombinasi kartu", "Jumlah solusi", "% kombinasi", distPenuh)], 800)

    let pecahan = h.rasioPecahan.keys.sorted().map { (String($0), h.rasioPecahan[$0]!) }
    try simpanSvg(di("2_pecahan.svg"),
                  [buatPanel("2. % kombinasi solvable yang hanya lewat pecahan, per kartu",
                             "Nilai kartu", "%", pecahan)], 800)

    var tg = buatPanel("3. % kombinasi solvable menurut target", "Target", "%",
                       h.target.keys.sorted().map { (String($0), h.target[$0]!) })
    tg.garis = true
    tg.sorot = (target >= 1 && target <= 100) ? target - 1 : -1  // highlight the main target
    tg.namaSorot = String(target)
    try simpanSvg(di("3_target.svg"), [tg], 900)

    let jumlahPakai = h.pemakaian.reduce(0, +)
    let aIsi = OPERATOR.enumerated().map { (String($1), pct(h.pemakaian[$0], jumlahPakai)) }
    let bIsi = OPERATOR.enumerated().map { (String($1), pct(h.wajib[$0], n)) }
    try simpanSvg(di("4_operator.svg"),
                  [buatPanel("4a. Porsi pemakaian operator", "", "%", aIsi),
                   buatPanel("4b. % kombinasi yang WAJIB memakainya", "", "%", bIsi)], 900)

    let kurungIsi = h.kurungMin.keys.sorted().map { (String($0), pct(h.kurungMin[$0]!, n)) }
    let dalamIsi = h.dalamMin.keys.sorted().map { (String($0), pct(h.dalamMin[$0]!, n)) }
    try simpanSvg(di("5_kompleksitas.svg"),
                  [buatPanel("5a. Pasang kurung minimum", "Pasang kurung", "% kombinasi solvable", kurungIsi),
                   buatPanel("5b. Kedalaman pohon minimum", "Kedalaman", "% kombinasi solvable", dalamIsi)], 900)

    let jIsi = h.perJangkauan.map { ("1-\($0.0)", $0.1) }
    let qIsi = h.perPola.map { ($0.nama, $0.solvable) }
    try simpanSvg(di("6_jangkauan.svg"),
                  [buatPanel("6a. % solvable menurut jangkauan kartu", "", "%", jIsi),
                   buatPanel("6b. % solvable menurut pola kartu kembar", "", "%", qIsi)], 1000)

    let k = h.komputasi.prefix(2)
    let wIsi = k.map { ($0.0, $0.1.rata) }
    let cIsi = k.map { ($0.0, $0.1.panggilan) }
    try simpanSvg(di("7_komputasi.svg"),
                  [buatPanel("7a. Waktu rata-rata per kombinasi kartu", "", "ms", wIsi),
                   buatPanel("7b. Panggilan rekursi rata-rata", "", "Panggilan", cIsi)], 800)
}

// =================================================================== MAIN ===
let BANTUAN = """
Analisis permainan 24
  --maks N          nilai kartu tertinggi, 1..100 (default 13)
  --target N        target utama (default 24)
  --bobot MODE      dek | seragam (default dek)
  --folder NAMA     folder keluaran (default hasil/hasil_swift)
  --jobs N          jumlah pekerja paralel (default 1)
  --tanpa-grafik    lewati pembuatan grafik

"""

struct Galat: Error {
    let pesan: String
}

func bacaInt(_ opsi: String, _ s: String) throws -> Int {
    guard let v = Int(s) else { throw Galat(pesan: "nilai \(opsi) harus bilangan bulat: \(s)") }
    return v
}

func jalankan() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    var maks = 13, target = 24, jobs = 1
    var bobot = "dek", folder = "hasil/hasil_swift"
    var grafik = true
    var i = 0
    while i < args.count {
        let opsi = args[i]
        switch opsi {
        case "-h", "--help":
            print(BANTUAN, terminator: "")
            return
        case "--tanpa-grafik":
            grafik = false
        case "--maks", "--target", "--bobot", "--folder", "--jobs":
            i += 1
            guard i < args.count else { throw Galat(pesan: "\(opsi) butuh nilai") }
            let v = args[i]
            switch opsi {
            case "--maks": maks = try bacaInt(opsi, v)
            case "--target": target = try bacaInt(opsi, v)
            case "--bobot": bobot = v
            case "--jobs": jobs = try bacaInt(opsi, v)
            default: folder = v
            }
        default:
            throw Galat(pesan: "opsi tidak dikenal: \(opsi)")
        }
        i += 1
    }
    if maks < 1 || maks > 100 { throw Galat(pesan: "--maks harus 1..100") }
    if bobot != "dek" && bobot != "seragam" { throw Galat(pesan: "--bobot harus dek atau seragam") }

    if jobs < 1 { throw Galat(pesan: "--jobs minimal 1") }

    try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
    let daftar = semuaTangan(maks, bobot)
    let data = kumpulkanData(daftar, target, jobs)
    let hasil = jalankanAnalisis(data, daftar, maks)

    let ringkasan = "Pembobotan: \(bobot) | kartu 1-\(maks)\n" + cetakRingkasan(hasil, data, target)
    print(ringkasan, terminator: "")
    try ringkasan.write(toFile: folder + "/ringkasan_swift.txt", atomically: true, encoding: .utf8)
    try simpanCsv(data, folder + "/tangan.csv")
    if grafik { try buatGrafik(hasil, data, folder, target) }
    print("\nHasil disimpan di folder '\(folder)'.")
}

do {
    try jalankan()
} catch let e as Galat {
    FileHandle.standardError.write(Data("Galat: \(e.pesan)\n".utf8))
    exit(1)
} catch {
    FileHandle.standardError.write(Data("Galat: \(error)\n".utf8))
    exit(1)
}
