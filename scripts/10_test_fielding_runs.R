# Tests the box-score fielding estimate against Statcast's Fielding Run Value,
# on MLB seasons, by the rules written down beforehand in
# docs/kbo-fielding-runs.md.
#
# First download the FRV file in a browser (the link is in that document) and
# save it as data/savant/frv-2018-2025.csv. That folder isn't in git, and the
# file isn't republished.
#
#   Rscript scripts/10_test_fielding_runs.R

invisible(lapply(list.files(here::here("R"), pattern = "\\.R$", full.names = TRUE), source))

seasons <- 2018:2025
choose  <- 2018:2021
frv <- read_frv()   # stops here, with instructions, if the file isn't there yet

fielders <- lahman_fielders(seasons)
teams    <- lahman_teams(seasons)
box      <- fielding_box_estimates(fielders, teams, slope_seasons = choose)
joined   <- match_frv(box, frv)

regulars <- dplyr::filter(joined$matched, inn_outs >= 1500)
cli::cli_alert_info("Matched {nrow(regulars)} player-seasons of 500+ innings; {nrow(joined$lost)} found no FRV row.")
if (nrow(joined$lost)) print(dplyr::select(joined$lost, season, pos, name_key, inn_outs), n = 40)
# Too many missing players would mean judging whoever is left.
if (joined$lost_share > 0.02) cli::cli_abort("{scales::percent(joined$lost_share, 0.1)} of regulars found no FRV row (limit 2%). Fix the matching before testing.")
blank <- frv_blank_share(joined$matched)
if (any(blank > 0.02)) cli::cli_abort("Too many regulars have no run value (limit 2%): {names(blank)[blank > 0.02]}. Check the file before testing.")

result <- fielding_test(joined$matched, choose = choose, test = setdiff(seasons, choose))
show <- function(d) dplyr::mutate(d, dplyr::across(dplyr::where(is.numeric), ~ round(.x, 2)))
options(width = 200)
cli::cli_alert_info("lo and hi: 90% interval for r. miss: typical error in runs once scaled. miss_zero: the same for calling everyone average.")
cli::cli_h2("Range")
print(show(dplyr::select(result$range, -tried)), n = 20)
cli::cli_h2("Each range method on the choosing seasons")
print(show(dplyr::bind_cols(result$range["pos"], purrr::list_rbind(purrr::map(result$range$tried, ~ tibble::as_tibble(as.list(.x)))))))
cli::cli_h2("Double plays and catchers")
print(show(result$other), n = 20)

saveRDS(list(result = result, matched = joined$matched, lost = joined$lost), here::here("data", "fielding_test.rds"))
cli::cli_alert_success("Saved to data/fielding_test.rds.")
