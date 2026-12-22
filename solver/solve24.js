#!/usr/bin/env node
"use strict";
/**
 * Solver permainan 24 dengan operator yang diperluas.
 *
 * Operator biner : tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor,
 *                  dan (bitwise AND), atau (bitwise OR), gabung (penyambungan angka)
 * Operator unary : faktorial, akar (akar kuadrat), floor, ceil
 *
 * Kelompok siap pakai: DASAR (empat operasi biasa) dan SEMUA (semuanya).
 *
 * Aturan dan batasan (agar hasil tetap eksak dan pencarian terkendali):
 *   - Semua nilai berupa pecahan eksak (kelas Frac berbasis BigInt).
 *   - pangkat: eksponen harus bilangan bulat, |eksponen| <= MAKS_EKSPONEN; a^1 dan
 *     1^b dilewati karena hanya mengulang nilai yang sama.
 *   - modulo, fpb, kpk, xor, dan, atau: operand harus bilangan bulat >= 0
 *     (fpb dan kpk >= 1, modulo dengan pembagi > 0).
 *   - faktorial: bilangan bulat 3..MAKS_FAKTORIAL (0!, 1!, 2! hanya mengulang nilai).
 *   - akar: hanya jika hasilnya rasional (kuadrat sempurna); 0 dan 1 dilewati.
 *   - floor dan ceil: hanya berguna pada nilai non-bulat.
 *   - gabung: hanya untuk kartu asli (atau hasil gabungan kartu), mis. 1 dan 2
 *     menjadi 12 atau 21. Pada teks, angka gabungan ditulis seperti angka biasa.
 *   - Operator unary tidak ditumpuk (tidak ada akar dari faktorial dan sebagainya).
 *   - Nilai antara dengan |nilai| > BATAS_NILAI dibuang.
 *
 * Tanpa kartu di argumen, program berjalan interaktif: setelah hasil keluar, tekan
 * Enter untuk input lagi atau ketik q untuk keluar.
 *
 * Pemakaian:
 *     node solve24.js                           # tanya 4 angka, semua operator
 *     node solve24.js 8 8 3 3 --operator dasar
 *     node solve24.js 1 1 1 4 --operator tambah kurang kali bagi faktorial
 *     node solve24.js A Q K 8 --tampil 50 --maks-solusi 0
 */

const BINER = ["tambah", "kurang", "kali", "bagi", "pangkat", "modulo",
    "fpb", "kpk", "xor", "dan", "atau", "gabung"];
const UNARY = ["faktorial", "akar", "floor", "ceil"];
const DASAR = ["tambah", "kurang", "kali", "bagi"];
const SEMUA = [...BINER, ...UNARY];

const SIMBOL = {
    tambah: "+", kurang: "-", kali: "*", bagi: "/", pangkat: "^",
    modulo: "%", xor: "xor", dan: "&", atau: "|"
};
const KOMUTATIF_ASOSIATIF = new Set(["tambah", "kali", "fpb", "kpk", "xor", "dan", "atau"]);
const ATOMIK = new Set([null, "gabung", "faktorial", "akar", "floor", "ceil", "fpb", "kpk"]);
const PETA = { A: 1, J: 11, Q: 12, K: 13 };

const BATAS_NILAI = 10n ** 7n;
const MAKS_EKSPONEN = 10;
const MAKS_FAKTORIAL = 10;

// ------------------------------------------------------------ bantuan BigInt ---
const absBig = (x) => (x < 0n ? -x : x);

function gcdBig(a, b) {
    a = absBig(a);
    b = absBig(b);
    while (b) [a, b] = [b, a % b];
    return a;
}

const lcmBig = (a, b) => (a / gcdBig(a, b)) * b;

/**
 * Akar kuadrat bulat (dibulatkan ke bawah) untuk n >= 0.
 *
 * @param {bigint} n
 * @returns {bigint}
 */
function isqrtBig(n) {
    if (n < 2n) return n;
    let x = n;
    let y = (x + 1n) / 2n;
    while (y < x) {
        x = y;
        y = (x + n / x) / 2n;
    }
    return x;
}

function faktorialBig(n) {
    let h = 1n;
    for (let i = 2n; i <= n; i++) h *= i;
    return h;
}

/** Pecahan eksak, selalu dalam bentuk paling sederhana dengan penyebut > 0. */
class Frac {
    constructor(n, d = 1n) {
        n = BigInt(n);
        d = BigInt(d);
        if (d < 0n) {
            n = -n;
            d = -d;
        }
        const g = gcdBig(n, d);
        this.n = n / g;
        this.d = d / g;
    }
    add(o) { return new Frac(this.n * o.d + o.n * this.d, this.d * o.d); }
    sub(o) { return new Frac(this.n * o.d - o.n * this.d, this.d * o.d); }
    mul(o) { return new Frac(this.n * o.n, this.d * o.d); }
    div(o) { return new Frac(this.n * o.d, this.d * o.n); }
    pow(e) {
        return e >= 0
            ? new Frac(this.n ** BigInt(e), this.d ** BigInt(e))
            : new Frac(this.d ** BigInt(-e), this.n ** BigInt(-e));
    }
    isInt() { return this.d === 1n; }
    isZero() { return this.n === 0n; }
    eq(o) { return this.n === o.n && this.d === o.d; }
    melebihiBatas() { return absBig(this.n) > BATAS_NILAI * this.d; }
    floor() { return this.n >= 0n ? this.n / this.d : -((-this.n + this.d - 1n) / this.d); }
    ceil() { return this.n >= 0n ? (this.n + this.d - 1n) / this.d : -(-this.n / this.d); }
    toNumber() { return Number(this.n) / Number(this.d); }
}

const SATU = new Frac(1);

// ------------------------------------------------------------ operasi nilai ---
/** Kembalikan [a, b] sebagai BigInt jika keduanya bilangan bulat >= 0, selain itu null. */
function bulatTakNegatif(a, b) {
    if (!a.isInt() || !b.isInt() || a.n < 0n || b.n < 0n) return null;
    return [a.n, b.n];
}

/**
 * Hitung a^b sesuai batasan modul; null jika tidak diizinkan.
 *
 * @param {Frac} a
 * @param {Frac} b
 * @returns {Frac|null}
 */
function hitungPangkat(a, b) {
    if (!b.isInt() || a.eq(SATU)) return null;
    const e = Number(b.n);
    if (Math.abs(e) > MAKS_EKSPONEN || e === 1 || (a.isZero() && e <= 0)) return null;
    if (!a.isZero() && e * Math.log10(Math.abs(a.toNumber())) > Math.log10(Number(BATAS_NILAI))) {
        return null;
    }
    return a.pow(e);
}

/**
 * Hitung `a op b`; null jika tidak valid.
 *
 * @param {string} op
 * @param {Frac} a
 * @param {Frac} b
 * @returns {Frac|null}
 */
function hitungBiner(op, a, b) {
    switch (op) {
        case "tambah": return a.add(b);
        case "kurang": return a.sub(b);
        case "kali": return a.mul(b);
        case "bagi": return b.isZero() ? null : a.div(b);
        case "pangkat": return hitungPangkat(a, b);
    }
    const pasang = bulatTakNegatif(a, b);
    if (pasang === null) return null;
    const [i, j] = pasang;
    if (op === "modulo") return j > 0n ? new Frac(i % j) : null;
    if (op === "fpb" || op === "kpk") {
        if (i === 0n || j === 0n) return null;
        return new Frac(op === "fpb" ? gcdBig(i, j) : lcmBig(i, j));
    }
    return new Frac({ xor: i ^ j, dan: i & j, atau: i | j }[op]);
}

/**
 * Hitung operator unary `op` pada `a`; null jika tidak valid atau sepele.
 *
 * @param {string} op
 * @param {Frac} a
 * @returns {Frac|null}
 */
function hitungUnary(op, a) {
    if (op === "faktorial") {
        if (a.isInt() && a.n >= 3n && a.n <= BigInt(MAKS_FAKTORIAL)) return new Frac(faktorialBig(a.n));
    } else if (op === "akar") {
        if (a.n > 0n && !a.eq(SATU)) {
            const rn = isqrtBig(a.n);
            const rd = isqrtBig(a.d);
            if (rn * rn === a.n && rd * rd === a.d) return new Frac(rn, rd);
        }
    } else if (!a.isInt()) {
        return new Frac(op === "floor" ? a.floor() : a.ceil());
    }
    return null;
}

// ---------------------------------------------------------------- node ---------
const buatNode = (nilai, op, operand, teks) => ({ nilai, op, operand, teks });
const urutTeks = (a, b) => (a.teks < b.teks ? -1 : a.teks > b.teks ? 1 : 0);

/**
 * Teks node, diberi kurung jika bukan bentuk atomik atau berupa angka negatif.
 *
 * @param {object} n
 * @returns {string}
 */
function kurung(n) {
    return ATOMIK.has(n.op) && !n.teks.startsWith("-") ? n.teks : `(${n.teks})`;
}

/**
 * Gabungkan node `x` dan `y` dengan operator biner `op`; null jika tidak valid.
 *
 * Operator komutatif sekaligus asosiatif diratakan dan diurutkan agar ekspresi
 * setara (a+b dan b+a, (a+b)+c dan a+(b+c)) memiliki teks yang sama.
 *
 * @param {string} op
 * @param {object} x
 * @param {object} y
 * @returns {object|null}
 */
function gabung(op, x, y) {
    if (op === "gabung") {
        const boleh = (t) => t.op === null || t.op === "gabung";
        if (!boleh(x) || !boleh(y)) return null;
        const teks = x.teks + y.teks;
        if (!/^-?\d+$/.test(teks)) return null;
        const nilai = new Frac(BigInt(teks));
        return nilai.n <= BATAS_NILAI ? buatNode(nilai, "gabung", [x, y], teks) : null;
    }

    const nilai = hitungBiner(op, x.nilai, y.nilai);
    if (nilai === null || nilai.melebihiBatas()) return null;
    let anak;
    let teks;
    if (KOMUTATIF_ASOSIATIF.has(op)) {
        anak = [x, y].flatMap((t) => (t.op === op ? t.operand : [t])).sort(urutTeks);
        teks = op === "fpb" || op === "kpk"
            ? `${op}(${anak.map((t) => t.teks).join(", ")})`
            : anak.map(kurung).join(` ${SIMBOL[op]} `);
    } else {
        anak = [x, y];
        teks = `${kurung(x)} ${SIMBOL[op]} ${kurung(y)}`;
    }
    return buatNode(nilai, op, anak, teks);
}

/**
 * Kembalikan `n` beserta variannya setelah dikenai satu operator unary.
 *
 * Node yang sudah berupa hasil unary tidak ditumpuk lagi.
 *
 * @param {object} n
 * @param {string[]} unary
 * @returns {object[]}
 */
function varian(n, unary) {
    const hasil = [n];
    if (UNARY.includes(n.op)) return hasil;
    for (const op of unary) {
        const nilai = hitungUnary(op, n.nilai);
        if (nilai !== null && !nilai.melebihiBatas()) {
            const teks = op === "faktorial"
                ? kurung(n) + "!"
                : `${op === "akar" ? "sqrt" : op}(${n.teks})`;
            hasil.push(buatNode(nilai, op, [n], teks));
        }
    }
    return hasil;
}

/** Hasil kali Kartesius dari beberapa daftar (setara itertools.product). */
function* produk(daftar, i = 0, awal = []) {
    if (i === daftar.length) {
        yield awal;
        return;
    }
    for (const x of daftar[i]) yield* produk(daftar, i + 1, [...awal, x]);
}

// ------------------------------------------------------------- bentuk unik ---
// Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
// rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
// negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
function rangkai(jenis, nilai, bagian, simbol, neg = false) {
    bagian.sort(([s, a], [r, b]) => r - s || (a.kunci < b.kunci ? -1 : a.kunci > b.kunci ? 1 : 0));
    const isi = bagian.map(([arah, t]) => simbol[arah < 0 ? 1 : 0] + t.kunci).join("");
    return { jenis, nilai, kunci: `${jenis}(${isi})`, bagian, neg };
}

const lawanNilai = (b) => new Frac(-b.nilai.n, b.nilai.d);
const nolJadiPlus = (bagian) => bagian.map(([s, t]) => [t.nilai.n === 0n ? 1 : s, t]);

/** Suku-suku yang disumbangkan `b` ke sebuah rantai +/-. */
function suku(b, tanda) {
    if (b.jenis === "S") return b.bagian.map(([s, t]) => [tanda * s, t]);
    if (b.neg) return [[-tanda, { ...b, nilai: lawanNilai(b), neg: false }]];
    return [[tanda, b]];
}

/** [faktor-faktor, tanda terbalik?] yang disumbangkan `b` ke sebuah rantai * dan /. */
function faktor(b, pangkat) {
    if (b.jenis === "P") return [b.bagian.map(([e, t]) => [pangkat * e, t]), b.neg];
    if (b.jenis === "S" && b.nilai.n <= 0n) {
        const balik = rangkai("S", lawanNilai(b), nolJadiPlus(b.bagian.map(([s, t]) => [-s, t])), "+-");
        if (b.nilai.n < 0n || balik.kunci < b.kunci) return [[[pangkat, balik]], true];
    }
    return [[[pangkat, b]], false];
}

/** Bentuk kanonik dari node ekspresi. */
function bentuk(n) {
    if (n.op === "tambah" || n.op === "kurang") {
        const semuaSuku = n.operand.flatMap((t, i) => suku(bentuk(t), n.op === "kurang" && i ? -1 : 1));
        return rangkai("S", n.nilai, nolJadiPlus(semuaSuku), "+-");
    }
    if (n.op === "kali" || n.op === "bagi") {
        const semuaFaktor = [];
        let neg = false;
        n.operand.forEach((t, i) => {
            const [f, balik] = faktor(bentuk(t), n.op === "bagi" && i ? -1 : 1);
            semuaFaktor.push(...f);
            neg = neg !== balik;
        });
        return rangkai("P", n.nilai, semuaFaktor.map(([e, t]) => [t.nilai.n === t.nilai.d ? 1 : e, t]), "*/",
            neg && n.nilai.n !== 0n);
    }
    const daun = (kunci) => ({ jenis: "a", nilai: n.nilai, kunci, bagian: [], neg: false });
    if (n.op === null || n.op === "gabung") return daun(n.teks);
    const args = n.operand.map((t) => kunciUnik(bentuk(t)));
    if (KOMUTATIF_ASOSIATIF.has(n.op)) args.sort();
    return daun(`${n.op}(${args.join(",")})`);
}

const kunciUnik = (b) => (b.neg ? "-" : "") + b.kunci;

/** Simpan teks terpendek untuk tiap bentuk kanonik. */
function simpan(hasil, n) {
    const k = kunciUnik(bentuk(n));
    const lama = hasil.get(k);
    if (lama === undefined || n.teks.length < lama.length
        || (n.teks.length === lama.length && n.teks < lama)) hasil.set(k, n.teks);
}

// --------------------------------------------------------------- pencarian ----

/**
 * Cari ekspresi unik dari `kartu` yang bernilai `target`.
 *
 * Hanya operator di daftar yang diizinkan yang dipakai (lihat DASAR, SEMUA).
 * Pencarian berhenti setelah batas solusi tercapai (0 berarti cari semuanya).
 * Hasil diurutkan dari yang terpendek.
 *
 * @param {Array<number|bigint>} kartu
 * @param {number|bigint} [target=24]
 * @param {string[]} [operator=SEMUA]
 * @param {number|null} [maksSolusi=null]
 * @returns {string[]}
 */
function solve24(kartu, target = 24, operator = SEMUA, maksSolusi = null) {
    const targetF = new Frac(target);
    const biner = BINER.filter((o) => operator.includes(o));
    const unary = UNARY.filter((o) => operator.includes(o));
    const hasil = new Map(); // bentuk kanonik -> teks terpendek
    const dilihat = new Set();
    const CUKUP = Symbol("cukup");

    function* pasangan(a, b) {
        for (const op of biner) {
            yield [op, a, b];
            if (!KOMUTATIF_ASOSIATIF.has(op)) yield [op, b, a];
        }
    }

    // Penggabungan terakhir: apakah `x op y` (atau varian unary-nya) bisa bernilai target?
    function layak(op, x, y) {
        if (op === "gabung") return true;
        const v = hitungBiner(op, x.nilai, y.nilai);
        return v !== null && (v.eq(targetF) || unary.some((u) => hitungUnary(u, v)?.eq(targetF)));
    }

    function rek(items) {
        if (items.length === 1) {
            const n = items[0];
            if (n.nilai.eq(targetF) && !dilihat.has(n.teks)) {
                dilihat.add(n.teks);
                simpan(hasil, n);
                if (maksSolusi && hasil.size >= maksSolusi) throw CUKUP;
            }
            return;
        }
        for (let i = 0; i < items.length; i++) {
            for (let j = i + 1; j < items.length; j++) {
                const sisa = items.filter((_, k) => k !== i && k !== j);
                for (const [op, x, y] of pasangan(items[i], items[j])) {
                    if (!sisa.length && !layak(op, x, y)) continue;
                    const n = gabung(op, x, y);
                    if (n !== null) {
                        for (const v of varian(n, unary)) rek([...sisa, v]);
                    }
                }
            }
        }
    }

    const pilihan = kartu.map((k) => varian(buatNode(new Frac(k), null, [], String(k)), unary));
    const awal = new Map();
    for (const kombo of produk(pilihan)) {
        const urut = [...kombo].sort(urutTeks);
        const kunci = urut.map((t) => t.teks).join("\u0000");
        if (!awal.has(kunci)) awal.set(kunci, urut);
    }
    try {
        for (const items of awal.values()) rek(items);
    } catch (e) {
        if (e !== CUKUP) throw e;
    }
    return [...hasil.values()].sort((a, b) => a.length - b.length || (a < b ? -1 : a > b ? 1 : 0));
}

// --------------------------------------------------------------------- CLI ----

/**
 * Ubah daftar teks (angka atau huruf A, J, Q, K) menjadi 4 bilangan bulat.
 *
 * @param {string[]} teks
 * @returns {bigint[]}
 */
function bacaKartu(teks) {
    const kartu = teks.map((x) => {
        const p = PETA[x.toUpperCase()];
        if (p) return BigInt(p);
        if (!/^\s*[+-]?\d+\s*$/.test(x)) throw new Error("kartu tidak valid");
        return BigInt(x.trim()); // BigInt agar angka besar tidak kehilangan presisi
    });
    if (kartu.length !== 4) throw new Error("jumlah kartu harus 4");
    return kartu;
}

const BANTUAN = `Solver permainan 24 dengan operator diperluas

Pemakaian: node solve24.js [kartu ...] [opsi]

  kartu                 4 kartu (angka atau A, J, Q, K)
  --target N            target (default 24)
  --operator OP ...     'dasar', 'semua', atau nama operator: ${SEMUA.join(" ")}
  --tampil N            jumlah ekspresi yang dicetak (default 20)
  --maks-solusi N       berhenti setelah N solusi (default 1000, 0 = tanpa batas)
  -h, --help            tampilkan bantuan ini`;

/** Validasi satu set kartu, cari solusinya, lalu cetak hasilnya. */
function proses(teks, opsi, operator) {
    let kartu;
    try {
        kartu = bacaKartu(teks);
    } catch {
        console.log("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).");
        return;
    }

    const solusi = solve24(kartu, opsi.target, operator, opsi.maksSolusi);
    if (!solusi.length) {
        console.log("Tidak ada solusi.");
        return;
    }
    const batas = opsi.maksSolusi && solusi.length >= opsi.maksSolusi
        ? " (pencarian dihentikan di batas)" : "";
    console.log(`Ditemukan ${solusi.length} solusi unik${batas}; terpendek lebih dulu:`);
    for (const s of solusi.slice(0, opsi.tampil)) console.log(`  ${s} = ${opsi.target}`);
    if (solusi.length > opsi.tampil) console.log(`  ... dan ${solusi.length - opsi.tampil} lainnya`);
}

/** Baca argumen terminal, lalu jalankan sekali atau masuk mode interaktif. */
async function main() {
    const args = process.argv.slice(2);
    const opsi = { target: 24, operator: ["semua"], tampil: 20, maksSolusi: 1000 };
    const kunciAngka = { "--target": "target", "--tampil": "tampil", "--maks-solusi": "maksSolusi" };
    const kartuTeks = [];

    for (let i = 0; i < args.length; i++) {
        const a = args[i];
        if (a === "-h" || a === "--help") {
            console.log(BANTUAN);
            return;
        }
        if (a === "--operator") {
            const ops = [];
            while (i + 1 < args.length && !args[i + 1].startsWith("--")) ops.push(args[++i]);
            if (!ops.length) {
                console.error("--operator butuh minimal satu nilai.");
                process.exitCode = 2;
                return;
            }
            opsi.operator = ops;
        } else if (Object.hasOwn(kunciAngka, a)) {
            const v = args[++i];
            if (v === undefined || !/^[+-]?\d+$/.test(v)) {
                console.error(`${a} butuh bilangan bulat.`);
                process.exitCode = 2;
                return;
            }
            if (a !== "--target" && Number(v) < 0) {
                console.error(`${a} harus >= 0.`);
                process.exitCode = 2;
                return;
            }
            opsi[kunciAngka[a]] = a === "--target" ? BigInt(v) : Number(v);
        } else if (a.startsWith("--")) {
            console.error(`Opsi tidak dikenal: ${a}`);
            process.exitCode = 2;
            return;
        } else {
            kartuTeks.push(a);
        }
    }

    const op = opsi.operator;
    const operator = op.length === 1 && op[0] === "dasar" ? DASAR
        : op.length === 1 && op[0] === "semua" ? SEMUA : op;
    const tidakDikenal = operator.filter((o) => !SEMUA.includes(o));
    if (tidakDikenal.length) {
        console.log("Operator tidak dikenal:", tidakDikenal.join(", "));
        return;
    }

    // Dengan kartu di argumen: jalankan sekali, lalu selesai.
    if (kartuTeks.length) {
        proses(kartuTeks, opsi, operator);
        return;
    }

    // Mode interaktif: ulangi sampai pengguna memilih keluar.
    const rl = require("readline").createInterface({ input: process.stdin, output: process.stdout });
    const baris = rl[Symbol.asyncIterator]();
    const tanya = async (pertanyaan) => {
        process.stdout.write(pertanyaan);
        const { value, done } = await baris.next();
        return done ? null : value;
    };
    for (;;) {
        const masukan = await tanya("Masukkan 4 angka (spasi): ");
        if (masukan === null) break;
        proses(masukan.trim().split(/\s+/).filter(Boolean), opsi, operator);
        const pilihan = await tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ");
        if (pilihan === null || pilihan.toLowerCase().startsWith("q")) break;
        console.log();
    }
    rl.close();
}

module.exports = { solve24, Frac, BINER, UNARY, DASAR, SEMUA };

if (require.main === module) main();
