"""Streamlit dashboard for the 24 Game analysis results.

Run  :  streamlit run app.py
Reads:  hasil/<folder>/tangan.csv, charts (.png/.svg), and ringkasan*.txt
"""
from __future__ import annotations

import base64
import re
from collections import Counter
from pathlib import Path

import altair as alt
import numpy as np
import pandas as pd
import streamlit as st

BASE = Path(__file__).parent
REQUIRED_COLUMNS = [
    "tangan", "bobot", "jumlah_solusi", "hanya_pecahan",
    "kurung_min", "kedalaman_min", "waktu_ms", "panggilan",
]
CARD_NAMES = {1: "A", 11: "J", 12: "Q", 13: "K"}
CARD_LETTERS = {"A": 1, "J": 11, "Q": 12, "K": 13}
PATTERNS = {
    (1, 1, 1, 1): "All different",
    (1, 1, 2): "One pair",
    (2, 2): "Two pairs",
    (1, 3): "Three of a kind",
    (4,): "Four of a kind",
}
PATTERN_ORDER = list(PATTERNS.values())
GREEN, RED, BLUE, PURPLE = "#10b981", "#f43f5e", "#3b82f6", "#8b5cf6"

st.set_page_config(page_title="24 Game Analysis", page_icon="🃏", layout="wide")


# ---------------------------------------------------------------- utilities ---
def card_label(values: int) -> str:
    return CARD_NAMES.get(values, str(values))


def parse_hand(text) -> tuple | None:
    """'A 2 K 8', '1,2,13,8', 'A-2-K-8' -> (1, 2, 8, 13). None unless there are exactly 4 cards."""
    values = []
    for t in re.findall(r"\d+|[AJQKajqk]", str(text)):
        values.append(int(t) if t.isdigit() else CARD_LETTERS[t.upper()])
    return tuple(sorted(values)) if len(values) == 4 else None


def to_bool(series: pd.Series) -> pd.Series:
    if series.dtype == bool:
        return series
    return series.astype(str).str.strip().str.lower().isin({"1", "true", "ya", "y", "yes", "t"})


def share(part: pd.DataFrame, whole: pd.DataFrame) -> float:
    """Weight of `part` as a percentage of the weight of `whole`."""
    total = whole["w"].sum()
    return float(part["w"].sum() / total * 100) if total else float("nan")


def fmt(x: float, decimals: int = 1) -> str:
    return "-" if x is None or pd.isna(x) else f"{x:.{decimals}f}%"


def full_width(func, *args, **kw):
    """Call a Streamlit element at full column width (works with old and new versions)."""
    try:
        return func(*args, width="stretch", **kw)
    except Exception:
        return func(*args, use_container_width=True, **kw)


def show(chart) -> None:
    full_width(st.altair_chart, chart)


def find_folders() -> list[Path]:
    root = BASE / "hasil"
    candidates = [root, *root.iterdir()] if root.is_dir() else []
    found = [p for p in candidates if p.is_dir() and (p / "tangan.csv").exists()]
    return sorted(found, key=lambda p: (p.name != "hasil_py", p.name))


@st.cache_data(show_spinner=False)
def load(path: str, version: float) -> pd.DataFrame:
    df = pd.read_csv(path)
    df.columns = [k.strip() for k in df.columns]
    missing = [k for k in REQUIRED_COLUMNS if k not in df.columns]
    if missing:
        raise ValueError("Missing columns: " + ", ".join(missing))
    for k in ["bobot", "jumlah_solusi", "kurung_min", "kedalaman_min", "waktu_ms", "panggilan"]:
        df[k] = pd.to_numeric(df[k], errors="coerce")
    df["jumlah_solusi"] = df["jumlah_solusi"].fillna(0).astype(int)
    df["bobot"] = df["bobot"].fillna(1)
    df["hanya_pecahan"] = to_bool(df["hanya_pecahan"])
    df["solvable"] = df["jumlah_solusi"] > 0
    df["cards"] = df["tangan"].map(parse_hand)
    df["label"] = [
        " ".join(card_label(v) for v in k) if k else str(t)
        for k, t in zip(df["cards"], df["tangan"])
    ]
    df["pattern"] = [PATTERNS.get(tuple(sorted(Counter(k).values()))) if k else None for k in df["cards"]]
    return df


def bar_chart(data, x, y, title_x, title_y, color=BLUE, order=None, text_format=".1f", height=300):
    base = alt.Chart(data).encode(
        x=alt.X(f"{x}:O", sort=order or "ascending", title=title_x, axis=alt.Axis(labelAngle=0)),
        y=alt.Y(f"{y}:Q", title=title_y),
        tooltip=[alt.Tooltip(f"{x}:O", title=title_x), alt.Tooltip(f"{y}:Q", title=title_y, format=text_format)],
    )
    return (
        base.mark_bar(color=color, cornerRadiusTopLeft=4, cornerRadiusTopRight=4)
        + base.mark_text(dy=-8, fontSize=12).encode(text=alt.Text(f"{y}:Q", format=text_format))
    ).properties(height=height)


def distribution(sub: pd.DataFrame, column: str) -> pd.DataFrame:
    g = sub.groupby(column)["w"].sum()
    return (g / g.sum() * 100).rename("percent").reset_index()


def show_image(path: Path) -> None:
    if path.suffix.lower() == ".svg":
        b64 = base64.b64encode(path.read_bytes()).decode()
        st.markdown(
            f'<img src="data:image/svg+xml;base64,{b64}" '
            'style="width:100%;background:#fff;border-radius:10px;padding:8px">',
            unsafe_allow_html=True,
        )
    else:
        full_width(st.image, str(path))


# ------------------------------------------------------------------ style ----
st.markdown(
    """
    <style>
    .block-container{padding-top:4.5rem;max-width:1280px}
    .hero{position:relative;overflow:hidden;padding:2rem 2.2rem;border-radius:22px;margin-bottom:1.4rem;color:#fff;
          background:linear-gradient(125deg,#0f766e 0%,#2563eb 55%,#7c3aed 100%);
          box-shadow:0 12px 32px rgba(37,99,235,.28)}
    .hero::after{content:"♠ ♥ ♣ ♦";position:absolute;right:1.5rem;bottom:-.6rem;
                 font-size:4.6rem;letter-spacing:.4rem;opacity:.14;white-space:nowrap}
    .hero .judul{font-size:2.3rem;font-weight:800;line-height:1.15;letter-spacing:-.02em}
    .hero .sub{opacity:.93;margin-top:.45rem;font-size:1.05rem;max-width:40rem}
    [data-testid="stMetricValue"]{font-weight:800}
    [data-testid="stVerticalBlockBorderWrapper"]{border-radius:16px}
    .stTabs [role="tablist"]{gap:.25rem;flex-wrap:wrap}
    .stTabs [role="tab"]{height:2.6rem;padding:0 .7rem !important;border-radius:999px;
                         background:rgba(128,128,128,.10)}
    .stTabs [role="tab"][aria-selected="true"]{background:linear-gradient(120deg,#2563eb,#7c3aed)}
    .stTabs [role="tab"][aria-selected="true"] p{color:#fff;font-weight:600}
    .stTabs [data-baseweb="tab-highlight"],.stTabs [data-baseweb="tab-border"],
    .stTabs .react-aria-SelectionIndicator{display:none}
    </style>
    <div class="hero">
      <div class="judul">🃏 24 Game Analysis</div>
      <div class="sub">Four cards (A–K), one target. How often can it be solved,
      how hard is it, and how costly is it to compute.</div>
    </div>
    """,
    unsafe_allow_html=True,
)

# --------------------------------------------------------------- sidebar ----
folders = find_folders()
if not folders:
    st.warning(
        "No results yet. Run one of the analyses first, for example "
        "`node analisis/analisis24.js` or `python3 analisis/analisis24.py`, then reload the page."
    )
    st.stop()

with st.sidebar:
    st.header("Settings")
    folder = st.selectbox("Results folder", folders, format_func=lambda p: p.name)
    mode = st.radio(
        "Weighting",
        ["52-card deck", "All hand types equal"],
        help="52-card deck: hands dealt more often from the deck count more. "
        "Applies to all percentages except the Computation tab.",
    )

try:
    df = load(str(folder / "tangan.csv"), (folder / "tangan.csv").stat().st_mtime).copy()
except Exception as e:  # noqa: BLE001
    st.error(f"Failed to read {folder.name}/tangan.csv: {e}")
    st.stop()

df["w"] = df["bobot"].astype(float) if mode.startswith("52") else 1.0
dk = df[df["cards"].notna()]  # rows whose cards were parsed
solvable = df[df["solvable"]]
max_card = int(dk["cards"].map(max).max()) if len(dk) else 13
card_options = list(range(1, max_card + 1))
card_labels = [card_label(v) for v in card_options]

with st.sidebar:
    st.caption(f"{len(df):,} hand types · cards 1–{max_card}")
    if len(dk) < len(df):
        st.warning(f"{len(df) - len(dk)} rows have unreadable cards; skipped in the card analysis.")

# ------------------------------------------------------------- summary ----
solvable_pct = share(solvable, df)
column = st.columns(5)
metrics = [
    ("🗂️ Hand types", f"{len(df):,}", f"{len(solvable):,} solvable"),
    ("✅ Solvable", fmt(solvable_pct), mode.lower()),
    ("📈 Average solutions",
     f"{(solvable['jumlah_solusi'] * solvable['w']).sum() / solvable['w'].sum():.1f}" if len(solvable) else "-",
     f"max {int(df['jumlah_solusi'].max())}"),
    ("🎯 Only 1 solution", f"{int((df['jumlah_solusi'] == 1).sum()):,}",
     fmt(share(df[df['jumlah_solusi'] == 1], solvable)) + " of solvable"),
    ("➗ Needs fractions", f"{int(df['hanya_pecahan'].sum()):,}", "hand types"),
]
for k, (title, values, note) in zip(column, metrics):
    with k.container(border=True):
        st.metric(title, values)
        st.caption(note)

tab_summary, tab_difficulty, tab_structure, tab_cards, tab_compute, tab_explore, tab_gallery = st.tabs(
    ["📊 Summary", "🧩 Difficulty", "🔧 Structure & fractions", "🃏 Cards",
     "⏱️ Computation", "🔎 Explore hands", "🖼️ Charts & summaries"]
)

# ---- Summary
with tab_summary:
    left, right = st.columns([1, 2])
    with left:
        st.subheader("Solvable or not")
        donut = pd.DataFrame({
            "status": ["Solvable", "Unsolvable"],
            "w": [solvable["w"].sum(), df["w"].sum() - solvable["w"].sum()],
        })
        donut["percent"] = donut["w"] / donut["w"].sum() * 100
        show(
            alt.Chart(donut).mark_arc(innerRadius=65).encode(
                theta="w:Q",
                color=alt.Color(
                    "status:N",
                    scale=alt.Scale(domain=["Solvable", "Unsolvable"], range=[GREEN, RED]),
                    legend=alt.Legend(orient="bottom", title=None),
                ),
                tooltip=["status:N", alt.Tooltip("percent:Q", title="Percent", format=".1f")],
            ).properties(height=300)
        )
    with right:
        st.subheader("Number of solutions per hand")
        if len(solvable):
            show(
                alt.Chart(solvable).mark_bar(color=BLUE, cornerRadiusTopLeft=3, cornerRadiusTopRight=3).encode(
                    x=alt.X("jumlah_solusi:Q", bin=alt.Bin(maxbins=30), title="Unique solutions"),
                    y=alt.Y("count():Q", title="Number of hand types"),
                    tooltip=[
                        alt.Tooltip("jumlah_solusi:Q", bin=alt.Bin(maxbins=30), title="Solution range"),
                        alt.Tooltip("count():Q", title="Hand types"),
                    ],
                ).properties(height=300)
            )
    if len(solvable):
        easiest = solvable.loc[solvable["jumlah_solusi"].idxmax()]
        st.info(
            f"**{fmt(solvable_pct)}**  of hands are solvable ({mode.lower()}). "
            f"Easiest hand: **{easiest['label']}** with **{int(easiest['jumlah_solusi'])}** solutions. "
            f"**{int((df['jumlah_solusi'] == 1).sum())}** hand types have only one solution."
        )

# ---- Difficulty
with tab_difficulty:
    st.subheader("Hardest and easiest hands")
    a, b = st.columns(2)
    with a:
        st.markdown("**Most solutions**")
        top = solvable.nlargest(10, "jumlah_solusi")[["label", "jumlah_solusi"]]
        full_width(st.dataframe, top.rename(columns={"label": "Hand", "jumlah_solusi": "Solutions"}),
              hide_index=True)
    with b:
        st.markdown("**Only 1 solution, most frequent**")
        single = df[df["jumlah_solusi"] == 1].sort_values("bobot", ascending=False).head(10)
        full_width(st.dataframe, single[["label", "bobot"]].rename(columns={"label": "Hand", "bobot": "Weight"}),
              hide_index=True)

    st.subheader("Solution distribution by card pattern")
    if len(solvable.dropna(subset=["pattern"])):
        show(
            alt.Chart(solvable.dropna(subset=["pattern"])).mark_boxplot(extent="min-max").encode(
                x=alt.X("pattern:N", sort=PATTERN_ORDER, title=None, axis=alt.Axis(labelAngle=0)),
                y=alt.Y("jumlah_solusi:Q", title="Number of solutions"),
                color=alt.Color("pattern:N", sort=PATTERN_ORDER, legend=None),
            ).properties(height=320)
        )
        st.caption("The more duplicate cards, the fewer solutions.")

# ---- Structure & fractions
with tab_structure:
    a, b = st.columns(2)
    with a:
        st.subheader("Minimum parenthesis pairs")
        if len(solvable):
            s = distribution(solvable.dropna(subset=["kurung_min"]), "kurung_min")
            s["kurung_min"] = s["kurung_min"].astype(int)
            show(bar_chart(s, "kurung_min", "percent", "Parenthesis pairs", "% of solvable hands", PURPLE))
    with b:
        st.subheader("Minimum tree depth")
        if len(solvable):
            s = distribution(solvable.dropna(subset=["kedalaman_min"]), "kedalaman_min")
            s["kedalaman_min"] = s["kedalaman_min"].astype(int)
            show(bar_chart(s, "kedalaman_min", "percent", "Depth", "% of solvable hands", BLUE))
    st.caption("Based on the simplest solution of each solvable hand.")

    st.subheader("Hands solvable only with fractions")
    fractions = df[df["hanya_pecahan"]]
    c1, c2 = st.columns([1, 2])
    with c1:
        st.metric("Hand types", f"{len(fractions):,}")
        st.metric("Percent of solvable", fmt(share(fractions, solvable), 2))
        if len(fractions):
            full_width(st.dataframe, fractions[["label", "jumlah_solusi"]].rename(
                columns={"label": "Hand", "jumlah_solusi": "Solutions"}), hide_index=True, height=260)
    with c2:
        if len(fractions) and len(dk):
            solvable_dk = dk[dk["solvable"]]
            rows = []
            for v in card_options:
                having = solvable_dk[solvable_dk["cards"].map(lambda k, v=v: v in k)]
                rows.append({"cards": card_label(v), "percent": share(having[having["hanya_pecahan"]], having)})
            st.markdown("**Which cards force fractions most often**")
            show(bar_chart(pd.DataFrame(rows), "cards", "percent", "Card in hand",
                          "% of hands needing fractions", RED, card_labels, ".2f"))

# ---- Cards
with tab_cards:
    if not len(dk):
        st.info("Cards in tangan.csv could not be read, so the card analysis is skipped.")
    else:
        a, b = st.columns(2)
        with a:
            st.subheader("Repeated cards")
            rows = []
            for p in PATTERN_ORDER:
                sub = dk[dk["pattern"] == p]
                if len(sub):
                    rows.append({
                        "pattern": p,
                        "solvable": share(sub[sub["solvable"]], sub),
                        "frekuensi": sub["w"].sum() / dk["w"].sum() * 100,
                    })
            pola_df = pd.DataFrame(rows)
            show(bar_chart(pola_df, "pattern", "solvable", "Hand pattern", "% solvable", GREEN, PATTERN_ORDER))
            full_width(st.dataframe, pola_df.rename(columns={"pattern": "Pattern", "solvable": "Solvable (%)", "frekuensi": "Frequency (%)"})
                  .round(2), hide_index=True)
        with b:
            st.subheader("Effect of card range")
            rows = []
            for n in range(3, max_card + 1):
                sub = dk[dk["cards"].map(max) <= n]
                rows.append({"range": f"1–{n}", "solvable": share(sub[sub["solvable"]], sub)})
            show(bar_chart(pd.DataFrame(rows), "range", "solvable", "Card range",
                          "% solvable", BLUE, [r["range"] for r in rows]))
            st.caption("The higher the maximum card, the harder it gets.")

        st.subheader("Solvability by card pair")
        counts = {v: dk["cards"].map(lambda k, v=v: k.count(v)).to_numpy() for v in card_options}
        w = dk["w"].to_numpy()
        ok = dk["solvable"].to_numpy()
        cells = []
        for i in card_options:
            for j in card_options:
                m = (counts[i] >= 2) if i == j else ((counts[i] > 0) & (counts[j] > 0))
                total = w[m].sum()
                cells.append({
                    "a": card_label(i), "b": card_label(j),
                    "percent": float(w[m & ok].sum() / total * 100) if total else np.nan,
                })
        heat = pd.DataFrame(cells).dropna()
        base = alt.Chart(heat).encode(
            x=alt.X("a:O", sort=card_labels, title="First card", axis=alt.Axis(labelAngle=0)),
            y=alt.Y("b:O", sort=card_labels, title="Second card"),
        )
        show(
            alt.layer(
                base.mark_rect().encode(
                    color=alt.Color("percent:Q", title="% solvable",
                                    scale=alt.Scale(scheme="redyellowgreen", domain=[float(heat["percent"].min()), 100])),
                    tooltip=["a:O", "b:O", alt.Tooltip("percent:Q", title="% solvable", format=".1f")],
                ),
                base.mark_text(fontSize=10, color="black").encode(text=alt.Text("percent:Q", format=".0f")),
            ).properties(height=480)
        )
        st.caption("Cell (A, A) means a hand with at least two of that card. Green = almost always solvable, red = hard.")

        st.subheader("By card value")
        rows = []
        for v in card_options:
            having = dk[dk["cards"].map(lambda k, v=v: v in k)]
            rows.append({"cards": card_label(v), "solvable": share(having[having["solvable"]], having)})
        show(bar_chart(pd.DataFrame(rows), "cards", "solvable", "Card in hand",
                      "% solvable", PURPLE, card_labels, ".0f"))

# ---- Computation
with tab_compute:
    st.caption("Per hand type, unweighted. Timing depends on the machine and programming language.")
    k1, k2, k3, k4 = st.columns(4)
    k1.metric("Average time", f"{df['waktu_ms'].mean():.2f} ms")
    k2.metric("Median", f"{df['waktu_ms'].median():.2f} ms")
    k3.metric("Slowest", f"{df['waktu_ms'].max():.2f} ms")
    k4.metric("Average calls", f"{df['panggilan'].mean():,.0f}")

    a, b = st.columns(2)
    with a:
        st.subheader("Time distribution")
        show(
            alt.Chart(df).mark_bar(color=BLUE, cornerRadiusTopLeft=3, cornerRadiusTopRight=3).encode(
                x=alt.X("waktu_ms:Q", bin=alt.Bin(maxbins=40), title="Time (ms)"),
                y=alt.Y("count():Q", title="Number of hand types"),
            ).properties(height=300)
        )
    with b:
        st.subheader("Calls vs time")
        show(
            alt.Chart(df).mark_circle(size=40, opacity=0.55).encode(
                x=alt.X("panggilan:Q", title="Recursive calls"),
                y=alt.Y("waktu_ms:Q", title="Time (ms)"),
                color=alt.Color("solvable:N", title="Solvable",
                                scale=alt.Scale(domain=[True, False], range=[GREEN, RED])),
                tooltip=["label:N", "panggilan:Q", alt.Tooltip("waktu_ms:Q", format=".2f"), "jumlah_solusi:Q"],
            ).properties(height=300).interactive()
        )
    summary = (
        df.groupby(df["solvable"].map({True: "Solvable", False: "Unsolvable"}))
        .agg(hand_types=("label", "size"), avg_time_ms=("waktu_ms", "mean"),
             avg_calls=("panggilan", "mean"))
        .round(2).reset_index().rename(columns={"solvable": "Status"})
    )
    full_width(st.dataframe, summary, hide_index=True)

# ---- Explore
with tab_explore:
    st.subheader("Check a hand")
    if len(dk):
        card_columns = st.columns(4)
        defaults = [8, 8, 3, 3]
        picked = [
            card_columns[i].selectbox(
                f"Card {i + 1}", card_options, index=min(defaults[i], max_card) - 1,
                format_func=card_label, key=f"card_{i}",
            )
            for i in range(4)
        ]
        key_cards = tuple(sorted(picked))
        match = dk[dk["cards"].map(lambda k: k == key_cards)]
        if match.empty:
            st.info("This hand is not in the data.")
        else:
            r = match.iloc[0]
            if r["solvable"]:
                st.success(f"**{r['label']}** can be solved with **{int(r['jumlah_solusi'])}** solutions.")
            else:
                st.error(f"**{r['label']}** has no solution.")
            m1, m2, m3, m4 = st.columns(4)
            m1.metric("Deal probability", fmt(r["w"] / df["w"].sum() * 100, 3))
            m2.metric("Needs fractions", "Yes" if r["hanya_pecahan"] else "No")
            m3.metric("Minimum parentheses", "-" if pd.isna(r["kurung_min"]) or not r["solvable"] else int(r["kurung_min"]))
            m4.metric("Compute time", f"{r['waktu_ms']:.2f} ms")

    st.subheader("All hands")
    f1, f2, f3 = st.columns(3)
    only_solvable = f1.checkbox("Only hands with a solution")
    only_fractions = f2.checkbox("Only hands needing fractions")
    order = f3.selectbox("Sort by", ["Most solutions", "Fewest solutions",
                                    "Most frequent", "Slowest to compute"])
    max_sol = int(df["jumlah_solusi"].max())
    g1, g2 = st.columns([2, 1])
    required = g1.multiselect("Must include cards", card_options, format_func=card_label)
    sol_range = g2.slider("Number of solutions", 0, max(max_sol, 1), (0, max(max_sol, 1)))

    t = df.copy()
    if only_solvable:
        t = t[t["solvable"]]
    if only_fractions:
        t = t[t["hanya_pecahan"]]
    t = t[t["jumlah_solusi"].between(*sol_range)]
    for v in required:
        t = t[t["cards"].map(lambda k, v=v: k is not None and v in k)]
    sort_key = {
        "Most solutions": ("jumlah_solusi", False),
        "Fewest solutions": ("jumlah_solusi", True),
        "Most frequent": ("bobot", False),
        "Slowest to compute": ("waktu_ms", False),
    }[order]
    t = t.sort_values(sort_key[0], ascending=sort_key[1])
    table = t[["label", "pattern", "bobot", "jumlah_solusi", "hanya_pecahan",
               "kurung_min", "kedalaman_min", "waktu_ms", "panggilan"]]
    st.caption(f"{len(table):,} of {len(df):,} hand types")
    full_width(
        st.dataframe, table, hide_index=True, height=420,
        column_config={
            "label": "Hand", "pattern": "Pattern", "bobot": "Weight",
            "jumlah_solusi": st.column_config.ProgressColumn(
                "Solutions", min_value=0, max_value=max(max_sol, 1), format="%d"),
            "hanya_pecahan": st.column_config.CheckboxColumn("Fractions"),
            "kurung_min": "Min parentheses", "kedalaman_min": "Min depth",
            "waktu_ms": st.column_config.NumberColumn("Time (ms)", format="%.2f"),
            "panggilan": "Calls",
        },
    )
    st.download_button("⬇️ Download CSV (filtered)", table.to_csv(index=False).encode("utf-8"),
                       file_name="filtered_hands.csv", mime="text/csv")

# ---- Gallery
with tab_gallery:
    images: dict[str, Path] = {}
    for p in sorted(folder.glob("*.svg")) + sorted(folder.glob("*.png")):  # png overrides svg
        images[p.stem] = p
    if images:
        st.caption("Charts 3 (target) and 4 (operators) are not in tangan.csv, so they are only available here.")
        image_columns = st.columns(2)
        for i, (name, p) in enumerate(images.items()):
            with image_columns[i % 2]:
                number, _, rest = name.partition("_")
                st.markdown(f"**{number}. {rest.replace('_', ' ').title()}**" if number.isdigit() else f"**{name}**")
                show_image(p)
    else:
        st.info(f"No charts (.png/.svg) in {folder.name}/.")
    for p in sorted(folder.glob("ringkasan*.txt")):
        with st.expander(f"📄 {p.name}"):
            st.code(p.read_text(encoding="utf-8", errors="replace"), language=None)