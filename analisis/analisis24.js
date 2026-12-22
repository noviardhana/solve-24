#!/usr/bin/env node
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
// Needs only Node.js, no extra packages. Charts are written as SVG.
//
// Usage:
//   node analisis/analisis24.js
//   node analisis/analisis24.js --bobot seragam --maks 9 --folder hasil/hasil_seragam
//   node analisis/analisis24.js --tanpa-grafik
//   node analisis/analisis24.js --jobs 4
//
// Percentages in the output are weighted, except analysis 7 (solver cost),
// which is computed per hand type without weights.
"use strict";

const fs = require("fs");
const path = require("path");
const {
  Worker,
  isMainThread,
  parentPort,
  workerData,
} = require("worker_threads");

const OPERATOR = ["+", "-", "*", "/"];
const NAMA_POLA = [
  "semua beda",
  "satu pasang",
  "dua pasang",
  "tiga kembar",
  "empat kembar",
];

// =============================================================== FRACTIONS ===
// Exact fraction {n, d}: always reduced, with a positive denominator.
// With --maks <= 100 all numbers stay far below the safe-integer limit.
function gcd(a, b) {
  a = Math.abs(a);
  b = Math.abs(b);
  while (b) [a, b] = [b, a % b];
  return a;
}

function pecahan(n, d = 1) {
  if (d < 0) {
    n = -n;
    d = -d;
  }
  const g = gcd(n, d);
  // "+ 0" turns -0 into 0.
  return { n: n / g + 0, d: d / g };
}

const tambah = (a, b) => pecahan(a.n * b.d + b.n * a.d, a.d * b.d);
const kurang = (a, b) => pecahan(a.n * b.d - b.n * a.d, a.d * b.d);
const kali = (a, b) => pecahan(a.n * b.n, a.d * b.d);
const bagi = (a, b) => pecahan(a.n * b.d, a.d * b.n);
const banding = (a, b) => a.n * b.d - b.n * a.d;
const kunciPecahan = (a) => `${a.n}/${a.d}`;

// ================================================================= SOLVER ===
// Canonical (strict) form of a node, used to count unique solutions.
// Each node is a sign times a non-negative body. + and - chains become one
// sum, * and / chains one product. Dividing by 1 equals multiplying by 1,
// subtracting 0 equals adding 0, and sign pairs cancel, so
// (a-b)*(c-d) equals (b-a)*(d-c).
// A form is {tanda (sign), jenis ("" number, "+" sum, "*" product), atas, bawah,
// teks}; atas/bawah hold [text, neutral] items added/subtracted or
// multiplied/divided, where neutral marks a 0 term or a 1 factor.

// Canonical form of x op y, whose value is nilai.
function bentuk(op, x, y, nilai) {
  const jenis = op === "+" || op === "-" ? "+" : "*";
  let atas = [];
  let bawah = [];
  let tanda = 1;
  [x, y].forEach((anak, i) => {
    const k = anak.kanon;
    let balik = i === 1 && (op === "-" || op === "/");
    if (jenis === "+") balik = anak.nilai.n !== 0 && k.tanda < 0 !== balik;
    else tanda *= k.tanda;
    let u = k.atas;
    let v = k.bawah;
    if (k.jenis !== jenis) {
      const netral =
        jenis === "+"
          ? anak.nilai.n === 0
          : Math.abs(anak.nilai.n) === anak.nilai.d;
      u = [[k.jenis ? `(${k.teks})` : k.teks, netral]];
      v = [];
    }
    atas.push(...(balik ? v : u));
    bawah.push(...(balik ? u : v));
  });
  atas.push(...bawah.filter((t) => t[1]));
  bawah = bawah.filter((t) => !t[1]);
  const urut = (a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0);
  atas.sort(urut);
  bawah.sort(urut);
  const tulis = (a, b) =>
    a.map((t) => t[0]).join(jenis === "+" ? " + " : " * ") +
    b.map((t) => (jenis === "+" ? " - " : " / ") + t[0]).join("");
  if (jenis === "+") {
    if (nilai.n < 0) {
      [atas, bawah] = [bawah, atas];
      tanda = -1;
    } else if (
      nilai.n === 0 &&
      bawah.length &&
      tulis(bawah, atas) < tulis(atas, bawah)
    ) {
      [atas, bawah] = [bawah, atas];
    }
  } else if (nilai.n === 0) {
    tanda = 1;
  }
  return { tanda, jenis, atas, bawah, teks: tulis(atas, bawah) };
}

// Node: {nilai, op, operand, teks, frac, kedalaman, kanon}; op is null for a single number.
const kurung = (n) => (n.op === null ? n.teks : `(${n.teks})`);

// Combine x and y with op. For + and *, operands are flattened and sorted so
// equivalent expressions produce the same text. Returns null on division by zero.
function gabung(op, x, y) {
  let anak, nilai, teks;
  if (op === "+" || op === "*") {
    anak = [x, y]
      .flatMap((t) => (t.op === op ? t.operand : [t]))
      .sort((a, b) => (a.teks < b.teks ? -1 : a.teks > b.teks ? 1 : 0));
    nilai = anak.reduce(
      (v, t) => (op === "+" ? tambah : kali)(v, t.nilai),
      pecahan(op === "+" ? 0 : 1),
    );
    teks = anak.map(kurung).join(` ${op} `);
  } else {
    if (op === "/" && y.nilai.n === 0) return null;
    anak = [x, y];
    nilai = (op === "-" ? kurang : bagi)(x.nilai, y.nilai);
    teks = `${kurung(x)} ${op} ${kurung(y)}`;
  }
  return {
    nilai,
    op,
    operand: anak,
    teks,
    frac: nilai.d !== 1 || anak.some((t) => t.frac),
    kedalaman: 1 + Math.max(...anak.map((t) => t.kedalaman)),
    kanon: bentuk(op, x, y, nilai),
  };
}

// Find all expressions over the cards that evaluate to the target. Returns the
// solutions with distinct text, the unique canonical solutions and the call count.
function solve24(kartu, target = 24) {
  const hasil = new Map();
  const unik = new Set();
  let panggilan = 0;

  function rek(items) {
    panggilan++;
    if (items.length === 1) {
      const { nilai, teks, kanon } = items[0];
      if (nilai.d === 1 && nilai.n === target) {
        hasil.set(teks, items[0]);
        unik.add(kanon.tanda > 0 ? kanon.teks : `-(${kanon.teks})`);
      }
      return;
    }
    for (let i = 0; i < items.length; i++) {
      for (let j = i + 1; j < items.length; j++) {
        const a = items[i];
        const b = items[j];
        const sisa = items.filter((_, k) => k !== i && k !== j);
        for (const [op, x, y] of [
          ["+", a, b],
          ["*", a, b],
          ["-", a, b],
          ["-", b, a],
          ["/", a, b],
          ["/", b, a],
        ]) {
          if (items.length === 2) {
            // Last level: check the value first; build the node only on a hit.
            if (op === "/" && y.nilai.n === 0) continue;
            const hitung =
              op === "+" ? tambah : op === "*" ? kali : op === "-" ? kurang : bagi;
            const v = hitung(x.nilai, y.nilai);
            if (v.d !== 1 || v.n !== target) {
              panggilan++;
              continue;
            }
          }
          const n = gabung(op, x, y);
          if (n !== null) rek([...sisa, n]);
        }
      }
    }
  }

  rek(
    kartu.map((x) => ({
      nilai: pecahan(x),
      op: null,
      operand: [],
      teks: String(x),
      frac: false,
      kedalaman: 0,
      kanon: { tanda: 1, jenis: "", teks: String(x) },
    })),
  );
  return { solusi: [...hasil.values()], unik: [...unik].sort(), panggilan };
}

// All values reachable from items (sorted fractions), memoized.
// The result is a Map of key -> fraction.
function terjangkau(items, memo) {
  const kunci = items.map(kunciPecahan).join(" ");
  let hasil = memo.get(kunci);
  if (hasil) return hasil;
  hasil = new Map();
  if (items.length === 1) {
    hasil.set(kunci, items[0]);
  } else {
    for (let i = 0; i < items.length; i++) {
      for (let j = i + 1; j < items.length; j++) {
        const a = items[i];
        const b = items[j];
        const sisa = items.filter((_, k) => k !== i && k !== j);
        const kandidat = [tambah(a, b), kali(a, b), kurang(a, b), kurang(b, a)];
        if (b.n !== 0) kandidat.push(bagi(a, b));
        if (a.n !== 0) kandidat.push(bagi(b, a));
        for (const n of new Map(
          kandidat.map((v) => [kunciPecahan(v), v]),
        ).values()) {
          for (const [k, v] of terjangkau([...sisa, n].sort(banding), memo))
            hasil.set(k, v);
        }
      }
    }
  }
  memo.set(kunci, hasil);
  return hasil;
}

// ============================================================ DATA & WEIGHTING
function hitungKemunculan(kartu) {
  const m = new Map();
  for (const v of kartu) m.set(v, (m.get(v) || 0) + 1);
  return [...m.values()];
}

// Number of physical hands from a 52-card deck: product of C(4, m) per value.
const bobotDek = (kartu) =>
  hitungKemunculan(kartu).reduce((b, m) => b * [1, 4, 6, 4, 1][m], 1);

function namaPola(kartu) {
  const pola = hitungKemunculan(kartu)
    .sort((a, b) => b - a)
    .join("");
  return NAMA_POLA[["1111", "211", "22", "31", "4"].indexOf(pola)];
}

function semuaTangan(maks = 13, bobot = "dek") {
  const daftar = [];
  for (let a = 1; a <= maks; a++)
    for (let b = a; b <= maks; b++)
      for (let c = b; c <= maks; c++)
        for (let d = c; d <= maks; d++) {
          const kartu = [a, b, c, d];
          daftar.push({ kartu, bobot: bobot === "dek" ? bobotDek(kartu) : 1 });
        }
  return daftar;
}

function selesaikan({ kartu, bobot }, target) {
    const t0 = process.hrtime.bigint();
    const { solusi, unik, panggilan } = solve24(kartu, target);
    const waktuMs = Number(process.hrtime.bigint() - t0) / 1e6;
    const solvable = solusi.length > 0;
    return {
      kartu,
      bobot,
      solusi,
      unik,
      panggilan,
      waktuMs,
      solvable,
      pola: namaPola(kartu),
      hanyaPecahan: solvable && solusi.every((s) => s.frac),
      kurungMin: solvable
        ? Math.min(...solusi.map((s) => s.teks.split("(").length - 1))
        : null,
      kedalamanMin: solvable
        ? Math.min(...solusi.map((s) => s.kedalaman))
        : null,
  };
}

// Solves every hand, using `jobs` worker threads. The order of daftar is kept.
async function kumpulkanData(daftar, target = 24, jobs = 1) {
  if (jobs <= 1) return daftar.map((j) => selesaikan(j, target));
  const jumlahPekerja = Math.min(jobs, daftar.length);
  const data = new Array(daftar.length);
  await Promise.all(
    Array.from(
      { length: jumlahPekerja },
      (_, awal) =>
        new Promise((selesai, gagal) => {
          const w = new Worker(__filename, {
            workerData: { daftar, target, awal, lompat: jumlahPekerja },
          });
          w.on("message", (bagian) => {
            for (const [i, t] of bagian) data[i] = t;
          });
          w.on("error", gagal);
          w.on("exit", (kode) =>
            kode ? gagal(new Error(`worker berhenti (${kode})`)) : selesai(),
          );
        }),
    ),
  );
  return data;
}

// Worker side: solve every `lompat`-th hand, starting at `awal`.
function jalankanPekerja({ daftar, target, awal, lompat }) {
  const bagian = [];
  for (let i = awal; i < daftar.length; i += lompat) {
    const t = selesaikan(daftar[i], target);
    // Send only the fields the analyses read, to keep the copy small.
    t.solusi = t.solusi.map(({ teks, frac, kedalaman }) => ({
      teks,
      frac,
      kedalaman,
    }));
    bagian.push([i, t]);
  }
  parentPort.postMessage(bagian);
}

const persen = (bagian, total) => (total ? (100 * bagian) / total : 0);
const jumlah = (arr) => arr.reduce((s, x) => s + x, 0);
const bobotTotal = (data) => jumlah(data.map((t) => t.bobot));
const naikkan = (map, k, v) => map.set(k, (map.get(k) || 0) + v);
const urutKunci = (map) => new Map([...map].sort((a, b) => a[0] - b[0]));

// ========================================================= SEVEN ANALYSES ===
// (1) Distribution of the number of unique solutions per hand.
function analisisKesulitan(data) {
  const dist = new Map();
  for (const t of data) naikkan(dist, t.unik.length, t.bobot);
  return {
    dist: urutKunci(dist),
    tersulit: data.filter((t) => t.unik.length === 1),
  };
}

// (2) Solvable hands whose solutions ALL pass through a non-integer value.
function analisisPecahan(data, maks) {
  const ok = data.filter((t) => t.solvable);
  const rasio = new Map();
  for (let v = 1; v <= maks; v++) {
    const punya = ok.filter((t) => t.kartu.includes(v));
    rasio.set(
      v,
      persen(
        bobotTotal(punya.filter((t) => t.hanyaPecahan)),
        bobotTotal(punya),
      ),
    );
  }
  return { pecahan: ok.filter((t) => t.hanyaPecahan), rasio };
}

// (3) Weighted percentage of hands that are solvable for each target 1..100.
function analisisTarget(daftar) {
  const hitung = new Array(101).fill(0);
  const memo = new Map();
  for (const { kartu, bobot } of daftar) {
    const nilai = terjangkau(
      kartu.map((x) => pecahan(x)),
      memo,
    );
    for (let tg = 1; tg <= 100; tg++)
      if (nilai.has(`${tg}/1`)) hitung[tg] += bobot;
  }
  const total = bobotTotal(daftar);
  return new Map(
    Array.from({ length: 100 }, (_, i) => [
      i + 1,
      persen(hitung[i + 1], total),
    ]),
  );
}

// (4) Operator usage across unique solution expressions.
function analisisOperator(data) {
  const ok = data.filter((t) => t.solvable);
  const pemakaian = new Map();
  const bisaTanpa = new Map();
  const wajib = new Map();
  for (const t of ok) {
    for (const op of OPERATOR) {
      const token = ` ${op} `;
      naikkan(
        pemakaian,
        op,
        t.bobot * jumlah(t.unik.map((s) => s.split(token).length - 1)),
      );
      naikkan(
        t.solusi.some((s) => !s.teks.includes(token)) ? bisaTanpa : wajib,
        op,
        t.bobot,
      );
    }
  }
  return { pemakaian, bisaTanpa, wajib, n: bobotTotal(ok) };
}

// (5) Complexity of the simplest solution of each solvable hand.
function analisisKompleksitas(data) {
  const kurungMin = new Map();
  const dalamMin = new Map();
  for (const t of data.filter((x) => x.solvable)) {
    naikkan(kurungMin, t.kurungMin, t.bobot);
    naikkan(dalamMin, t.kedalamanMin, t.bobot);
  }
  return { kurungMin: urutKunci(kurungMin), dalamMin: urutKunci(dalamMin) };
}

// (6) Solvable percentage by card range and by repeat pattern.
function analisisJangkauan(data, maks) {
  const porsiSolvable = (sub) =>
    persen(bobotTotal(sub.filter((t) => t.solvable)), bobotTotal(sub));
  // Cards are sorted, so kartu[3] is the highest value.
  const perJangkauan = [9, 10, 13]
    .filter((n) => n <= maks)
    .map((n) => [n, porsiSolvable(data.filter((t) => t.kartu[3] <= n))]);
  const total = bobotTotal(data);
  const perPola = NAMA_POLA.map((nama) => {
    const sub = data.filter((t) => t.pola === nama);
    return {
      nama,
      muncul: persen(bobotTotal(sub), total),
      solvable: porsiSolvable(sub),
    };
  });
  return { perJangkauan, perPola };
}

// (7) Solver computational cost per hand type (unweighted).
function analisisKomputasi(data) {
  const ringkas = (sub) => {
    if (!sub.length) return { rata: 0, maks: 0, panggilan: 0 };
    const w = sub.map((t) => t.waktuMs);
    return {
      rata: jumlah(w) / w.length,
      maks: w.reduce((a, b) => Math.max(a, b)),
      panggilan: jumlah(sub.map((t) => t.panggilan)) / sub.length,
    };
  };
  return [
    ["solvable", ringkas(data.filter((t) => t.solvable))],
    ["tidak solvable", ringkas(data.filter((t) => !t.solvable))],
    ["semua", ringkas(data)],
  ];
}

const jalankanAnalisis = (data, daftar, maks) => ({
  kesulitan: analisisKesulitan(data),
  pecahan: analisisPecahan(data, maks),
  target: analisisTarget(daftar),
  operator: analisisOperator(data),
  kompleksitas: analisisKompleksitas(data),
  jangkauan: analisisJangkauan(data, maks),
  komputasi: analisisKomputasi(data),
});

// ================================================================= OUTPUT ===
// Like toFixed, but an exact tie is rounded to even (as in Python), whereas
// toFixed rounds it up.
function angka(x, desimal = 1) {
  const hasil = x.toFixed(desimal);
  const panjang = x.toFixed(100);
  const potong = panjang.indexOf(".") + desimal + (desimal ? 1 : 0);
  const ekor = panjang.slice(potong).replace(".", "");
  if (/^50*$/.test(ekor)) {
    const bawah = panjang.slice(0, potong).replace(/\.$/, "");
    if (Number(bawah.slice(-1)) % 2 === 0) return bawah;
  }
  return hasil;
}

// Keys sorted by value, descending; ties keep key order.
const urutMenurun = (map) =>
  [...map.keys()].sort((a, b) => map.get(b) - map.get(a));

function cetakRingkasan(h, data, target) {
  const total = bobotTotal(data);
  const ok = data.filter((t) => t.solvable);
  const { n } = h.operator;
  console.log(
    `Jenis kombinasi kartu: ${data.length} | solvable untuk ${target}: ${ok.length} jenis; ` +
      `berbobot ${angka(persen(n, total))}%`,
  );

  const { dist, tersulit } = h.kesulitan;
  const rata = n ? jumlah([...dist].map(([k, v]) => k * v)) / n : 0;
  console.log("\n[1] Kesulitan");
  console.log(
    `  kombinasi kartu dengan tepat 1 solusi: ${tersulit.length} jenis, ` +
      `${angka(persen(dist.get(1) || 0, n))}% dari kombinasi solvable`,
  );
  console.log(
    `  rata-rata solusi per kombinasi solvable: ${angka(rata)}; ` +
      `maksimum: ${[...dist.keys()].pop()}`,
  );

  const { pecahan: hanya, rasio } = h.pecahan;
  console.log("\n[2] Hanya lewat pecahan");
  console.log(
    `  ${hanya.length} jenis kombinasi kartu, ` +
      `${angka(persen(bobotTotal(hanya), n))}% dari kombinasi solvable`,
  );
  console.log(
    "  kartu dengan porsi tertinggi: " +
      urutMenurun(rasio)
        .slice(0, 3)
        .map((v) => `${v} (${angka(rasio.get(v))}%)`)
        .join(", "),
  );

  const urut = urutMenurun(h.target);
  const tulisTarget = (daftar) =>
    daftar.map((t) => `${t} (${angka(h.target.get(t))}%)`).join(", ");
  console.log("\n[3] Target 1-100");
  if (h.target.has(target)) {
    console.log(
      `  target ${target}: ${angka(h.target.get(target))}% ` +
        `(peringkat ${urut.indexOf(target) + 1} dari ${h.target.size})`,
    );
  }
  console.log(`  tertinggi: ${tulisTarget(urut.slice(0, 5))}`);
  console.log(`  terendah : ${tulisTarget(urut.slice(-5))}`);

  const { pemakaian, bisaTanpa, wajib } = h.operator;
  const jumlahPakai = jumlah([...pemakaian.values()]);
  const kolom = (x) => angka(x).padStart(5);
  console.log(
    "\n[4] Operator (porsi pemakaian | bisa tanpa | wajib, dari kombinasi solvable)",
  );
  for (const op of OPERATOR) {
    console.log(
      `  ${op}: ${kolom(persen(pemakaian.get(op) || 0, jumlahPakai))}% | ` +
        `${kolom(persen(bisaTanpa.get(op) || 0, n))}% | ${kolom(persen(wajib.get(op) || 0, n))}%`,
    );
  }

  const tulisMap = (m) =>
    `{${[...m].map(([k, v]) => `${k}: '${angka(persen(v, n))}%'`).join(", ")}}`;
  console.log(
    "\n[5] Kompleksitas (solusi paling sederhana, % kombinasi solvable)",
  );
  console.log(`  pasang kurung minimum: ${tulisMap(h.kompleksitas.kurungMin)}`);
  console.log(`  kedalaman minimum    : ${tulisMap(h.kompleksitas.dalamMin)}`);

  const { perJangkauan, perPola } = h.jangkauan;
  console.log("\n[6] Jangkauan & kartu kembar");
  console.log(
    "  jangkauan: " +
      perJangkauan.map(([m, v]) => `1-${m}: ${angka(v)}%`).join(", "),
  );
  console.log(
    "  pola     : " +
      perPola
        .map(
          (p) =>
            `${p.nama}: ${angka(p.solvable)}% solvable ` +
            `(muncul ${angka(p.muncul, 2)}%)`,
        )
        .join(", "),
  );

  console.log("\n[7] Komputasi (per jenis kombinasi kartu, tanpa bobot)");
  for (const [nama, v] of h.komputasi) {
    console.log(
      `  ${nama.padEnd(15)} rata-rata ${angka(v.rata, 2)} ms, maks ${angka(v.maks, 2)} ms, ` +
        `panggilan rata-rata ${angka(v.panggilan, 0)}`,
    );
  }
}

function simpanCsv(data, berkas) {
  const baris = [
    "tangan,bobot,jumlah_solusi,hanya_pecahan,kurung_min,kedalaman_min,waktu_ms,panggilan",
  ];
  for (const t of data) {
    baris.push(
      [
        t.kartu.join(" "),
        t.bobot,
        t.unik.length,
        Number(t.hanyaPecahan),
        t.kurungMin ?? "",
        t.kedalamanMin ?? "",
        angka(t.waktuMs, 3),
        t.panggilan,
      ].join(","),
    );
  }
  fs.writeFileSync(berkas, baris.join("\r\n") + "\r\n");
}

// ============================================================ SVG CHARTS ====
const BIRU = "#2a78d6";
const MERAH = "#e34948";

const teksSvg = (x, y, isi, atribut = "") =>
  `<text x="${angka(x)}" y="${angka(y)}" ${atribut}>${isi}</text>\n`;
const garisSvg = (x1, y1, x2, y2, warna) =>
  `<line x1="${angka(x1)}" y1="${angka(y1)}" x2="${angka(x2)}" y2="${angka(y2)}" stroke="${warna}"/>\n`;

// A "round" Y-axis step (1, 2, 2.5, 5 x 10^k), giving about 5 gridlines.
function langkahBagus(maks) {
  const kasar = maks / 5;
  const pangkat = 10 ** Math.floor(Math.log10(kasar));
  const f = [1, 2, 2.5, 5].find((x) => kasar <= x * pangkat) ?? 10;
  return f * pangkat;
}

// panel: {judul (title), labelX, labelY, label[], nilai[], garis (line), sorot (highlight index), namaSorot (highlight name)}
function gambarPanel(p, x0, lebar, tinggi) {
  const {
    judul,
    labelX = "",
    labelY = "",
    label,
    nilai,
    garis = false,
    sorot = -1,
    namaSorot = "",
  } = p;
  // Long labels on many bars are tilted so they do not overlap.
  const miring = label.length > 3 && label.some((s) => s.length > 8);
  const kiri = x0 + 62;
  const kanan = x0 + lebar - 14;
  const atas = 40;
  const bawah = tinggi - (miring ? 78 : 52);
  const n = nilai.length;

  const maks = Math.max(0, ...nilai) || 1;
  const langkah = langkahBagus(maks * 1.05);
  let puncak = Math.ceil((maks * 1.05) / langkah) * langkah;
  // Percentage charts never need to exceed 100.
  if (labelY.includes("%") && maks <= 100 && puncak > 100) puncak = 100;
  const desimal =
    Math.abs(langkah - Math.round(langkah)) < 1e-9
      ? 0
      : Math.max(1, Math.ceil(-Math.log10(langkah)) + 1);
  const posY = (v) => bawah - (v / puncak) * (bawah - atas);

  let s = teksSvg(
    (kiri + kanan) / 2,
    22,
    judul,
    'text-anchor="middle" font-size="13" font-weight="bold"',
  );
  for (let i = 0; i <= Math.round(puncak / langkah); i++) {
    const y = posY(i * langkah);
    s += garisSvg(kiri, y, kanan, y, "#e4e4e0");
    s += teksSvg(
      kiri - 6,
      y + 4,
      angka(i * langkah, desimal),
      'text-anchor="end"',
    );
  }

  const slot = n ? (kanan - kiri) / n : 0;
  const posX = (i) => kiri + (i + 0.5) * slot;
  // If labels are too crowded, show only every `lompat`-th label.
  let lompat = 1;
  if (garis) lompat = 10;
  else if (slot > 0 && slot < 24) lompat = Math.ceil(24 / slot);
  const titikXY = (i) =>
    `cx="${angka(posX(i), 2)}" cy="${angka(posY(nilai[i]), 2)}"`;

  nilai.forEach((v, i) => {
    const x = posX(i);
    const y = posY(v);
    if (!garis) {
      s +=
        `<rect x="${angka(x - slot * 0.4, 2)}" y="${angka(y, 2)}" width="${angka(slot * 0.8, 2)}" ` +
        `height="${angka(bawah - y, 2)}" fill="${BIRU}"><title>${label[i]}: ${angka(v)}</title></rect>\n`;
    }
    // Line chart: labels at 1, 10, 20, ...; bar chart: every `lompat`-th.
    if (garis ? i === 0 || (i + 1) % lompat === 0 : i % lompat === 0) {
      s += teksSvg(
        x,
        bawah + 16,
        label[i],
        miring
          ? `text-anchor="end" transform="rotate(-25 ${angka(x)} ${angka(bawah + 16)})"`
          : 'text-anchor="middle"',
      );
    }
  });
  if (garis) {
    const titik = nilai
      .map((v, i) => `${angka(posX(i), 2)},${angka(posY(v), 2)} `)
      .join("");
    s += `<polyline points="${titik}" fill="none" stroke="${BIRU}" stroke-width="2"/>\n`;
    // Transparent circles so each point shows its value on hover.
    nilai.forEach((v, i) => {
      s += `<circle ${titikXY(i)} r="4" fill="transparent"><title>${label[i]}: ${angka(v)}</title></circle>\n`;
    });
  }
  if (sorot >= 0 && sorot < n) {
    s +=
      `<circle ${titikXY(sorot)} r="5" fill="${MERAH}"><title>${namaSorot}: ` +
      `${angka(nilai[sorot])}</title></circle>\n`;
    s += `<circle cx="${angka(kanan - 40)}" cy="${angka(atas + 10)}" r="5" fill="${MERAH}"/>\n`;
    s += teksSvg(kanan - 30, atas + 14, namaSorot);
  }
  s += garisSvg(kiri, bawah, kanan, bawah, "#555555");

  if (labelX)
    s += teksSvg(
      (kiri + kanan) / 2,
      tinggi - 12,
      labelX,
      'text-anchor="middle"',
    );
  if (labelY) {
    const x = x0 + 16;
    const y = (atas + bawah) / 2;
    s += teksSvg(
      x,
      y,
      labelY,
      `text-anchor="middle" transform="rotate(-90 ${angka(x)} ${angka(y)})"`,
    );
  }
  return s;
}

// One SVG file holding one or more panels side by side.
function simpanSvg(berkas, panel, lebar) {
  const tinggi = 400;
  const w = lebar / panel.length;
  fs.writeFileSync(
    berkas,
    '<?xml version="1.0" encoding="UTF-8"?>\n' +
      `<svg xmlns="http://www.w3.org/2000/svg" width="${lebar}" height="${tinggi}" ` +
      `viewBox="0 0 ${lebar} ${tinggi}" font-family="sans-serif" font-size="11" fill="#222222">\n` +
      '<rect width="100%" height="100%" fill="#ffffff"/>\n' +
      panel.map((p, i) => gambarPanel(p, i * w, w, tinggi)).join("") +
      "</svg>\n",
  );
}

// Build a panel from [label, value] pairs.
const buatPanel = (judul, labelX, labelY, pasangan) => ({
  judul,
  labelX,
  labelY,
  label: pasangan.map(([k]) => String(k)),
  nilai: pasangan.map(([, v]) => v),
});

function buatGrafik(h, data, folder, target) {
  const di = (nama) => path.join(folder, nama);
  const total = bobotTotal(data);
  const { pemakaian, wajib, n } = h.operator;
  const kePersen = (map, pembagi) =>
    [...map].map(([k, v]) => [k, persen(v, pembagi)]);

  // Fill empty solution counts with zero so the X axis stays numeric.
  const { dist } = h.kesulitan;
  const kunci = [...dist.keys()];
  const distPenuh = [];
  for (let i = kunci[0]; i <= kunci[kunci.length - 1]; i++)
    distPenuh.push([i, persen(dist.get(i) || 0, total)]);
  simpanSvg(
    di("1_kesulitan.svg"),
    [
      buatPanel(
        "1. Jumlah solusi unik per kombinasi kartu",
        "Jumlah solusi",
        "% kombinasi",
        distPenuh,
      ),
    ],
    800,
  );

  simpanSvg(
    di("2_pecahan.svg"),
    [
      buatPanel(
        "2. % kombinasi solvable yang hanya lewat pecahan, per kartu",
        "Nilai kartu",
        "%",
        [...h.pecahan.rasio],
      ),
    ],
    800,
  );

  simpanSvg(
    di("3_target.svg"),
    [
      {
        ...buatPanel("3. % kombinasi solvable menurut target", "Target", "%", [
          ...h.target,
        ]),
        garis: true,
        sorot: target >= 1 && target <= 100 ? target - 1 : -1,
        namaSorot: String(target),
      },
    ],
    900,
  );

  const jumlahPakai = jumlah([...pemakaian.values()]);
  simpanSvg(
    di("4_operator.svg"),
    [
      buatPanel(
        "4a. Porsi pemakaian operator",
        "",
        "%",
        OPERATOR.map((o) => [o, persen(pemakaian.get(o) || 0, jumlahPakai)]),
      ),
      buatPanel(
        "4b. % kombinasi yang WAJIB memakainya",
        "",
        "%",
        OPERATOR.map((o) => [o, persen(wajib.get(o) || 0, n)]),
      ),
    ],
    900,
  );

  simpanSvg(
    di("5_kompleksitas.svg"),
    [
      buatPanel(
        "5a. Pasang kurung minimum",
        "Pasang kurung",
        "% kombinasi solvable",
        kePersen(h.kompleksitas.kurungMin, n),
      ),
      buatPanel(
        "5b. Kedalaman pohon minimum",
        "Kedalaman",
        "% kombinasi solvable",
        kePersen(h.kompleksitas.dalamMin, n),
      ),
    ],
    900,
  );

  const { perJangkauan, perPola } = h.jangkauan;
  simpanSvg(
    di("6_jangkauan.svg"),
    [
      buatPanel(
        "6a. % solvable menurut jangkauan kartu",
        "",
        "%",
        perJangkauan.map(([m, v]) => [`1-${m}`, v]),
      ),
      buatPanel(
        "6b. % solvable menurut pola kartu kembar",
        "",
        "%",
        perPola.map((p) => [p.nama, p.solvable]),
      ),
    ],
    1000,
  );

  const k = h.komputasi.slice(0, 2);
  simpanSvg(
    di("7_komputasi.svg"),
    [
      buatPanel(
        "7a. Waktu rata-rata per kombinasi kartu",
        "",
        "ms",
        k.map(([nama, v]) => [nama, v.rata]),
      ),
      buatPanel(
        "7b. Panggilan rekursi rata-rata",
        "",
        "Panggilan",
        k.map(([nama, v]) => [nama, v.panggilan]),
      ),
    ],
    800,
  );
}

// =================================================================== MAIN ===
const BANTUAN = `Analisis permainan 24
  --maks N          nilai kartu tertinggi, 1..100 (default 13)
  --target N        target utama (default 24)
  --bobot MODE      dek | seragam (default dek)
  --folder NAMA     folder keluaran (default hasil/hasil_js)
  --jobs N          jumlah worker thread (default 1)
  --tanpa-grafik    lewati pembuatan grafik`;

function bacaArgumen(argv) {
  const a = {
    maks: "13",
    target: "24",
    jobs: "1",
    bobot: "dek",
    folder: "hasil/hasil_js",
    grafik: true,
  };
  for (let i = 0; i < argv.length; i++) {
    const opsi = argv[i];
    if (opsi === "-h" || opsi === "--help") return null;
    if (opsi === "--tanpa-grafik") {
      a.grafik = false;
      continue;
    }
    if (!["--maks", "--target", "--bobot", "--folder", "--jobs"].includes(opsi))
      throw new Error(`opsi tidak dikenal: ${opsi}`);
    if (++i >= argv.length) throw new Error(`${opsi} butuh nilai`);
    a[opsi.slice(2)] = argv[i];
  }
  for (const k of ["maks", "target", "jobs"]) {
    if (!/^-?\d+$/.test(a[k]))
      throw new Error(`nilai --${k} harus bilangan bulat: ${a[k]}`);
    a[k] = Number(a[k]);
  }
  if (a.maks < 1 || a.maks > 100) throw new Error("--maks harus 1..100");
  if (a.jobs < 1) throw new Error("--jobs minimal 1");
  if (!["dek", "seragam"].includes(a.bobot))
    throw new Error("--bobot harus dek atau seragam");
  return a;
}

async function main() {
  const a = bacaArgumen(process.argv.slice(2));
  if (a === null) {
    console.log(BANTUAN);
    return;
  }
  fs.mkdirSync(a.folder, { recursive: true });
  const daftar = semuaTangan(a.maks, a.bobot);
  const data = await kumpulkanData(daftar, a.target, a.jobs);
  const hasil = jalankanAnalisis(data, daftar, a.maks);

  // Capture the summary so it can also be saved to a file.
  const baris = [];
  const asli = console.log;
  console.log = (s) => baris.push(s);
  console.log(`Pembobotan: ${a.bobot} | kartu 1-${a.maks}`);
  cetakRingkasan(hasil, data, a.target);
  console.log = asli;
  const ringkasan = baris.join("\n") + "\n";
  process.stdout.write(ringkasan);
  fs.writeFileSync(path.join(a.folder, "ringkasan_js.txt"), ringkasan);
  simpanCsv(data, path.join(a.folder, "tangan.csv"));
  if (a.grafik) buatGrafik(hasil, data, a.folder, a.target);
  console.log(`\nHasil disimpan di folder '${a.folder}'.`);
}

if (isMainThread) {
  main().catch((e) => {
    console.error(`Galat: ${e.message}`);
    process.exitCode = 1;
  });
} else {
  jalankanPekerja(workerData);
}
