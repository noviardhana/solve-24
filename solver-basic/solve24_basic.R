# Solver permainan 24 (operator dasar). Hanya memakai base R.
#
# Pemakaian:  Rscript solve24_basic.R   (atau source() di RStudio)

PETA <- c(A = 1, J = 11, Q = 12, K = 13)

fpb <- function(a, b) {
  while (b != 0) {
    t <- a %% b
    a <- b
    b <- t
  }
  abs(a)
}

#' Buat node ekspresi dengan nilai pecahan eksak p/q.
#'
#' @param p,q Pembilang dan penyebut (q tidak nol).
#' @param op Operator, atau "" untuk angka tunggal.
#' @param operand List node anak.
#' @param teks Teks ekspresi.
#' @return List berisi p, q, op, operand, dan teks.
node <- function(p, q, op, operand, teks) {
  if (q < 0) {
    p <- -p
    q <- -q
  }
  g <- fpb(p, q)
  list(p = p / g, q = q / g, op = op, operand = operand, teks = teks)
}

#' Teks node, diberi tanda kurung jika bukan angka tunggal.
#'
#' @param n Node.
#' @return String.
kurung <- function(n) {
  if (n$op == "" && !startsWith(n$teks, "-")) n$teks else paste0("(", n$teks, ")")
}

#' Gabungkan dua node dengan satu operator.
#'
#' Untuk + dan *, operand diratakan dan diurutkan agar a+b sama dengan b+a
#' dan (a+b)+c sama dengan a+(b+c).
#'
#' @param op Operator: "+", "-", "*", atau "/".
#' @param x,y Node yang digabung.
#' @return Node baru, atau NULL jika pembagian dengan nol.
gabung <- function(op, x, y) {
  if (op == "+" || op == "*") {
    bagian <- c(if (x$op == op) x$operand else list(x),
                if (y$op == op) y$operand else list(y))
    bagian <- bagian[order(vapply(bagian, `[[`, "", "teks"), method = "radix")]
    teks <- paste(vapply(bagian, kurung, ""), collapse = paste0(" ", op, " "))
    p <- if (op == "+") x$p * y$q + y$p * x$q else x$p * y$p
    return(node(p, x$q * y$q, op, bagian, teks))
  }
  if (op == "/" && y$p == 0) return(NULL)
  teks <- paste(kurung(x), op, kurung(y))
  if (op == "-") {
    node(x$p * y$q - y$p * x$q, x$q * y$q, op, list(x, y), teks)
  } else {
    node(x$p * y$q, x$q * y$p, op, list(x, y), teks)
  }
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

# Bentuk kanonik dari node ekspresi.
bentuk <- function(n) {
  daun <- function(kunci) list(jenis = "a", p = n$p, q = n$q, kunci = kunci, bagian = list(), neg = FALSE)
  if (n$op %in% c("+", "-")) {
    bagian <- list()
    for (i in seq_along(n$operand)) {
      tanda <- if (n$op == "-" && i > 1) -1 else 1
      bagian <- c(bagian, suku(bentuk(n$operand[[i]]), tanda))
    }
    return(rangkai_jumlah(n$p, n$q, bagian))
  }
  if (n$op %in% c("*", "/")) {
    bagian <- list()
    neg <- FALSE
    for (i in seq_along(n$operand)) {
      f <- faktor(bentuk(n$operand[[i]]), if (n$op == "/" && i > 1) -1 else 1)
      bagian <- c(bagian, f$bagian)
      neg <- xor(neg, f$neg)
    }
    bagian <- lapply(bagian, function(x) {
      if (x$t$p == x$t$q) x$s <- 1
      x
    })
    return(rangkai("P", n$p, n$q, bagian, c("*", "/"), neg && n$p != 0))
  }
  daun(n$teks)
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

#' Cari semua ekspresi unik yang bernilai target.
#'
#' Pada setiap langkah, dua angka dipilih lalu digabung dengan semua operator
#' (urutan terbalik dicoba untuk - dan /), sampai tersisa satu nilai.
#'
#' @param nums Vektor bilangan bulat.
#' @param target Nilai yang dicari.
#' @return Vektor karakter terurut.
solve24 <- function(nums, target = 24) {
  hasil <- new.env()
  rek <- function(items) {
    n <- length(items)
    if (n == 1) {
      it <- items[[1]]
      if (it$p == target * it$q) simpan(hasil, it)
      return(invisible())
    }
    for (i in seq_len(n - 1)) {
      for (j in (i + 1):n) {
        a <- items[[i]]
        b <- items[[j]]
        sisa <- items[-c(i, j)]
        for (k in list(list("+", a, b), list("*", a, b), list("-", a, b),
                       list("-", b, a), list("/", a, b), list("/", b, a))) {
          baru <- gabung(k[[1]], k[[2]], k[[3]])
          if (!is.null(baru)) rek(c(sisa, list(baru)))
        }
      }
    }
  }
  rek(lapply(nums, function(x) node(x, 1, "", list(), as.character(x))))
  teks <- vapply(ls(hasil, sorted = FALSE), function(k) hasil[[k]], "")
  sort(unname(teks), method = "radix")
}

#' Validasi satu baris input, cari solusinya, lalu cetak hasilnya.
#'
#' @param teks Baris input, mis. "8 8 3 3" atau "A Q K 8".
proses <- function(teks) {
  kata <- strsplit(trimws(teks), "[[:space:]]+")[[1]]
  if (length(kata) != 4 ||
      !all(toupper(kata) %in% names(PETA) | grepl("^[+-]?[0-9]+$", kata))) {
    cat("Masukkan tepat 4 bilangan bulat atau huruf kartu (A, J, Q, K).\n")
    return(invisible())
  }
  angka <- vapply(kata, function(x) {
    if (toupper(x) %in% names(PETA)) PETA[[toupper(x)]] else as.numeric(x)
  }, 0)
  solusi <- solve24(unname(angka))
  if (length(solusi) == 0) {
    cat("Tidak ada solusi.\n")
  } else {
    cat(sprintf("Ditemukan %d solusi unik:\n", length(solusi)))
    cat(sprintf("  %s = 24\n", solusi), sep = "")
  }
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

repeat {
  baris <- tanya("Masukkan 4 angka (spasi): ")
  if (is.null(baris)) break
  proses(baris)
  lagi <- tanya("\nTekan Enter untuk input lagi, atau ketik q lalu Enter untuk keluar: ")
  if (is.null(lagi) || startsWith(tolower(lagi), "q")) break
  cat("\n")
}
