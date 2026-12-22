# Solver permainan 24 dengan operator yang diperluas. Hanya memakai base R.
#
# Operator biner : tambah, kurang, kali, bagi, pangkat, modulo, fpb, kpk, xor,
#                  dan (bitwise AND), atau (bitwise OR), gabung (penyambungan angka)
# Operator unary : faktorial, akar (akar kuadrat), floor, ceil
# Kelompok siap pakai: DASAR (empat operasi biasa) dan SEMUA (semuanya).
#
# Aturan dan batasan:
#   - Nilai disimpan sebagai pecahan p/q, sehingga pembagian eksak.
#     Hasil dengan p atau q di atas 2^53 dibuang (batas presisi R).
#   - pangkat: eksponen bulat, |eksponen| <= MAKS_EKSPONEN; a^1 dan 1^b dilewati.
#   - modulo, fpb, kpk, xor, dan, atau: operand bulat >= 0
#     (fpb dan kpk >= 1, modulo dengan pembagi > 0).
#   - faktorial: bilangan bulat 3..MAKS_FAKTORIAL.
#   - akar: hanya jika hasilnya rasional; 0 dan 1 dilewati.
#   - floor dan ceil: hanya untuk nilai non-bulat.
#   - gabung: hanya untuk kartu asli atau hasil gabungan kartu.
#   - Operator unary tidak ditumpuk.
#   - Nilai antara dengan |nilai| > BATAS_NILAI dibuang.
#
# Pemakaian:
#   Rscript solve24.R                            # mode interaktif, semua operator
#   Rscript solve24.R 8 8 3 3 --operator dasar
#   Rscript solve24.R 1 1 1 4 --operator tambah kurang kali bagi faktorial
#   Rscript solve24.R A Q K 8 --tampil 50 --maks-solusi 0
# Opsi: --target N, --operator ..., --tampil N, --maks-solusi N

# Urutan teks memakai locale C, sama dengan order(method = "radix").
invisible(Sys.setlocale("LC_COLLATE", "C"))

BINER <- c("tambah", "kurang", "kali", "bagi", "pangkat", "modulo",
           "fpb", "kpk", "xor", "dan", "atau", "gabung")
UNARY <- c("faktorial", "akar", "floor", "ceil")
DASAR <- c("tambah", "kurang", "kali", "bagi")
SEMUA <- c(BINER, UNARY)

SIMBOL <- c(tambah = "+", kurang = "-", kali = "*", bagi = "/", pangkat = "^",
            modulo = "%", xor = "xor", dan = "&", atau = "|")
KOMUTATIF_ASOSIATIF <- c("tambah", "kali", "fpb", "kpk", "xor", "dan", "atau")
ATOMIK <- c("", "gabung", "faktorial", "akar", "floor", "ceil", "fpb", "kpk")
PETA <- c(A = 1, J = 11, Q = 12, K = 13)

BATAS_NILAI <- 1e7
MAKS_EKSPONEN <- 10
MAKS_FAKTORIAL <- 10

fpb <- function(a, b) {
  while (b != 0) {
    t <- a %% b
    a <- b
    b <- t
  }
  abs(a)
}

# ------------------------------------------------------------ operasi nilai ---
#' Sederhanakan pecahan.
#'
#' @param p,q Pembilang dan penyebut.
#' @return Vektor c(p, q) dengan q > 0, atau NULL jika tidak valid atau terlalu besar.
pecahan <- function(p, q = 1) {
  if (q == 0) return(NULL)
  if (q < 0) {
    p <- -p
    q <- -q
  }
  if (abs(p) > 2^53 || q > 2^53) return(NULL)
  g <- fpb(p, q)
  c(p / g, q / g)
}

#' Hitung a^b sesuai batasan.
#'
#' @param a,b Pecahan c(p, q).
#' @return Pecahan, atau NULL jika tidak diizinkan.
hitung_pangkat <- function(a, b) {
  if (b[2] != 1 || a[1] == a[2]) return(NULL)
  e <- b[1]
  if (abs(e) > MAKS_EKSPONEN || e == 1 || (a[1] == 0 && e <= 0)) return(NULL)
  if (a[1] != 0 && e * log10(abs(a[1] / a[2])) > log10(BATAS_NILAI)) return(NULL)
  if (e >= 0) pecahan(a[1]^e, a[2]^e) else pecahan(a[2]^-e, a[1]^-e)
}

#' Hitung `a op b`.
#'
#' @param op Nama operator biner.
#' @param a,b Pecahan c(p, q).
#' @return Pecahan, atau NULL jika tidak valid.
hitung_biner <- function(op, a, b) {
  if (op == "tambah") return(pecahan(a[1] * b[2] + b[1] * a[2], a[2] * b[2]))
  if (op == "kurang") return(pecahan(a[1] * b[2] - b[1] * a[2], a[2] * b[2]))
  if (op == "kali") return(pecahan(a[1] * b[1], a[2] * b[2]))
  if (op == "bagi") return(pecahan(a[1] * b[2], a[2] * b[1]))
  if (op == "pangkat") return(hitung_pangkat(a, b))
  if (a[2] != 1 || b[2] != 1 || a[1] < 0 || b[1] < 0) return(NULL)
  i <- a[1]
  j <- b[1]
  if (op == "modulo") return(if (j > 0) c(i %% j, 1) else NULL)
  if (op == "fpb" || op == "kpk") {
    if (i == 0 || j == 0) return(NULL)
    g <- fpb(i, j)
    return(pecahan(if (op == "fpb") g else i / g * j))
  }
  if (max(i, j) > .Machine$integer.max) return(NULL)
  f <- switch(op, xor = bitwXor, dan = bitwAnd, atau = bitwOr)
  c(f(i, j), 1)
}

#' Hitung operator unary.
#'
#' @param op Nama operator unary.
#' @param a Pecahan c(p, q).
#' @return Pecahan, atau NULL jika tidak valid atau sepele.
hitung_unary <- function(op, a) {
  p <- a[1]
  q <- a[2]
  if (op == "faktorial") {
    if (q == 1 && p >= 3 && p <= MAKS_FAKTORIAL) return(c(prod(seq_len(p)), 1))
  } else if (op == "akar") {
    if (p > 0 && p != q) {
      rp <- round(sqrt(p))
      rq <- round(sqrt(q))
      if (rp * rp == p && rq * rq == q) return(c(rp, rq))
    }
  } else if (q != 1) {
    return(c(p %/% q + (op == "ceil"), 1))
  }
  NULL
}

# ---------------------------------------------------------------- node ---------
#' Buat node ekspresi.
#'
#' @param v Nilai pecahan c(p, q).
#' @param op Operator, atau "" untuk kartu asli.
#' @param operand List node anak.
#' @param teks Teks ekspresi.
node <- function(v, op, operand, teks) list(v = v, op = op, operand = operand, teks = teks)

#' Teks node, diberi kurung jika bukan bentuk atomik atau berupa angka negatif.
kurung <- function(n) {
  if (n$op %in% ATOMIK && !startsWith(n$teks, "-")) n$teks else paste0("(", n$teks, ")")
}

#' Urutkan list node menurut teksnya.
urut_node <- function(x) {
  if (length(x) == 2) {
    if (x[[1]]$teks > x[[2]]$teks) return(x[2:1])
    return(x)
  }
  x[order(vapply(x, `[[`, "", "teks"), method = "radix")]
}

#' Gabungkan dua node dengan operator biner.
#'
#' Operator komutatif sekaligus asosiatif diratakan dan diurutkan agar ekspresi
#' setara memiliki teks yang sama.
#'
#' @param op Nama operator.
#' @param x,y Node.
#' @return Node baru, atau NULL jika tidak valid.
gabung <- function(op, x, y) {
  if (op == "gabung") {
    if (!(x$op %in% c("", "gabung")) || !(y$op %in% c("", "gabung")) ||
        startsWith(y$teks, "-")) return(NULL)
    teks <- paste0(x$teks, y$teks)
    nilai <- as.numeric(teks)
    if (nilai > BATAS_NILAI) return(NULL)
    return(node(c(nilai, 1), "gabung", list(x, y), teks))
  }
  v <- hitung_biner(op, x$v, y$v)
  if (is.null(v) || abs(v[1] / v[2]) > BATAS_NILAI) return(NULL)
  if (op %in% KOMUTATIF_ASOSIATIF) {
    anak <- urut_node(c(if (x$op == op) x$operand else list(x),
                        if (y$op == op) y$operand else list(y)))
    if (op == "fpb" || op == "kpk") {
      teks <- paste0(op, "(", paste(vapply(anak, `[[`, "", "teks"), collapse = ", "), ")")
    } else {
      teks <- paste(vapply(anak, kurung, ""), collapse = paste0(" ", SIMBOL[[op]], " "))
    }
  } else {
    anak <- list(x, y)
    teks <- paste(kurung(x), SIMBOL[[op]], kurung(y))
  }
  node(v, op, anak, teks)
}

#' Node beserta variannya setelah dikenai satu operator unary.
#'
#' @param n Node.
#' @param unary Vektor operator unary yang diizinkan.
#' @return List node. Hasil unary tidak ditumpuk.
varian <- function(n, unary) {
  hasil <- list(n)
  if (n$op %in% UNARY) return(hasil)
  for (op in unary) {
    v <- hitung_unary(op, n$v)
    if (!is.null(v) && abs(v[1] / v[2]) <= BATAS_NILAI) {
      teks <- if (op == "faktorial") {
        paste0(kurung(n), "!")
      } else {
        paste0(if (op == "akar") "sqrt" else op, "(", n$teks, ")")
      }
      hasil[[length(hasil) + 1]] <- node(v, op, list(n), teks)
    }
  }
  hasil
}

# ------------------------------------------------------------- bentuk unik ---
# Dua ekspresi dihitung satu solusi jika bentuk kanoniknya sama: rantai +/- dan
# rantai */ diratakan, /1 sama dengan *1, -0 sama dengan +0, dan pasangan tanda
# negatif disamakan, mis. (a-b)*(c-d) = (b-a)*(d-c).
# Bagian disimpan sebagai list(s = arah atau pangkat (1 / -1), t = bentuk).

rangkai <- function(jenis, p, q, bagian, simbol, neg = FALSE) {
  s <- vapply(bagian, `[[`, 0, "s")
  k <- vapply(bagian, function(x) x$t$kunci, "")
  urut <- order(-s, k, method = "radix")
  kunci <- paste0(jenis, "(", paste0(simbol[1 + (s[urut] < 0)], k[urut], collapse = ""), ")")
  list(jenis = jenis, p = p, q = q, kunci = kunci, bagian = bagian[urut], neg = neg)
}

rangkai_jumlah <- function(p, q, bagian) {
  bagian <- lapply(bagian, function(x) {
    if (x$t$p == 0) x$s <- 1
    x
  })
  rangkai("S", p, q, bagian, c("+", "-"))
}

balik_arah <- function(bagian, tanda) lapply(bagian, function(x) list(s = tanda * x$s, t = x$t))

# Suku-suku yang disumbangkan `b` ke sebuah rantai +/-.
suku <- function(b, tanda) {
  if (b$jenis == "S") return(balik_arah(b$bagian, tanda))
  if (b$neg) {
    b$p <- -b$p
    b$neg <- FALSE
    tanda <- -tanda
  }
  list(list(s = tanda, t = b))
}

# Faktor yang disumbangkan `b` ke sebuah rantai */, beserta status tanda terbalik.
faktor <- function(b, pangkat) {
  if (b$jenis == "P") return(list(bagian = balik_arah(b$bagian, pangkat), neg = b$neg))
  if (b$jenis == "S" && b$p <= 0) {
    balik <- rangkai_jumlah(-b$p, b$q, balik_arah(b$bagian, -1))
    lebih_kecil <- balik$kunci != b$kunci &&
      sort(c(balik$kunci, b$kunci), method = "radix")[1] == balik$kunci
    if (b$p < 0 || lebih_kecil) {
      return(list(bagian = list(list(s = pangkat, t = balik)), neg = TRUE))
    }
  }
  list(bagian = list(list(s = pangkat, t = b)), neg = FALSE)
}

kunci_unik <- function(b) paste0(if (b$neg) "-" else "", b$kunci)

# Bentuk kanonik dari node ekspresi, disimpan menurut teksnya.
CACHE_BENTUK <- new.env()
bentuk <- function(n) {
  h <- CACHE_BENTUK[[n$teks]]
  if (is.null(h)) {
    h <- bentuk_baru(n)
    assign(n$teks, h, envir = CACHE_BENTUK)
  }
  h
}

bentuk_baru <- function(n) {
  daun <- function(kunci) list(jenis = "a", p = n$v[1], q = n$v[2], kunci = kunci, bagian = list(), neg = FALSE)
  if (n$op %in% c("tambah", "kurang")) {
    bagian <- list()
    for (i in seq_along(n$operand)) {
      tanda <- if (n$op == "kurang" && i > 1) -1 else 1
      bagian <- c(bagian, suku(bentuk(n$operand[[i]]), tanda))
    }
    return(rangkai_jumlah(n$v[1], n$v[2], bagian))
  }
  if (n$op %in% c("kali", "bagi")) {
    bagian <- list()
    neg <- FALSE
    for (i in seq_along(n$operand)) {
      f <- faktor(bentuk(n$operand[[i]]), if (n$op == "bagi" && i > 1) -1 else 1)
      bagian <- c(bagian, f$bagian)
      neg <- xor(neg, f$neg)
    }
    bagian <- lapply(bagian, function(x) {
      if (x$t$p == x$t$q) x$s <- 1
      x
    })
    return(rangkai("P", n$v[1], n$v[2], bagian, c("*", "/"), neg && n$v[1] != 0))
  }
  p <- n$v[1]
  q <- n$v[2]
  if (n$op %in% c("", "gabung")) return(daun(n$teks))
  args <- vapply(n$operand, function(t) kunci_unik(bentuk(t)), "")
  if (n$op %in% KOMUTATIF_ASOSIATIF) args <- sort(args, method = "radix")
  daun(paste0(n$op, "(", paste(args, collapse = ","), ")"))
}

# Simpan teks terpendek untuk tiap bentuk kanonik; TRUE jika bentuknya baru.
simpan <- function(hasil, n) {
  k <- kunci_unik(bentuk(n))
  lama <- hasil[[k]]
  if (is.null(lama) || nchar(n$teks) < nchar(lama) ||
      (nchar(n$teks) == nchar(lama) && sort(c(n$teks, lama), method = "radix")[1] == n$teks)) {
    assign(k, n$teks, envir = hasil)
  }
  is.null(lama)
}

# --------------------------------------------------------------- pencarian ----
#' Cari ekspresi unik dari kartu yang bernilai target.
#'
#' @param kartu Vektor 4 bilangan bulat.
#' @param target Nilai yang dicari.
#' @param operator Operator yang diizinkan (lihat DASAR, SEMUA).
#' @param maks_solusi Batas solusi; 0 berarti cari semuanya.
#' @return Vektor karakter, diurutkan dari yang terpendek.
solve24 <- function(kartu, target = 24, operator = SEMUA, maks_solusi = 0) {
  biner <- BINER[BINER %in% operator]
  unary <- UNARY[UNARY %in% operator]
  hasil <- new.env() # bentuk kanonik -> teks terpendek
  dilihat <- new.env()
  jumlah <- 0

  # Saringan penggabungan terakhir: nilai bulat yang bisa menjadi target lewat unary.
  asal <- numeric(0)
  if ("faktorial" %in% unary) asal <- which(cumprod(seq_len(MAKS_FAKTORIAL)) == target)
  asal <- asal[asal >= 3]
  if ("akar" %in% unary && target > 1) asal <- c(asal, target^2)
  ada_floor <- "floor" %in% unary
  ada_ceil <- "ceil" %in% unary

  # Penggabungan terakhir: apakah `x op y` (atau varian unary-nya) bisa bernilai target?
  layak <- function(op, x, y) {
    if (op == "gabung") return(TRUE)
    v <- hitung_biner(op, x$v, y$v)
    if (is.null(v)) return(FALSE)
    p <- v[1]
    q <- v[2]
    if (q == 1) return(p == target || any(p == asal))
    (ada_floor && p %/% q == target) || (ada_ceil && p %/% q + 1 == target)
  }

  rek <- function(items) {
    n <- length(items)
    if (n == 1) {
      it <- items[[1]]
      if (it$v[1] == target * it$v[2] && !exists(it$teks, envir = dilihat, inherits = FALSE)) {
        assign(it$teks, TRUE, envir = dilihat)
        if (simpan(hasil, it)) jumlah <<- jumlah + 1
        if (maks_solusi > 0 && jumlah >= maks_solusi) {
          stop(structure(class = c("cukup", "condition"), list(message = "", call = NULL)))
        }
      }
      return(invisible())
    }
    for (i in seq_len(n - 1)) {
      for (j in (i + 1):n) {
        sisa <- items[-c(i, j)]
        for (op in biner) {
          for (balik in c(FALSE, TRUE)) {
            if (balik && op %in% KOMUTATIF_ASOSIATIF) next
            x <- items[[if (balik) j else i]]
            y <- items[[if (balik) i else j]]
            if (length(sisa) == 0 && !layak(op, x, y)) next
            baru <- gabung(op, x, y)
            if (!is.null(baru)) {
              for (v in varian(baru, unary)) rek(c(sisa, list(v)))
            }
          }
        }
      }
    }
  }

  pilihan <- lapply(kartu, function(k) varian(node(c(k, 1), "", list(), as.character(k)), unary))
  grid <- as.matrix(rev(expand.grid(rev(lapply(pilihan, seq_along)))))
  awal <- lapply(seq_len(nrow(grid)), function(r) {
    urut_node(Map(function(p, i) p[[i]], pilihan, grid[r, ]))
  })
  kunci <- vapply(awal, function(a) paste(vapply(a, `[[`, "", "teks"), collapse = ";"), "")
  tryCatch(for (items in awal[!duplicated(kunci)]) rek(items), cukup = function(e) NULL)

  s <- unname(vapply(ls(hasil, sorted = FALSE), function(k) hasil[[k]], ""))
  s[order(nchar(s), s, method = "radix")]
}

# --------------------------------------------------------------------- CLI ----
#' Ubah teks (angka atau A, J, Q, K) menjadi 4 bilangan bulat.
#'
#' @return Vektor numerik, atau NULL jika tidak valid.
baca_kartu <- function(teks) {
  if (length(teks) != 4 ||
      !all(toupper(teks) %in% names(PETA) | grepl("^[+-]?[0-9]+$", teks))) return(NULL)
  unname(vapply(teks, function(x) {
    if (toupper(x) %in% names(PETA)) PETA[[toupper(x)]] else as.numeric(x)
  }, 0))
}

#' Validasi satu set kartu, cari solusinya, lalu cetak hasilnya.
#'
#' @param teks Vektor teks kartu.
#' @param a List opsi.
proses <- function(teks, a) {
  kartu <- baca_kartu(teks)
  if (is.null(kartu)) {
    cat("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).\n")
    return(invisible())
  }
  solusi <- solve24(kartu, a$target, a$operator, a$maks_solusi)
  n <- length(solusi)
  if (n == 0) {
    cat("Tidak ada solusi.\n")
    return(invisible())
  }
  batas <- if (a$maks_solusi > 0 && n >= a$maks_solusi) " (pencarian dihentikan di batas)" else ""
  cat(sprintf("Ditemukan %d solusi unik%s; terpendek lebih dulu:\n", n, batas))
  cat(sprintf("  %s = %d\n", head(solusi, a$tampil), a$target), sep = "")
  if (n > a$tampil) cat(sprintf("  ... dan %d lainnya\n", n - a$tampil))
}

# Koneksi stdin dibuka sekali agar baris berikutnya tidak hilang.
STDIN <- file("stdin")
if (!interactive()) open(STDIN)

#' Baca satu baris input, baik di RStudio maupun lewat Rscript.
#'
#' @param pesan Teks prompt.
#' @return String, atau NULL jika input berakhir.
tanya <- function(pesan) {
  if (interactive()) return(readline(pesan))
  cat(pesan)
  x <- readLines(STDIN, n = 1)
  if (length(x) == 0) NULL else x
}

#' Baca argumen terminal, lalu jalankan sekali atau masuk mode interaktif.
main <- function() {
  argumen <- commandArgs(trailingOnly = TRUE)
  a <- list(target = 24, operator = character(0), tampil = 20, maks_solusi = 1000)
  kartu <- character(0)
  mode <- ""
  for (x in argumen) {
    if (startsWith(x, "--")) {
      mode <- sub("-", "_", substring(x, 3))
      if (!(mode %in% names(a))) stop("Opsi tidak dikenal: ", x)
    } else if (mode == "") {
      kartu <- c(kartu, x)
    } else if (mode == "operator") {
      a$operator <- c(a$operator, x)
    } else {
      a[[mode]] <- if (grepl("^[+-]?[0-9]+$", x)) as.integer(x) else NA
      mode <- ""
    }
  }
  if (anyNA(c(a$target, a$tampil, a$maks_solusi)) || a$tampil < 0 || a$maks_solusi < 0) {
    stop("--target harus bulat; --tampil dan --maks-solusi harus >= 0")
  }
  if (length(a$operator) == 0 || identical(a$operator, "semua")) a$operator <- SEMUA
  if (identical(a$operator, "dasar")) a$operator <- DASAR
  asing <- setdiff(a$operator, SEMUA)
  if (length(asing) > 0) {
    cat("Operator tidak dikenal:", paste(asing, collapse = ", "), "\n")
    return(invisible())
  }
  if (length(kartu) > 0) return(invisible(proses(kartu, a)))

  repeat {
    baris <- tanya("Masukkan 4 angka (spasi): ")
    if (is.null(baris)) break
    proses(strsplit(trimws(baris), "[[:space:]]+")[[1]], a)
    lagi <- tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ")
    if (is.null(lagi) || startsWith(tolower(lagi), "q")) break
    cat("\n")
  }
}

Rprof("solve24.prof")
main()
Rprof(NULL)