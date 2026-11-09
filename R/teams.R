# KBO franchise lookup.
#
# `code` is the franchise code KBO and Naver use inside game IDs
# (e.g. 20250322LTLG0 = Lotte at LG), so it stays the same when a club
# renames: SK Wyverns became SSG Landers in 2021 (still "SK"), Nexen became
# Kiwoom Heroes in 2019 (still "WO"). Names below are the current names.
# `color` is an approximate primary club color, for accents only.
kbo_teams <- tibble::tribble(
  ~code, ~team,           ~team_ko, ~team_ko_full,    ~color,
  "LG",  "LG Twins",      "LG",     "LG 트윈스",      "#C30452",
  "HH",  "Hanwha Eagles", "한화",   "한화 이글스",    "#FF6600",
  "SK",  "SSG Landers",   "SSG",    "SSG 랜더스",     "#CE0E2D",
  "SS",  "Samsung Lions", "삼성",   "삼성 라이온즈",  "#074CA1",
  "NC",  "NC Dinos",      "NC",     "NC 다이노스",    "#315288",
  "KT",  "KT Wiz",        "KT",     "KT 위즈",        "#000000",
  "LT",  "Lotte Giants",  "롯데",   "롯데 자이언츠",  "#041E42",
  "HT",  "KIA Tigers",    "KIA",    "KIA 타이거즈",   "#EA0029",
  "OB",  "Doosan Bears",  "두산",   "두산 베어스",    "#131230",
  "WO",  "Kiwoom Heroes", "키움",   "키움 히어로즈",  "#570514"
)
