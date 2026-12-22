# Analysis of the 24 game for every 4-card combination with values 1..maks.
# Uses base R only.
#
# Seven analyses:
#   1. Hand difficulty (number of unique solutions per hand)
#   2. Hands solvable only through fractional intermediate values
#   3. Solvability rate for targets 1..100
#   4. Operator usage (+, -, *, /)
#   5. Solution complexity (parenthesis pairs and expression tree depth)
#   6. Effect of card range and repeated cards
#   7. Solver computational cost
#
# Hand weighting (--bobot option):
#   dek      each value has 4 physical cards (52-card deck). Default.
#   seragam  every value combination is equally likely.
#
# The text summary is also saved to <folder>/ringkasan_r.txt.
#
# Usage:
#   Rscript analisis/analisis24.R
#   Rscript analisis/analisis24.R --bobot seragam --maks 9 --folder hasil/hasil_seragam
#   Rscript analisis/analisis24.R --tanpa-grafik
#   Rscript analisis/analisis24.R --jobs 4
#
# Hand percentages in the output are weighted, except analysis 7 (solver
# cost), which is computed per hand type without weights.

OPERATOR <- c("+", "-", "*", "/")
NAMA_POLA <- c("1111" = "semua beda", "211" = "satu pasang", "22" = "dua pasang",
               "31" = "tiga kembar", "4" = "empat kembar")

# ============================================================ SOLVER ========
#' Greatest common divisor of two integers.
fpb <- function(a, b) {
  while (b != 0) {
    t <- a %% b
    a <- b
    b <- t
  }
  abs(a)
}

# Canonical (strict) form of a node, used to count unique solutions.
# Each node is a sign times a non-negative body. + and - chains become one
# sum, * and / chains one product. Dividing by 1 equals multiplying by 1,
# subtracting 0 equals adding 0, and sign pairs cancel, so
# (a-b)*(c-d) equals (b-a)*(d-c).
# A canonical form (kanon) is a list: tanda (sign), jenis ("" number, "+" sum,
# "*" product), atas/bawah (items added/subtracted or multiplied/divided),
# netral flags (0 term or 1 factor) and teks.

#' Canonical form of `x op y`, whose value is p/q (q > 0).
bentuk <- function(op, x, y, p, q) {
  jenis <- if (op == "+" || op == "-") "+" else "*"
  atas <- bawah <- character(0)
  n_atas <- n_bawah <- logical(0)
  tanda <- 1
  anak <- list(x, y)
  for (i in 1:2) {
    a <- anak[[i]]
    k <- a$kanon
    balik <- i == 2 && (op == "-" || op == "/")
    if (jenis == "+") {
      balik <- a$p != 0 && ((k$tanda < 0) != balik)
    } else {
      tanda <- tanda * k$tanda
    }
    if (k$jenis == jenis) {
      u <- k$atas; v <- k$bawah; nu <- k$n_atas; nv <- k$n_bawah
    } else {
      u <- if (k$jenis == "") k$teks else paste0("(", k$teks, ")")
      nu <- if (jenis == "+") a$p == 0 else abs(a$p) == a$q
      v <- character(0); nv <- logical(0)
    }
    if (balik) {
      atas <- c(atas, v); n_atas <- c(n_atas, nv)
      bawah <- c(bawah, u); n_bawah <- c(n_bawah, nu)
    } else {
      atas <- c(atas, u); n_atas <- c(n_atas, nu)
      bawah <- c(bawah, v); n_bawah <- c(n_bawah, nv)
    }
  }
  atas <- c(atas, bawah[n_bawah])
  n_atas <- c(n_atas, n_bawah[n_bawah])
  bawah <- bawah[!n_bawah]
  n_bawah <- n_bawah[!n_bawah]
  o <- order(atas, n_atas, method = "radix"); atas <- atas[o]; n_atas <- n_atas[o]
  o <- order(bawah, n_bawah, method = "radix"); bawah <- bawah[o]; n_bawah <- n_bawah[o]
  tulis <- function(a, b) {
    sambung <- if (jenis == "+") " + " else " * "
    lawan <- if (jenis == "+") " - " else " / "
    paste0(paste(a, collapse = sambung), paste(paste0(lawan, b)[seq_along(b)], collapse = ""))
  }
  putar <- FALSE
  if (jenis == "+") {
    if (p < 0) {
      putar <- TRUE
      tanda <- -1
    } else if (p == 0 && length(bawah) > 0) {
      dua <- c(tulis(atas, bawah), tulis(bawah, atas))
      putar <- dua[1] != dua[2] && order(dua, method = "radix")[1] == 2
    }
  } else if (p == 0) {
    tanda <- 1
  }
  if (putar) {
    s <- atas; atas <- bawah; bawah <- s
    s <- n_atas; n_atas <- n_bawah; n_bawah <- s
  }
  list(tanda = tanda, jenis = jenis, atas = atas, bawah = bawah,
       n_atas = n_atas, n_bawah = n_bawah, teks = tulis(atas, bawah))
}

#' Create an expression node with rational value p/q.
#'
#' @param p,q Numerator and denominator.
#' @param op Operator, or "" for a single number.
#' @param operand List of child nodes.
#' @param teks Expression text.
#' @param frac TRUE if the tree contains a non-integer value.
#' @param kedalaman Tree depth.
node <- function(p, q, op, operand, teks, frac, kedalaman) {
  if (q < 0) {
    p <- -p
    q <- -q
  }
  g <- fpb(p, q)
  list(p = p / g, q = q / g, op = op, operand = operand, teks = teks,
       frac = frac || q / g != 1, kedalaman = kedalaman)
}

#' Node text, parenthesized unless it is a single number.
kurung <- function(n) if (n$op == "") n$teks else paste0("(", n$teks, ")")

#' Combine two nodes with an operator.
#'
#' For + and *, operands are flattened and sorted so that equivalent
#' expressions produce the same text.
#'
#' @return New node, or NULL on division by zero.
gabung <- function(op, x, y) {
  if (op == "+" || op == "*") {
    anak <- c(if (x$op == op) x$operand else list(x),
              if (y$op == op) y$operand else list(y))
    anak <- anak[order(vapply(anak, `[[`, "", "teks"), method = "radix")]
    teks <- paste(vapply(anak, kurung, ""), collapse = paste0(" ", op, " "))
    p <- if (op == "+") x$p * y$q + y$p * x$q else x$p * y$p
    q <- x$q * y$q
  } else {
    if (op == "/" && y$p == 0) return(NULL)
    anak <- list(x, y)
    teks <- paste(kurung(x), op, kurung(y))
    if (op == "-") {
      p <- x$p * y$q - y$p * x$q
      q <- x$q * y$q
    } else {
      p <- x$p * y$q
      q <- x$q * y$p
    }
  }
  n <- node(p, q, op, anak, teks,
            any(vapply(anak, `[[`, TRUE, "frac")),
            1 + max(vapply(anak, `[[`, 0, "kedalaman")))
  n$kanon <- bentuk(op, x, y, n$p, n$q)
  n
}

#' Find all expressions that equal the target.
#'
#' @return List with solusi (nodes with distinct text), unik (sorted unique
#'   canonical solutions) and panggilan (recursive call count).
solve24 <- function(kartu, target = 24) {
  hasil <- new.env()
  unik <- new.env()
  panggilan <- 0
  rek <- function(items) {
    panggilan <<- panggilan + 1
    n <- length(items)
    if (n == 1) {
      it <- items[[1]]
      if (it$p == target * it$q) {
        assign(it$teks, it, envir = hasil)
        k <- it$kanon
        assign(if (k$tanda > 0) k$teks else paste0("-(", k$teks, ")"), TRUE, envir = unik)
      }
      return(invisible())
    }
    for (i in seq_len(n - 1)) {
      for (j in (i + 1):n) {
        a <- items[[i]]
        b <- items[[j]]
        sisa <- items[-c(i, j)]
        for (k in list(list("+", a, b), list("*", a, b), list("-", a, b),
                       list("-", b, a), list("/", a, b), list("/", b, a))) {
          if (n == 2) {
            # Last level: check the value first; build the node only on a hit.
            op <- k[[1]]
            x <- k[[2]]
            y <- k[[3]]
            if (op == "/" && y$p == 0) next
            p <- switch(op, "+" = x$p * y$q + y$p * x$q, "-" = x$p * y$q - y$p * x$q,
                        "*" = x$p * y$p, "/" = x$p * y$q)
            q <- if (op == "/") x$q * y$p else x$q * y$q
            if (p != target * q) {
              panggilan <<- panggilan + 1
              next
            }
          }
          baru <- gabung(k[[1]], k[[2]], k[[3]])
          if (!is.null(baru)) rek(c(sisa, list(baru)))
        }
      }
    }
  }
  rek(lapply(kartu, function(x) {
    n <- node(x, 1, "", list(), as.character(x), FALSE, 0)
    n$kanon <- list(tanda = 1, jenis = "", teks = n$teks)
    n
  }))
  list(solusi = unname(mget(ls(hasil, sorted = FALSE), envir = hasil)),
       unik = sort(ls(unik, sorted = FALSE), method = "radix"), panggilan = panggilan)
}

#' All values reachable from a set of fractions (memoized).
#'
#' @param p,q Numerator and denominator vectors (in lowest terms).
#' @param memo Environment that stores results.
#' @return Two-column matrix (p, q).
terjangkau <- function(p, q, memo) {
  if (length(p) == 1) return(cbind(p, q))
  o <- order(p, q)
  p <- p[o]
  q <- q[o]
  kunci <- paste(p, q, sep = "/", collapse = " ")
  ada <- memo[[kunci]]
  if (!is.null(ada)) return(ada)
  bagian <- list()
  n <- length(p)
  for (i in seq_len(n - 1)) {
    for (j in (i + 1):n) {
      a <- p[i] * q[j]
      b <- p[j] * q[i]
      d <- q[i] * q[j]
      kp <- c(a + b, p[i] * p[j], a - b, b - a)
      kq <- c(d, d, d, d)
      if (p[j] != 0) {
        kp <- c(kp, a * sign(b))
        kq <- c(kq, abs(b))
      }
      if (p[i] != 0) {
        kp <- c(kp, b * sign(a))
        kq <- c(kq, abs(a))
      }
      for (k in which(!duplicated(kp / kq))) {
        g <- fpb(kp[k], kq[k])
        bagian[[length(bagian) + 1]] <- terjangkau(c(p[-c(i, j)], kp[k] / g),
                                                   c(q[-c(i, j)], kq[k] / g), memo)
      }
    }
  }
  m <- do.call(rbind, bagian)
  m <- m[!duplicated(m[, 1] / m[, 2]), , drop = FALSE]
  memo[[kunci]] <- m
  m
}

# ====================================================== DATA & WEIGHTING ===
#' Number of physical 52-card-deck hands with the values in `kartu`.
bobot_dek <- function(kartu) prod(choose(4, table(kartu)))

#' All hands with values 1..maks (repeats allowed, order ignored).
#'
#' @param maks Highest card value.
#' @param bobot "dek" or "seragam".
#' @return List of hands, each with kartu (cards) and bobot (weight).
semua_tangan <- function(maks = 13, bobot = "dek") {
  hasil <- list()
  for (a in 1:maks) for (b in a:maks) for (c3 in b:maks) for (d in c3:maks) {
    k <- c(a, b, c3, d)
    hasil[[length(hasil) + 1]] <- list(kartu = k,
                                       bobot = if (bobot == "dek") bobot_dek(k) else 1)
  }
  hasil
}

#' Solve one hand and summarize it as a one-row data frame.
selesaikan <- function(t, target) {
  t0 <- proc.time()[["elapsed"]]
  r <- solve24(t$kartu, target)
  waktu <- proc.time()[["elapsed"]] - t0
  s <- r$solusi
  teks <- vapply(s, `[[`, "", "teks")
  ada <- length(s) > 0
  u <- r$unik
  pola <- paste(sort(as.vector(table(t$kartu)), decreasing = TRUE), collapse = "")
  d <- data.frame(
    bobot = t$bobot, jumlah = length(u), solvable = ada,
    hanya_pecahan = ada && all(vapply(s, `[[`, TRUE, "frac")),
    kurung_min = if (ada) min(nchar(teks) - nchar(gsub("(", "", teks, fixed = TRUE))) else NA,
    kedalaman_min = if (ada) min(vapply(s, `[[`, 0, "kedalaman")) else NA,
    pola = NAMA_POLA[[pola]], maks = max(t$kartu),
    waktu = waktu, panggilan = r$panggilan)
  d$kartu <- list(t$kartu)
  d$teks <- list(teks)
  d$unik <- list(u)
  d
}

#' Solve every hand, using `jobs` processes. The order of `daftar` is kept.
#'
#' @return Data frame with one row per hand type. List columns `kartu`, `teks`
#'   and `unik` hold the card values, solution texts and unique solutions.
kumpulkan_data <- function(daftar, target = 24, jobs = 1) {
  if (jobs <= 1) {
    baris <- lapply(daftar, selesaikan, target = target)
  } else {
    cl <- parallel::makeCluster(jobs)
    on.exit(parallel::stopCluster(cl))
    parallel::clusterExport(cl, c("OPERATOR", "NAMA_POLA", "fpb", "bentuk", "node", "kurung",
                                  "gabung", "solve24"), envir = environment(solve24))
    baris <- parallel::parLapplyLB(cl, daftar, selesaikan, target = target, chunk.size = 8)
  }
  do.call(rbind, baris)
}

#' Percentage of part over total (0 if total is zero).
persen <- function(bagian, total) 100 * bagian / ifelse(total == 0, 1, total)

#' Sum weights per category.
per_kategori <- function(bobot, kategori) {
  if (length(kategori) == 0) return(numeric(0))
  r <- rowsum(bobot, kategori)
  setNames(r[, 1], rownames(r))
}

# ======================================================== SEVEN ANALYSES ====
#' (1) Distribution of unique solutions per hand, and the hardest hands.
analisis_kesulitan <- function(data) {
  list(dist = per_kategori(data$bobot, data$jumlah), tersulit = data$kartu[data$jumlah == 1])
}

#' (2) Solvable hands whose solutions all pass through a non-integer value.
analisis_pecahan <- function(data) {
  ok <- data[data$solvable, ]
  rasio <- vapply(seq_len(max(data$maks)), function(v) {
    punya <- vapply(ok$kartu, function(k) v %in% k, TRUE)
    persen(sum(ok$bobot[punya & ok$hanya_pecahan]), sum(ok$bobot[punya]))
  }, 0)
  list(hanya = ok$kartu[ok$hanya_pecahan], rasio = setNames(rasio, seq_along(rasio)))
}

#' (3) Weighted percentage of solvable hands for each target.
analisis_target <- function(daftar, targets = 1:100) {
  memo <- new.env()
  hitung <- numeric(length(targets))
  for (t in daftar) {
    m <- terjangkau(t$kartu, rep(1, 4), memo)
    ada <- targets %in% m[m[, 2] == 1, 1]
    hitung[ada] <- hitung[ada] + t$bobot
  }
  total <- sum(vapply(daftar, `[[`, 0, "bobot"))
  setNames(persen(hitung, total), targets)
}

#' (4) Operator usage: occurrences, avoidable, and required (weighted).
analisis_operator <- function(data) {
  ok <- data[data$solvable, ]
  pemakaian <- bisa_tanpa <- wajib <- setNames(numeric(4), OPERATOR)
  for (op in OPERATOR) {
    token <- paste0(" ", op, " ")
    for (i in seq_len(nrow(ok))) {
      teks <- ok$teks[[i]]
      hitung <- function(x) vapply(gregexpr(token, x, fixed = TRUE), function(m) sum(m > 0), 0)
      muncul <- hitung(teks)
      pemakaian[op] <- pemakaian[op] + ok$bobot[i] * sum(hitung(ok$unik[[i]]))
      if (any(muncul == 0)) {
        bisa_tanpa[op] <- bisa_tanpa[op] + ok$bobot[i]
      } else {
        wajib[op] <- wajib[op] + ok$bobot[i]
      }
    }
  }
  list(pemakaian = pemakaian, bisa_tanpa = bisa_tanpa, wajib = wajib, n = sum(ok$bobot))
}

#' (5) Minimum parenthesis pairs and tree depth of each solvable hand.
analisis_kompleksitas <- function(data) {
  ok <- data[data$solvable, ]
  list(kurung = per_kategori(ok$bobot, ok$kurung_min),
       dalam = per_kategori(ok$bobot, ok$kedalaman_min))
}

#' (6) Solvability by card range and repeated-card pattern.
analisis_jangkauan <- function(data) {
  batas <- c(9, 10, 13)
  batas <- batas[batas <= max(data$maks)]
  jangkauan <- setNames(vapply(batas, function(n) {
    s <- data[data$maks <= n, ]
    persen(sum(s$bobot[s$solvable]), sum(s$bobot))
  }, 0), batas)
  pola <- t(vapply(unname(NAMA_POLA), function(p) {
    s <- data[data$pola == p, ]
    c(muncul = persen(sum(s$bobot), sum(data$bobot)),
      solvable = persen(sum(s$bobot[s$solvable]), sum(s$bobot)))
  }, c(muncul = 0, solvable = 0)))
  list(jangkauan = jangkauan, pola = pola)
}

#' (7) Solver cost per hand type (unweighted).
analisis_komputasi <- function(data) {
  ringkas <- function(s) {
    if (nrow(s) == 0) return(c(rata = 0, maks = 0, panggilan = 0))
    c(rata = mean(s$waktu) * 1000, maks = max(s$waktu) * 1000, panggilan = mean(s$panggilan))
  }
  rbind("solvable" = ringkas(data[data$solvable, ]),
        "tidak solvable" = ringkas(data[!data$solvable, ]),
        "semua" = ringkas(data))
}

#' Run all seven analyses.
jalankan_analisis <- function(data, daftar) {
  list(kesulitan = analisis_kesulitan(data), pecahan = analisis_pecahan(data),
       target = analisis_target(daftar), operator = analisis_operator(data),
       kompleksitas = analisis_kompleksitas(data), jangkauan = analisis_jangkauan(data),
       komputasi = analisis_komputasi(data))
}

# ============================================================== OUTPUT ======
#' Build the text summary of the seven analyses.
#'
#' @return Character vector of lines.
cetak_ringkasan <- function(h, data, target) {
  baris <- character(0)
  tulis <- function(...) baris <<- c(baris, paste0(...))
  peta_persen <- function(x) {
    paste0("{", paste(sprintf("%s: '%.1f%%'", names(x), x), collapse = ", ")[length(x) > 0], "}")
  }
  daftar_persen <- function(x, fmt = "%s (%.1f%%)") {
    paste(sprintf(fmt, names(x), x), collapse = ", ")
  }

  ok <- data[data$solvable, ]
  bobot_ok <- sum(ok$bobot)
  tulis(sprintf("Jenis kombinasi kartu: %d | solvable untuk %d: %d jenis; berbobot %.1f%%",
                nrow(data), target, nrow(ok), persen(bobot_ok, sum(data$bobot))))

  dist <- h$kesulitan$dist
  jml <- as.numeric(names(dist))
  satu <- sum(dist[jml == 1])
  tulis("\n[1] Kesulitan")
  tulis(sprintf("  kombinasi kartu dengan tepat 1 solusi: %d jenis, %.1f%% dari kombinasi solvable",
                length(h$kesulitan$tersulit), persen(satu, bobot_ok)))
  tulis(sprintf("  rata-rata solusi per kombinasi solvable: %.1f; maksimum: %d",
                sum(jml * dist) / max(bobot_ok, 1), as.integer(max(jml))))

  rasio <- h$pecahan$rasio
  tulis("\n[2] Hanya lewat pecahan")
  tulis(sprintf("  %d jenis kombinasi kartu, %.1f%% dari kombinasi solvable", length(h$pecahan$hanya),
                persen(sum(ok$bobot[ok$hanya_pecahan]), bobot_ok)))
  tulis("  kartu dengan porsi tertinggi: ",
        daftar_persen(head(rasio[order(-rasio)], 3)))

  tg <- h$target
  urut <- tg[order(-tg)]
  tulis("\n[3] Target 1-100")
  peringkat <- match(as.character(target), names(urut))
  if (!is.na(peringkat)) {
    tulis(sprintf("  target %d: %.1f%% (peringkat %d dari %d)",
                  target, urut[peringkat], peringkat, length(tg)))
  }
  tulis("  tertinggi: ", daftar_persen(head(urut, 5)))
  tulis("  terendah : ", daftar_persen(tail(urut, 5)))

  o <- h$operator
  tulis("\n[4] Operator (porsi pemakaian | bisa tanpa | wajib, dari kombinasi solvable)")
  for (op in OPERATOR) {
    tulis(sprintf("  %s: %5.1f%% | %5.1f%% | %5.1f%%", op,
                  persen(o$pemakaian[[op]], sum(o$pemakaian)),
                  persen(o$bisa_tanpa[[op]], o$n), persen(o$wajib[[op]], o$n)))
  }

  k <- h$kompleksitas
  tulis("\n[5] Kompleksitas (solusi paling sederhana, % kombinasi solvable)")
  tulis("  pasang kurung minimum: ", peta_persen(persen(k$kurung, o$n)))
  tulis("  kedalaman minimum    : ", peta_persen(persen(k$dalam, o$n)))

  j <- h$jangkauan
  tulis("\n[6] Jangkauan & kartu kembar")
  tulis("  jangkauan: ", daftar_persen(j$jangkauan, "1-%s: %.1f%%"))
  tulis("  pola     : ", paste(sprintf("%s: %.1f%% solvable (muncul %.2f%%)",
        rownames(j$pola), j$pola[, "solvable"], j$pola[, "muncul"]), collapse = ", "))

  tulis("\n[7] Komputasi (per jenis kombinasi kartu, tanpa bobot)")
  km <- h$komputasi
  for (nama in rownames(km)) {
    tulis(sprintf("  %-15s rata-rata %.2f ms, maks %.2f ms, panggilan rata-rata %.0f",
                  nama, km[nama, "rata"], km[nama, "maks"], km[nama, "panggilan"]))
  }
  baris
}

#' Save the per-hand-type summary to CSV.
simpan_csv <- function(data, path) {
  keluar <- data.frame(
    tangan = vapply(data$kartu, paste, "", collapse = " "),
    bobot = data$bobot, jumlah_solusi = data$jumlah,
    hanya_pecahan = as.integer(data$hanya_pecahan),
    kurung_min = data$kurung_min, kedalaman_min = data$kedalaman_min,
    waktu_ms = round(data$waktu * 1000, 3), panggilan = data$panggilan)
  write.csv(keluar, path, row.names = FALSE, na = "", fileEncoding = "UTF-8")
}

#' Create 7 PNG charts in the folder (base R graphics).
buat_grafik <- function(h, data, folder, target) {
  simpan <- function(nama, gambar, lebar = 8, kolom = 1) {
    png(file.path(folder, nama), width = lebar, height = 4, units = "in", res = 130)
    on.exit(dev.off())
    par(mfrow = c(1, kolom))
    gambar()
  }
  o <- h$operator
  k <- h$kompleksitas
  j <- h$jangkauan
  dist <- h$kesulitan$dist

  simpan("1_kesulitan.png", function() {
    barplot(persen(dist, sum(data$bobot)), main = "1. Jumlah solusi unik per kombinasi kartu",
            xlab = "Jumlah solusi", ylab = "% kombinasi")
  })
  simpan("2_pecahan.png", function() {
    barplot(h$pecahan$rasio, main = "2. % kombinasi solvable yang hanya lewat pecahan",
            xlab = "Nilai kartu", ylab = "%")
  })
  simpan("3_target.png", function() {
    tg <- h$target
    plot(as.numeric(names(tg)), tg, type = "l", main = "3. % kombinasi solvable menurut target",
         xlab = "Target", ylab = "%")
    nama <- as.character(target)
    if (nama %in% names(tg)) {
      points(target, tg[[nama]], col = "red", pch = 19)
      legend("topright", nama, col = "red", pch = 19)
    }
  }, 9)
  if (any(data$solvable)) simpan("4_operator.png", function() {
    barplot(persen(o$pemakaian, sum(o$pemakaian)), main = "4a. Porsi pemakaian operator", ylab = "%")
    barplot(persen(o$wajib, o$n), main = "4b. % kombinasi yang WAJIB memakainya", ylab = "%")
  }, 9, 2)
  if (any(data$solvable)) simpan("5_kompleksitas.png", function() {
    barplot(persen(k$kurung, o$n), main = "5a. Pasang kurung minimum",
            xlab = "Pasang kurung", ylab = "% kombinasi solvable")
    barplot(persen(k$dalam, o$n), main = "5b. Kedalaman pohon minimum",
            xlab = "Kedalaman", ylab = "% kombinasi solvable")
  }, 9, 2)
  simpan("6_jangkauan.png", function() {
    if (length(j$jangkauan) == 0) {
      plot.new()
    } else {
      barplot(j$jangkauan, names.arg = paste0("1-", names(j$jangkauan)),
              main = "6a. % solvable menurut jangkauan", ylab = "%")
    }
    barplot(j$pola[, "solvable"], ylim = c(0, 100), main = "6b. % solvable menurut pola kembar",
            ylab = "%", las = 2, cex.names = 0.7)
  }, 10, 2)
  simpan("7_komputasi.png", function() {
    km <- h$komputasi[1:2, ]
    barplot(km[, "rata"], main = "7a. Waktu rata-rata per kombinasi kartu", ylab = "ms", cex.names = 0.8)
    barplot(km[, "panggilan"], main = "7b. Panggilan rekursi rata-rata",
            ylab = "Panggilan", cex.names = 0.8)
  }, 8, 2)
}

#' Read arguments, run the analyses, then save the summary, CSV, and charts.
main <- function() {
  argumen <- commandArgs(trailingOnly = TRUE)
  a <- list(maks = "13", target = "24", jobs = "1", bobot = "dek", folder = "hasil/hasil_r")
  grafik <- TRUE
  i <- 1
  while (i <= length(argumen)) {
    if (argumen[i] == "--tanpa-grafik") {
      grafik <- FALSE
      i <- i + 1
      next
    }
    nama <- sub("^--", "", argumen[i])
    if (!(nama %in% names(a)) || i == length(argumen)) stop("Argumen tidak valid: ", argumen[i])
    a[[nama]] <- argumen[i + 1]
    i <- i + 2
  }
  if (!(a$bobot %in% c("dek", "seragam"))) stop("--bobot harus dek atau seragam")
  maks <- suppressWarnings(as.numeric(a$maks))
  target <- suppressWarnings(as.numeric(a$target))
  if (!(maks %in% 1:100)) stop("--maks harus bilangan bulat 1-100")
  if (is.na(target) || target != round(target)) stop("--target harus bilangan bulat")

  jobs <- suppressWarnings(as.numeric(a$jobs))
  if (is.na(jobs) || jobs < 1 || jobs != round(jobs)) stop("--jobs harus bilangan bulat >= 1")

  dir.create(a$folder, showWarnings = FALSE, recursive = TRUE)
  daftar <- semua_tangan(maks, a$bobot)
  data <- kumpulkan_data(daftar, target, jobs)
  hasil <- jalankan_analisis(data, daftar)

  teks <- c(sprintf("Pembobotan: %s | kartu 1-%d", a$bobot, maks),
            cetak_ringkasan(hasil, data, target))
  writeLines(teks)
  writeLines(teks, file.path(a$folder, "ringkasan_r.txt"), useBytes = TRUE)
  simpan_csv(data, file.path(a$folder, "tangan.csv"))
  if (grafik) buat_grafik(hasil, data, a$folder, target)
  cat(sprintf("\nHasil disimpan di folder '%s'.\n", a$folder))
}

main()
