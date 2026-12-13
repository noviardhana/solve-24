const fs = require('fs');
const path = require('path');
const sharp = require('sharp');

const DASAR = path.join(__dirname, 'analisis', 'hasil');

// Tanpa argumen: semua folder di dalam analisis/hasil/. Dengan argumen: folder itu saja.
function daftarFolder() {
    if (process.argv[2]) return [process.argv[2]];
    const sub = fs.readdirSync(DASAR, { withFileTypes: true })
        .filter((d) => d.isDirectory())
        .map((d) => path.join(DASAR, d.name));
    return [DASAR, ...sub];
}

(async () => {
    for (const folder of daftarFolder()) {
        for (const nama of fs.readdirSync(folder).filter((f) => f.endsWith('.svg'))) {
            const keluaran = path.join(folder, nama.replace(/\.svg$/, '.png'));
            await sharp(path.join(folder, nama), { density: 144 }) // 144 = 2x ukuran asli
                .png()
                .toFile(keluaran);
            console.log(keluaran);
        }
    }
})().catch((e) => {
    console.error(e.message);
    process.exitCode = 1;
});