"use strict";

const PETA = new Map([["A", 1n], ["J", 11n], ["Q", 12n], ["K", 13n]]);

function fpb(a, b) {
    if (a < 0n) a = -a;
    if (b < 0n) b = -b;
    while (b) [a, b] = [b, a % b];
    return a;
}

/** Buat pecahan eksak [pembilang, penyebut] yang sederhana, penyebut > 0. */
function pecahan(n, d = 1n) {
    if (d < 0n) [n, d] = [-n, -d];
    const g = fpb(n, d);
    return [n / g, d / g];
}

/** Kembalikan teks node, diberi tanda kurung jika bukan angka tunggal. */
function kurung(n) {
    return n.op === null && !n.teks.startsWith("-") ? n.teks : `(${n.teks})`;
}

const urutTeks = (a, b) => (a.teks < b.teks ? -1 : a.teks > b.teks ? 1 : 0);

/**
 * Gabungkan dua node dengan operator `op`, hasilnya node baru.
 *
 * Untuk + dan *, operand diratakan dan diurutkan agar a+b sama dengan b+a
 * dan (a+b)+c sama dengan a+(b+c). Mengembalikan null jika pembagian dengan nol.
 */
function gabung(op, x, y) {
    const [a, b] = x.nilai;
    const [c, d] = y.nilai;
    if (op === "+" || op === "*") {
        const nilai = op === "+" ? pecahan(a * d + c * b, b * d) : pecahan(a * c, b * d);
        const bagian = [x, y].flatMap((t) => (t.op === op ? t.operand : [t])).sort(urutTeks);
        return { nilai, op, operand: bagian, teks: bagian.map(kurung).join(` ${op} `) };
    }
    if (op === "/" && c === 0n) return null;
    const nilai = op === "-" ? pecahan(a * d - c * b, b * d) : pecahan(a * d, b * c);
    return { nilai, op, operand: [x, y], teks: `${kurung(x)} ${op} ${kurung(y)}` };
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

const lawanNilai = (b) => [-b.nilai[0], b.nilai[1]];
const nolJadiPlus = (bagian) => bagian.map(([s, t]) => [t.nilai[0] === 0n ? 1 : s, t]);

/** Suku-suku yang disumbangkan `b` ke sebuah rantai +/-. */
function suku(b, tanda) {
    if (b.jenis === "S") return b.bagian.map(([s, t]) => [tanda * s, t]);
    if (b.neg) return [[-tanda, { ...b, nilai: lawanNilai(b), neg: false }]];
    return [[tanda, b]];
}

/** [faktor-faktor, tanda terbalik?] yang disumbangkan `b` ke sebuah rantai * dan /. */
function faktor(b, pangkat) {
    if (b.jenis === "P") return [b.bagian.map(([e, t]) => [pangkat * e, t]), b.neg];
    if (b.jenis === "S" && b.nilai[0] <= 0n) {
        const balik = rangkai("S", lawanNilai(b), nolJadiPlus(b.bagian.map(([s, t]) => [-s, t])), "+-");
        if (b.nilai[0] < 0n || balik.kunci < b.kunci) return [[[pangkat, balik]], true];
    }
    return [[[pangkat, b]], false];
}

/** Bentuk kanonik dari node ekspresi. */
function bentuk(n) {
    if (n.op === "+" || n.op === "-") {
        const semuaSuku = n.operand.flatMap((t, i) => suku(bentuk(t), n.op === "-" && i ? -1 : 1));
        return rangkai("S", n.nilai, nolJadiPlus(semuaSuku), "+-");
    }
    if (n.op === "*" || n.op === "/") {
        const semuaFaktor = [];
        let neg = false;
        n.operand.forEach((t, i) => {
            const [f, balik] = faktor(bentuk(t), n.op === "/" && i ? -1 : 1);
            semuaFaktor.push(...f);
            neg = neg !== balik;
        });
        return rangkai("P", n.nilai, semuaFaktor.map(([e, t]) => [t.nilai[0] === t.nilai[1] ? 1 : e, t]), "*/",
            neg && n.nilai[0] !== 0n);
    }
    return { jenis: "a", nilai: n.nilai, kunci: n.teks, bagian: [], neg: false };
}

const kunciUnik = (b) => (b.neg ? "-" : "") + b.kunci;

/** Simpan teks terpendek untuk tiap bentuk kanonik. */
function simpan(hasil, n) {
    const k = kunciUnik(bentuk(n));
    const lama = hasil.get(k);
    if (lama === undefined || n.teks.length < lama.length
        || (n.teks.length === lama.length && n.teks < lama)) hasil.set(k, n.teks);
}

/**
 * Kembalikan daftar terurut ekspresi unik dari `nums` yang bernilai `target`.
 *
 * Pada setiap langkah, dua angka dipilih lalu digabung dengan semua operator
 * (urutan terbalik dicoba untuk - dan /), sampai tersisa satu nilai.
 */
function solve24(nums, target = 24) {
    const t = BigInt(target);
    const hasil = new Map(); // bentuk kanonik -> teks terpendek

    function rek(items) {
        if (items.length === 1) {
            const [n, d] = items[0].nilai;
            if (n === t && d === 1n) simpan(hasil, items[0]);
            return;
        }
        for (let i = 0; i < items.length; i++) {
            for (let j = i + 1; j < items.length; j++) {
                const a = items[i];
                const b = items[j];
                const sisa = items.filter((_, k) => k !== i && k !== j);
                for (const [op, x, y] of [["+", a, b], ["*", a, b], ["-", a, b],
                    ["-", b, a], ["/", a, b], ["/", b, a]]) {
                    const n = gabung(op, x, y);
                    if (n !== null) rek([...sisa, n]);
                }
            }
        }
    }

    rek(nums.map((x) => ({ nilai: pecahan(BigInt(x)), op: null, operand: [], teks: String(x) })));
    return [...hasil.values()].sort();
}

/** Ubah teks (angka atau huruf A, J, Q, K) menjadi BigInt; lempar error jika tidak valid. */
function bacaAngka(teks) {
    return PETA.get(teks.toUpperCase()) ?? BigInt(/^[+-]?\d+$/.test(teks) ? teks : "x");
}

/** Validasi satu baris input, cari solusinya, lalu cetak hasilnya. */
function proses(baris) {
    let angka;
    try {
        angka = baris.split(/\s+/).filter(Boolean).map(bacaAngka);
        if (angka.length !== 4) throw new Error();
    } catch {
        console.log("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).");
        return;
    }
    const solusi = solve24(angka);
    console.log(solusi.length ? `Ditemukan ${solusi.length} solusi unik:` : "Tidak ada solusi.");
    for (const s of solusi) console.log(`  ${s} = 24`);
}

/** Ulangi input sampai pengguna memilih keluar atau input habis. */
async function main() {
    const rl = require("readline").createInterface({ input: process.stdin, output: process.stdout });
    const antrean = rl[Symbol.asyncIterator]();
    const tanya = async (pertanyaan) => {
        process.stdout.write(pertanyaan);
        const { value, done } = await antrean.next();
        return done ? null : value;
    };
    for (;;) {
        const baris = await tanya("Masukkan 4 angka (spasi): ");
        if (baris === null) break;
        proses(baris);
        const pilihan = await tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ");
        if (pilihan === null || pilihan.toLowerCase().startsWith("q")) break;
        console.log();
    }
    rl.close();
}

if (require.main === module) main();
module.exports = { solve24 };
