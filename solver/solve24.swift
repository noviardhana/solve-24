// Solver permainan 24 dengan operator yang diperluas.
//
// Operator biner : tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor,
//                  dan (bitwise AND), atau (bitwise OR), gabung (penyambungan angka)
// Operator unary : faktorial, akar (akar kuadrat), floor, ceil
//
// Kelompok siap pakai: DASAR (empat operasi biasa) dan SEMUA (semuanya).
//
// Aturan dan batasan (agar hasil tetap eksak dan pencarian terkendali):
//   - Semua nilai berupa pecahan eksak (struct Frac berbasis Int 64-bit).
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
// Pemakaian:
//     swiftc -O solve24.swift -o solve24
//     ./solve24                                 # tanya 4 angka, semua operator
//     ./solve24 8 8 3 3 --operator dasar
//     ./solve24 1 1 1 4 --operator tambah kurang kali bagi faktorial
//     ./solve24 A Q K 8 --tampil 50 --maks-solusi 0

import Foundation

// MARK: - Konstanta

let BINER = ["tambah", "kurang", "kali", "bagi", "pangkat", "modulo",
             "fpb", "kpk", "xor", "dan", "atau", "gabung"]
let UNARY = ["faktorial", "akar", "floor", "ceil"]
let DASAR = ["tambah", "kurang", "kali", "bagi"]
let SEMUA = BINER + UNARY

/// Operator sebagai enum agar perbandingan murah. Nama case sama dengan nama operator.
enum Op: String {
    case tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor, dan, atau, gabung
    case faktorial, akar, floor, ceil

    var isUnary: Bool {
        switch self {
        case .faktorial, .akar, .floor, .ceil: return true
        default: return false
        }
    }
}

let SIMBOL: [Op: String] = [.tambah: "+", .kurang: "-", .kali: "*", .bagi: "/",
                                .pangkat: "^", .modulo: "%", .xor: "xor", .dan: "&",
                                .atau: "|"]
let KOMUTATIF_ASOSIATIF: Set<Op> = [.tambah, .kali, .fpb, .kpk, .xor, .dan, .atau]
let ATOMIK: Set<Op?> = [nil, .gabung, .faktorial, .akar, .floor, .ceil, .fpb, .kpk]
let PETA: [String: Int] = ["A": 1, "J": 11, "Q": 12, "K": 13]

let BATAS_NILAI = 10_000_000
let MAKS_EKSPONEN = 10
let MAKS_FAKTORIAL = 10

// MARK: - Aritmetika bulat dengan pemeriksaan overflow

func fpbInt(_ a: Int, _ b: Int) -> Int {
    var x = a.magnitude, y = b.magnitude
    while y != 0 { (x, y) = (y, x % y) }
    return Int(x)
}

func kaliAman(_ a: Int, _ b: Int) -> Int? {
    let (r, luap) = a.multipliedReportingOverflow(by: b)
    return luap ? nil : r
}

func tambahAman(_ a: Int, _ b: Int) -> Int? {
    let (r, luap) = a.addingReportingOverflow(b)
    return luap ? nil : r
}

/// Akar kuadrat bulat (dibulatkan ke bawah) untuk n >= 0.
func akarBulat(_ n: Int) -> Int {
    var x = Int(Double(n).squareRoot())
    while x > 0, kaliAman(x, x).map({ $0 > n }) ?? true { x -= 1 }
    while let s = kaliAman(x + 1, x + 1), s <= n { x += 1 }
    return x
}

// MARK: - Pecahan eksak

/// Pecahan dalam bentuk paling sederhana dengan penyebut > 0.
/// Inisialisasi gagal (nil) jika penyebut 0 atau nilai berada di luar jangkauan aman.
struct Frac: Equatable {
    let n: Int
    let d: Int

    static let satu = Frac(1)!

    init?(_ n: Int, _ d: Int = 1) {
        guard d != 0, n != .min, d != .min else { return nil }
        let tanda = d < 0 ? -1 : 1
        let g = fpbInt(n, d)
        self.n = tanda * n / g
        self.d = tanda * d / g
    }

    var bulat: Bool { d == 1 }
    var nol: Bool { n == 0 }
    var double: Double { Double(n) / Double(d) }
    var lantai: Int { n / d - ((n % d != 0 && n < 0) ? 1 : 0) }
    var atap: Int { n / d + ((n % d != 0 && n > 0) ? 1 : 0) }

    /// true jika |nilai| > BATAS_NILAI.
    var lampauiBatas: Bool {
        let (p, luap) = BATAS_NILAI.multipliedReportingOverflow(by: d)
        return !luap && abs(n) > p
    }

    func tambah(_ o: Frac) -> Frac? {
        let g = fpbInt(d, o.d)
        guard let x = kaliAman(n, o.d / g), let y = kaliAman(o.n, d / g),
              let s = tambahAman(x, y), let dd = kaliAman(d, o.d / g) else { return nil }
        return Frac(s, dd)
    }

    func kurang(_ o: Frac) -> Frac? {
        guard let neg = Frac(-o.n, o.d) else { return nil }
        return tambah(neg)
    }

    func kali(_ o: Frac) -> Frac? {
        let g1 = fpbInt(n, o.d), g2 = fpbInt(o.n, d)
        guard let nn = kaliAman(n / g1, o.n / g2),
              let dd = kaliAman(d / g2, o.d / g1) else { return nil }
        return Frac(nn, dd)
    }

    func bagi(_ o: Frac) -> Frac? {
        guard !o.nol, let kebalikan = Frac(o.d, o.n) else { return nil }
        return kali(kebalikan)
    }

    func pangkat(_ e: Int) -> Frac? {
        let basisOpsional: Frac? = e >= 0 ? self : Frac(d, n)
        guard let basis = basisOpsional else { return nil }
        var h = Frac.satu
        for _ in 0..<abs(e) {
            guard let k = h.kali(basis) else { return nil }
            h = k
        }
        return h
    }
}

// MARK: - Operasi nilai

/// Hitung a^b sesuai batasan modul; nil jika tidak diizinkan.
func hitungPangkat(_ a: Frac, _ b: Frac) -> Frac? {
    guard b.bulat, a != Frac.satu else { return nil }
    let e = b.n
    if abs(e) > MAKS_EKSPONEN || e == 1 || (a.nol && e <= 0) { return nil }
    if !a.nol && Double(e) * log10(abs(a.double)) > log10(Double(BATAS_NILAI)) { return nil }
    return a.pangkat(e)
}

/// Hitung `a op b`; nil jika tidak valid.
func hitungBiner(_ op: Op, _ a: Frac, _ b: Frac) -> Frac? {
    switch op {
    case .tambah: return a.tambah(b)
    case .kurang: return a.kurang(b)
    case .kali: return a.kali(b)
    case .bagi: return a.bagi(b)
    case .pangkat: return hitungPangkat(a, b)
    default: break
    }
    // Operator lain butuh bilangan bulat >= 0.
    guard a.bulat, b.bulat, a.n >= 0, b.n >= 0 else { return nil }
    let i = a.n, j = b.n
    switch op {
    case .modulo:
        return j > 0 ? Frac(i % j) : nil
    case .fpb, .kpk:
        if i == 0 || j == 0 { return nil }
        if op == .fpb { return Frac(fpbInt(i, j)) }
        return kaliAman(i / fpbInt(i, j), j).flatMap { Frac($0) }
    case .xor: return Frac(i ^ j)
    case .dan: return Frac(i & j)
    case .atau: return Frac(i | j)
    default: return nil
    }
}

/// Hitung operator unary `op` pada `a`; nil jika tidak valid atau sepele.
func hitungUnary(_ op: Op, _ a: Frac) -> Frac? {
    switch op {
    case .faktorial:
        guard a.bulat, a.n >= 3, a.n <= MAKS_FAKTORIAL else { return nil }
        return Frac((1...a.n).reduce(1, *))
    case .akar:
        guard a.n > 0, a != Frac.satu else { return nil }
        let rn = akarBulat(a.n), rd = akarBulat(a.d)
        guard rn * rn == a.n, rd * rd == a.d else { return nil }
        return Frac(rn, rd)
    default: // floor dan ceil
        guard !a.bulat else { return nil }
        return Frac(op == .floor ? a.lantai : a.atap)
    }
}

// MARK: - Node

final class Node {
    let nilai: Frac
    let op: Op?
    let operand: [Node]
    let teks: String

    init(nilai: Frac, op: Op?, operand: [Node], teks: String) {
        self.nilai = nilai
        self.op = op
        self.operand = operand
        self.teks = teks
    }
}

/// Teks node, diberi kurung jika bukan bentuk atomik atau berupa angka negatif.
func kurung(_ n: Node) -> String {
    ATOMIK.contains(n.op) && !n.teks.hasPrefix("-") ? n.teks : "(\(n.teks))"
}

/// Gabungkan node `x` dan `y` dengan operator biner `op`; nil jika tidak valid.
///
/// Operator komutatif sekaligus asosiatif diratakan dan diurutkan agar ekspresi
/// setara (a+b dan b+a, (a+b)+c dan a+(b+c)) memiliki teks yang sama.
func gabung(_ op: Op, _ x: Node, _ y: Node) -> Node? {
    if op == .gabung {
        let boleh: (Node) -> Bool = { $0.op == nil || $0.op == .gabung }
        guard boleh(x), boleh(y) else { return nil }
        let teks = x.teks + y.teks
        guard let v = Int(teks), v <= BATAS_NILAI, let nilai = Frac(v) else { return nil }
        return Node(nilai: nilai, op: .gabung, operand: [x, y], teks: teks)
    }

    guard let nilai = hitungBiner(op, x.nilai, y.nilai), !nilai.lampauiBatas else { return nil }
    let anak: [Node]
    let teks: String
    if KOMUTATIF_ASOSIATIF.contains(op) {
        anak = [x, y].flatMap { $0.op == op ? $0.operand : [$0] }.sorted { $0.teks < $1.teks }
        if op == .fpb || op == .kpk {
            teks = "\(op)(\(anak.map { $0.teks }.joined(separator: ", ")))"
        } else {
            teks = anak.map(kurung).joined(separator: " \(SIMBOL[op]!) ")
        }
    } else {
        anak = [x, y]
        teks = "\(kurung(x)) \(SIMBOL[op]!) \(kurung(y))"
    }
    return Node(nilai: nilai, op: op, operand: anak, teks: teks)
}

/// Kembalikan `n` beserta variannya setelah dikenai satu operator unary.
///
/// Node yang sudah berupa hasil unary tidak ditumpuk lagi.
func varian(_ n: Node, _ unary: [Op]) -> [Node] {
    var hasil = [n]
    if let op = n.op, op.isUnary { return hasil }
    for op in unary {
        guard let nilai = hitungUnary(op, n.nilai), !nilai.lampauiBatas else { continue }
        let nama = op == .akar ? "sqrt" : op.rawValue
        let teks = op == .faktorial ? kurung(n) + "!" : "\(nama)(\(n.teks))"
        hasil.append(Node(nilai: nilai, op: op, operand: [n], teks: teks))
    }
    return hasil
}

// MARK: - Bentuk unik

// Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
// rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
// negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
final class Bentuk {
    let jenis: Character // "S" rantai +/-, "P" rantai */, "a" atom
    let nilai: Frac
    let kunci: String
    let bagian: [(Int, Bentuk)]
    let neg: Bool

    init(_ jenis: Character, _ nilai: Frac, _ kunci: String, _ bagian: [(Int, Bentuk)] = [], _ neg: Bool = false) {
        self.jenis = jenis
        self.nilai = nilai
        self.kunci = kunci
        self.bagian = bagian
        self.neg = neg
    }
}

func kunciUnik(_ b: Bentuk) -> String { (b.neg ? "-" : "") + b.kunci }

func rangkai(_ jenis: Character, _ nilai: Frac, _ bagian: [(Int, Bentuk)],
             _ plus: String, _ minus: String, _ neg: Bool = false) -> Bentuk {
    let urut = bagian.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.kunci < $1.1.kunci }
    let isi = urut.map { ($0.0 < 0 ? minus : plus) + $0.1.kunci }.joined()
    return Bentuk(jenis, nilai, "\(jenis)(\(isi))", urut, neg)
}

func rangkaiJumlah(_ nilai: Frac, _ bagian: [(Int, Bentuk)]) -> Bentuk {
    rangkai("S", nilai, bagian.map { ($0.1.nilai.n == 0 ? 1 : $0.0, $0.1) }, "+", "-")
}

/// Suku-suku yang disumbangkan `b` ke sebuah rantai +/-.
func suku(_ b: Bentuk, _ tanda: Int) -> [(Int, Bentuk)] {
    if b.jenis == "S" { return b.bagian.map { (tanda * $0.0, $0.1) } }
    if b.neg { return [(-tanda, Bentuk(b.jenis, Frac(-b.nilai.n, b.nilai.d)!, b.kunci, b.bagian))] }
    return [(tanda, b)]
}

/// Faktor yang disumbangkan `b` ke sebuah rantai */, beserta status tanda terbalik.
func faktor(_ b: Bentuk, _ pangkat: Int) -> ([(Int, Bentuk)], Bool) {
    if b.jenis == "P" { return (b.bagian.map { (pangkat * $0.0, $0.1) }, b.neg) }
    if b.jenis == "S" && b.nilai.n <= 0 {
        let balik = rangkaiJumlah(Frac(-b.nilai.n, b.nilai.d)!, b.bagian.map { (-$0.0, $0.1) })
        if b.nilai.n < 0 || balik.kunci < b.kunci { return ([(pangkat, balik)], true) }
    }
    return ([(pangkat, b)], false)
}

/// Bentuk kanonik dari node ekspresi.
func bentuk(_ n: Node) -> Bentuk {
    func daun(_ kunci: String) -> Bentuk { Bentuk("a", n.nilai, kunci) }
    var bagian: [(Int, Bentuk)] = []
    if n.op == .tambah || n.op == .kurang {
        for (i, t) in n.operand.enumerated() {
            bagian += suku(bentuk(t), n.op == .kurang && i > 0 ? -1 : 1)
        }
        return rangkaiJumlah(n.nilai, bagian)
    }
    if n.op == .kali || n.op == .bagi {
        var neg = false
        for (i, t) in n.operand.enumerated() {
            let (f, balik) = faktor(bentuk(t), n.op == .bagi && i > 0 ? -1 : 1)
            bagian += f
            neg = neg != balik
        }
        return rangkai("P", n.nilai, bagian.map { ($0.1.nilai.n == $0.1.nilai.d ? 1 : $0.0, $0.1) },
                       "*", "/", neg && n.nilai.n != 0)
    }
    guard let op = n.op, op != .gabung else { return daun(n.teks) }
    var args = n.operand.map { kunciUnik(bentuk($0)) }
    if KOMUTATIF_ASOSIATIF.contains(op) { args.sort() }
    return daun("\(op)(\(args.joined(separator: ",")))")
}

/// Simpan teks terpendek untuk tiap bentuk kanonik.
func simpan(_ hasil: inout [String: String], _ n: Node) {
    let k = kunciUnik(bentuk(n))
    if let lama = hasil[k], (lama.utf8.count, lama) <= (n.teks.utf8.count, n.teks) { return }
    hasil[k] = n.teks
}

// MARK: - Pencarian

/// Cari ekspresi unik dari `kartu` yang bernilai `target`.
///
/// Hanya operator di daftar yang diizinkan yang dipakai (lihat DASAR, SEMUA).
/// Pencarian berhenti setelah batas solusi tercapai (0 berarti cari semuanya).
/// Hasil diurutkan dari yang terpendek.
func solve24(_ kartu: [Int], target: Int = 24, operatorDiizinkan: [String] = SEMUA,
             maksSolusi: Int? = nil) -> [String] {
    guard let targetF = Frac(target) else { return [] }
    let biner = BINER.filter { operatorDiizinkan.contains($0) }.compactMap { Op(rawValue: $0) }
    let unary = UNARY.filter { operatorDiizinkan.contains($0) }.compactMap { Op(rawValue: $0) }
    var hasil: [String: String] = [:] // bentuk kanonik -> teks terpendek
    var sudah = Set<String>()
    var cukup = false

    func pasangan(_ a: Node, _ b: Node) -> [(Op, Node, Node)] {
        var daftar: [(Op, Node, Node)] = []
        for op in biner {
            daftar.append((op, a, b))
            if !KOMUTATIF_ASOSIATIF.contains(op) { daftar.append((op, b, a)) }
        }
        return daftar
    }

    // Penggabungan terakhir: apakah `x op y` (atau varian unary-nya) bisa bernilai target?
    func layak(_ op: Op, _ x: Node, _ y: Node) -> Bool {
        if op == .gabung { return true }
        guard let v = hitungBiner(op, x.nilai, y.nilai) else { return false }
        return v == targetF || unary.contains { hitungUnary($0, v) == targetF }
    }

    func rek(_ items: [Node]) {
        if items.count == 1 {
            let n = items[0]
            if n.nilai == targetF && sudah.insert(n.teks).inserted {
                simpan(&hasil, n)
                if let m = maksSolusi, m != 0, hasil.count >= m { cukup = true }
            }
            return
        }
        for i in 0..<items.count {
            for j in (i + 1)..<items.count {
                let sisa = items.enumerated().filter { $0.offset != i && $0.offset != j }.map { $0.element }
                for (op, x, y) in pasangan(items[i], items[j]) {
                    if sisa.isEmpty && !layak(op, x, y) { continue }
                    guard let n = gabung(op, x, y) else { continue }
                    for v in varian(n, unary) {
                        rek(sisa + [v])
                        if cukup { return }
                    }
                }
            }
        }
    }

    // Setiap kartu bisa dipakai apa adanya atau dengan satu operator unary.
    var pilihan: [[Node]] = []
    for k in kartu {
        guard let f = Frac(k) else { return [] }
        pilihan.append(varian(Node(nilai: f, op: nil, operand: [], teks: String(k)), unary))
    }
    var kombinasi: [[Node]] = [[]]
    for p in pilihan {
        kombinasi = kombinasi.flatMap { awal in p.map { awal + [$0] } }
    }
    var dilihat = Set<String>()
    for kombo in kombinasi {
        let urut = kombo.sorted { $0.teks < $1.teks }
        let kunci = urut.map { $0.teks }.joined(separator: "\u{0}")
        guard dilihat.insert(kunci).inserted else { continue }
        rek(urut)
        if cukup { break }
    }
    return hasil.values.sorted { ($0.utf8.count, $0) < ($1.utf8.count, $1) }
}

// MARK: - CLI

/// Ubah daftar teks (angka atau huruf A, J, Q, K) menjadi 4 bilangan bulat.
func bacaKartu(_ teks: [String]) -> [Int]? {
    var kartu: [Int] = []
    for x in teks {
        if let p = PETA[x.uppercased()] {
            kartu.append(p)
        } else if let v = Int(x.trimmingCharacters(in: .whitespaces)) {
            kartu.append(v)
        } else {
            return nil
        }
    }
    return kartu.count == 4 ? kartu : nil
}

let BANTUAN = """
Solver permainan 24 dengan operator diperluas

Pemakaian: solve24 [kartu ...] [opsi]

  kartu                 4 kartu (angka atau A, J, Q, K)
  --target N            target (default 24)
  --operator OP ...     'dasar', 'semua', atau nama operator: \(SEMUA.joined(separator: " "))
  --tampil N            jumlah ekspresi yang dicetak (default 20)
  --maks-solusi N       berhenti setelah N solusi (default 1000, 0 = tanpa batas)
  -h, --help            tampilkan bantuan ini
"""

func gagal(_ pesan: String) -> Never {
    FileHandle.standardError.write((pesan + "\n").data(using: .utf8)!)
    exit(2)
}

/// Cetak pertanyaan lalu baca satu baris; nil jika input sudah habis (EOF).
func tanya(_ pertanyaan: String) -> String? {
    print(pertanyaan, terminator: "")
    fflush(stdout)
    return readLine()
}

/// Validasi satu set kartu, cari solusinya, lalu cetak hasilnya.
func proses(_ teks: [String], target: Int, ops: [String], tampil: Int, maksSolusi: Int) {
    guard let kartu = bacaKartu(teks) else {
        print("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).")
        return
    }

    let solusi = solve24(kartu, target: target, operatorDiizinkan: ops, maksSolusi: maksSolusi)
    if solusi.isEmpty {
        print("Tidak ada solusi.")
        return
    }
    let batas = maksSolusi != 0 && solusi.count >= maksSolusi ? " (pencarian dihentikan di batas)" : ""
    print("Ditemukan \(solusi.count) solusi unik\(batas); terpendek lebih dulu:")
    for s in solusi.prefix(tampil) { print("  \(s) = \(target)") }
    if solusi.count > tampil { print("  ... dan \(solusi.count - tampil) lainnya") }
}

/// Baca argumen terminal, lalu jalankan sekali atau masuk mode interaktif.
func main() {
    let args = Array(CommandLine.arguments.dropFirst())
    var target = 24, tampil = 20, maksSolusi = 1000
    var opsOperator = ["semua"]
    var kartuTeks: [String] = []

    var i = 0
    while i < args.count {
        let a = args[i]
        switch a {
        case "-h", "--help":
            print(BANTUAN)
            return
        case "--operator":
            var ops: [String] = []
            while i + 1 < args.count, !args[i + 1].hasPrefix("--") {
                i += 1
                ops.append(args[i])
            }
            if ops.isEmpty { gagal("--operator butuh minimal satu nilai.") }
            opsOperator = ops
        case "--target", "--tampil", "--maks-solusi":
            guard i + 1 < args.count, let v = Int(args[i + 1]) else { gagal("\(a) butuh bilangan bulat.") }
            if a != "--target" && v < 0 { gagal("\(a) harus >= 0.") }
            i += 1
            if a == "--target" { target = v } else if a == "--tampil" { tampil = v } else { maksSolusi = v }
        default:
            if a.hasPrefix("--") { gagal("Opsi tidak dikenal: \(a)") }
            kartuTeks.append(a)
        }
        i += 1
    }

    let ops = opsOperator == ["dasar"] ? DASAR : opsOperator == ["semua"] ? SEMUA : opsOperator
    let tidakDikenal = ops.filter { !SEMUA.contains($0) }
    if !tidakDikenal.isEmpty {
        print("Operator tidak dikenal:", tidakDikenal.joined(separator: ", "))
        return
    }

    // Dengan kartu di argumen: jalankan sekali, lalu selesai.
    if !kartuTeks.isEmpty {
        proses(kartuTeks, target: target, ops: ops, tampil: tampil, maksSolusi: maksSolusi)
        return
    }

    // Mode interaktif: ulangi sampai pengguna memilih keluar.
    while let baris = tanya("Masukkan 4 angka (spasi): ") {
        let teks = baris.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        proses(teks, target: target, ops: ops, tampil: tampil, maksSolusi: maksSolusi)
        guard let pilihan = tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: "),
              !pilihan.lowercased().hasPrefix("q") else { break }
        print()
    }
}

main()
