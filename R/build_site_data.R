# build_site_data.R — builds data/site_data.json, the one data file the site reads
#
# Everything comes from nflverse's open data (play-by-play, schedules, team info),
# loaded with nflreadr, so anyone can run this and get the site's numbers.
#
# Usage, from the top folder of this repository:
#   Rscript scripts/build_site_data.R [season] [through_week]
# through_week defaults to the last week with every game final. That build writes
# data/site_data.json and a copy in data/weeks/. Giving an earlier through_week
# builds a look-back: the site as it stood going into week through_week + 1, with
# that week's final scores, written only to data/weeks/week_NN.json. through_week 0
# is Week 1, with last season's full-season stats.
#
# Packages: dplyr, tidyr, jsonlite, nflreadr, nflseedR
#           (optional: future, to run the playoff simulations on several cores)

suppressPackageStartupMessages({ library(dplyr); library(tidyr); library(jsonlite) })
for (f in list.files("R", pattern = "\\.R$", full.names = TRUE)) source(f)

args    <- commandArgs(trailingOnly = TRUE)
season  <- if (length(args) >= 1) as.integer(args[1]) else nflreadr::get_current_season()
out_path <- file.path("data", "site_data.json")

# ---- Load data ------------------------------------------------------------------
schedules <- nflreadr::load_schedules(1999:season)
reg <- schedules |>
  filter(season == !!season, game_type == "REG") |>
  mutate(home_team = nflreadr::clean_team_abbrs(home_team), away_team = nflreadr::clean_team_abbrs(away_team))
week_done <- reg |> group_by(week) |> summarise(final = all(!is.na(result)), .groups = "drop")
latest  <- max(week_done$week[week_done$final])
through <- if (length(args) >= 2) as.integer(args[2]) else latest
if (through < 0L || through > latest) stop("through_week must be between 0 and ", latest, call. = FALSE)
week_path <- file.path("data", "weeks", sprintf("week_%02d.json", through + 1L))
# Week 1 look-back (through_week 0): no games yet this season, so team stats and records
# come from last season's full regular season. Elo, odds and matchups stay this season's.
stat_season  <- if (through == 0L) season - 1L else season
stat_reg     <- schedules |> filter(season == stat_season, game_type == "REG") |>
  mutate(home_team = nflreadr::clean_team_abbrs(home_team), away_team = nflreadr::clean_team_abbrs(away_team))
stat_through <- if (through == 0L) max(stat_reg$week) else through
played  <- stat_reg |> filter(week <= stat_through, !is.na(result))
cat(sprintf("Season %d, through week %d; stats from %d through week %d (%d games)\n",
            season, through, stat_season, stat_through, nrow(played)))

pbp <- nflreadr::load_pbp(stat_season)
# nflverse posts play-by-play a few hours after games end. If a finished game isn't
# complete in it yet, stop rather than mix stats that include it with ones that don't.
finished_in_pbp <- pbp |> filter(season_type == "REG", week <= stat_through) |>
  group_by(game_id) |> summarise(done = any(grepl("END GAME", desc)), .groups = "drop") |>
  filter(done) |> pull(game_id)
missing <- setdiff(played$game_id, finished_in_pbp)
if (length(missing) > 0) {
  stop("Play-by-play isn't complete yet for: ", paste(missing, collapse = ", "),
       ". nflverse usually posts it within a day; try again later.", call. = FALSE)
}
plays <- efficiency_plays(pbp, stat_through)

# ---- Team measures --------------------------------------------------------------
side_names <- function(d, prefix, suffix = "") rename_with(d, ~ paste0(prefix, .x, suffix), -team)

eff <- efficiency_side(plays, "posteam") |> side_names("off_") |>
  inner_join(efficiency_side(plays, "defteam") |> side_names("def_"), by = "team") |>
  inner_join(efficiency_side(plays, "posteam", TRUE) |> transmute(team, off_l4 = epa), by = "team") |>
  inner_join(efficiency_side(plays, "defteam", TRUE) |> transmute(team, def_l4 = epa), by = "team")

pts <- points_per_game(played) |> select(team, pf, pa, margin) |>
  inner_join(points_per_game(played, TRUE) |> transmute(team, pf_l4 = pf, pa_l4 = pa), by = "team")

pass_cols <- function(d, prefix, suffix = "") d |> transmute(team, "{prefix}rating{suffix}" := rating,
  "{prefix}epa_db{suffix}" := epa_db, "{prefix}cpoe{suffix}" := cpoe)
pass <- passing_side(pbp, stat_through, "posteam") |> pass_cols("off_") |>
  inner_join(passing_side(pbp, stat_through, "defteam") |> pass_cols("def_"), by = "team") |>
  inner_join(passing_side(pbp, stat_through, "posteam", TRUE) |> pass_cols("off_", "_l4"), by = "team") |>
  inner_join(passing_side(pbp, stat_through, "defteam", TRUE) |> pass_cols("def_", "_l4"), by = "team")

# Box-score passing and rushing, full season only (per game, so byes don't skew them)
box_pass <- function(d, prefix) d |> transmute(team, "{prefix}pass_ypg" := yds_pg, "{prefix}pass_td" := td_pg,
  "{prefix}int" := int_pg, "{prefix}ypa" := ypa, "{prefix}sacks" := sacks_pg)
box_rush <- function(d, prefix) d |> transmute(team, "{prefix}rush_ypg" := yds_pg, "{prefix}rush_td" := td_pg,
  "{prefix}ypc" := ypc, "{prefix}rush_sr" := sr)
box <- passing_side(pbp, stat_through, "posteam") |> box_pass("off_") |>
  inner_join(passing_side(pbp, stat_through, "defteam") |> box_pass("def_"), by = "team") |>
  inner_join(rushing_side(pbp, stat_through, "posteam") |> box_rush("off_"), by = "team") |>
  inner_join(rushing_side(pbp, stat_through, "defteam") |> box_rush("def_"), by = "team") |>
  inner_join(eff |> transmute(team, off_rush_epa = off_rush, def_rush_epa = def_rush), by = "team") |>
  # Last-4-games rushing, for the rushing charts
  inner_join(efficiency_side(plays, "posteam", TRUE) |> transmute(team, off_rush_epa_l4 = rush), by = "team") |>
  inner_join(efficiency_side(plays, "defteam", TRUE) |> transmute(team, def_rush_epa_l4 = rush), by = "team") |>
  inner_join(rushing_side(pbp, stat_through, "posteam", TRUE) |> transmute(team, off_rush_ypg_l4 = yds_pg), by = "team") |>
  inner_join(rushing_side(pbp, stat_through, "defteam", TRUE) |> transmute(team, def_rush_ypg_l4 = yds_pg), by = "team")

dsr <- drive_success_side(pbp, stat_through, "posteam") |> rename(off_dsr = dsr) |>
  inner_join(drive_success_side(pbp, stat_through, "defteam") |> rename(def_dsr = dsr), by = "team") |>
  inner_join(drive_success_side(pbp, stat_through, "posteam", TRUE) |> rename(off_dsr_l4 = dsr), by = "team") |>
  inner_join(drive_success_side(pbp, stat_through, "defteam", TRUE) |> rename(def_dsr_l4 = dsr), by = "team")

# Pressure: PFR charting can lag play-by-play by a few days, so use the weeks it has
pfr <- pressure_games(stat_season, stat_through)
pressure_through <- max(pfr$week)
if (pressure_through < stat_through) cat(sprintf("Note: PFR pressure data only runs through week %d\n", pressure_through))
prs <- pressure_side(pfr, pbp, "posteam") |> rename(off_prs = prs) |>
  inner_join(pressure_side(pfr, pbp, "defteam") |> rename(def_prs = prs), by = "team") |>
  inner_join(pressure_side(pfr, pbp, "posteam", TRUE) |> rename(off_prs_l4 = prs), by = "team") |>
  inner_join(pressure_side(pfr, pbp, "defteam", TRUE) |> rename(def_prs_l4 = prs), by = "team")

adj <- opponent_adjusted_epa(plays)
strength <- schedule_strength(played)
ats <- spread_record(played)

# Elo through the latest completed week of this season (playoffs of past seasons included)
elo_all <- compute_elo(schedules |> filter(season < !!season | (game_type == "REG" & week <= through)))
elo <- elo_all$ratings
if (through == 0L) {
  # Going into Week 1: apply the offseason pull toward the mean, and chart last
  # season's ratings ending at this season's starting rating
  elo <- elo |> mutate(elo = ELO_REGRESS * ELO_MEAN + (1 - ELO_REGRESS) * elo)
  elo_hist <- elo_all$history |> filter(season == stat_season, game_type == "REG") |> select(week, team, elo_pre)
  elo_hist <- elo_hist |> bind_rows(elo |> transmute(week = max(elo_hist$week) + 1L, team, elo_pre = elo)) |>
    arrange(team, week)
} else {
  elo_hist <- elo_all$history |> filter(season == !!season, game_type == "REG") |>
    select(week, team, elo_pre) |>
    bind_rows(elo |> transmute(week = through + 1L, team, elo_pre = elo)) |>   # "now" = after the latest game
    arrange(team, week)
}

# ---- Values, z-scores (+ always = better), ranks (#1 = best) ---------------------
metrics <- list(   # key, label, group, higher is better, display format
  list("off_epa", "EPA per play", "Offense", TRUE, "epa"), list("off_pass", "Pass EPA per play", "Offense", TRUE, "epa"),
  list("off_rush", "Rush EPA per play", "Offense", TRUE, "epa"), list("off_sr", "Success rate", "Offense", TRUE, "pct"),
  list("off_l4", "EPA per play, last 4 games", "Offense", TRUE, "epa"), list("pf", "Points per game", "Offense", TRUE, "pts"),
  list("def_epa", "EPA per play allowed", "Defense", FALSE, "epa"), list("def_pass", "Pass EPA per play allowed", "Defense", FALSE, "epa"),
  list("def_rush", "Rush EPA per play allowed", "Defense", FALSE, "epa"), list("def_sr", "Success rate allowed", "Defense", FALSE, "pct"),
  list("def_l4", "EPA per play allowed, last 4 games", "Defense", FALSE, "epa"), list("pa", "Points allowed per game", "Defense", FALSE, "pts"),
  list("off_rating", "Passer rating", "Passing", TRUE, "rating"), list("off_epa_db", "EPA per dropback", "Passing", TRUE, "epa"),
  list("off_cpoe", "Completion % over expected", "Passing", TRUE, "cpoe"),
  list("off_pass_ypg", "Passing yards per game", "Passing", TRUE, "dec1"),
  list("off_ypa", "Yards per pass attempt", "Passing", TRUE, "dec1"),
  list("off_pass_td", "Passing TDs per game", "Passing", TRUE, "dec2"),
  list("off_int", "Interceptions thrown per game", "Passing", FALSE, "dec2"),
  list("off_sacks", "Sacks taken per game", "Passing", FALSE, "dec2"),
  list("def_rating", "Passer rating allowed", "Passing", FALSE, "rating"), list("def_epa_db", "EPA per dropback allowed", "Passing", FALSE, "epa"),
  list("def_cpoe", "Completion % over expected allowed", "Passing", FALSE, "cpoe"),
  list("def_pass_ypg", "Passing yards allowed per game", "Passing", FALSE, "dec1"),
  list("def_ypa", "Yards per pass attempt allowed", "Passing", FALSE, "dec1"),
  list("def_pass_td", "Passing TDs allowed per game", "Passing", FALSE, "dec2"),
  list("def_int", "Interceptions made per game", "Passing", TRUE, "dec2"),
  list("def_sacks", "Sacks made per game", "Passing", TRUE, "dec2"),
  list("off_rush_ypg", "Rushing yards per game", "Rushing", TRUE, "dec1"),
  list("off_ypc", "Yards per carry", "Rushing", TRUE, "dec1"),
  list("off_rush_td", "Rushing TDs per game", "Rushing", TRUE, "dec2"),
  list("off_rush_epa", "Rush EPA per play", "Rushing", TRUE, "epa"),
  list("off_rush_sr", "Rush success rate", "Rushing", TRUE, "pct"),
  list("def_rush_ypg", "Rushing yards allowed per game", "Rushing", FALSE, "dec1"),
  list("def_ypc", "Yards per carry allowed", "Rushing", FALSE, "dec1"),
  list("def_rush_td", "Rushing TDs allowed per game", "Rushing", FALSE, "dec2"),
  list("def_rush_epa", "Rush EPA per play allowed", "Rushing", FALSE, "epa"),
  list("def_rush_sr", "Rush success rate allowed", "Rushing", FALSE, "pct"),
  list("off_dsr", "Drive success rate", "Offense", TRUE, "pct"), list("off_dsr_l4", "Drive success rate, last 4 games", "Offense", TRUE, "pct"),
  list("def_dsr", "Drive success rate allowed", "Defense", FALSE, "pct"), list("def_dsr_l4", "Drive success rate allowed, last 4 games", "Defense", FALSE, "pct"),
  # Used only by the chart's "Last 4 games" option
  list("pf_l4", "Points per game, last 4 games", "Chart", TRUE, "pts"), list("pa_l4", "Points allowed per game, last 4 games", "Chart", FALSE, "pts"),
  list("off_rush_epa_l4", "Rush EPA per play, last 4 games", "Chart", TRUE, "epa"), list("def_rush_epa_l4", "Rush EPA per play allowed, last 4 games", "Chart", FALSE, "epa"),
  list("off_rush_ypg_l4", "Rushing yards per game, last 4 games", "Chart", TRUE, "dec1"), list("def_rush_ypg_l4", "Rushing yards allowed per game, last 4 games", "Chart", FALSE, "dec1"),
  list("off_rating_l4", "Passer rating, last 4 games", "Chart", TRUE, "rating"), list("def_rating_l4", "Passer rating allowed, last 4 games", "Chart", FALSE, "rating"),
  list("off_epa_db_l4", "EPA per dropback, last 4 games", "Chart", TRUE, "epa"), list("def_epa_db_l4", "EPA per dropback allowed, last 4 games", "Chart", FALSE, "epa"),
  list("off_cpoe_l4", "CPOE, last 4 games", "Chart", TRUE, "cpoe"), list("def_cpoe_l4", "CPOE allowed, last 4 games", "Chart", FALSE, "cpoe"),
  list("adj_off_epa", "EPA per play, opponent-adjusted", "Offense", TRUE, "epa"),
  list("adj_def_epa", "EPA per play allowed, opponent-adjusted", "Defense", FALSE, "epa"),
  list("adj_off_l4", "EPA per play, opponent-adjusted, last 4 games", "Offense", TRUE, "epa"),
  list("adj_def_l4", "EPA per play allowed, opponent-adjusted, last 4 games", "Defense", FALSE, "epa"),
  list("elo", "Elo rating", "Overview", TRUE, "elo"), list("margin", "Average point margin", "Overview", TRUE, "pts_signed"),
  list("win_pct", "Win %", "Record", TRUE, "pct"), list("spread_win_pct", "Cover % (vs closing spread)", "Record", TRUE, "pct"),
  list("sos", "Strength of schedule (#1 = toughest)", "Record", TRUE, "pct3"),   # higher = tougher schedule
  list("sov", "Strength of victory (#1 = best wins)", "Record", TRUE, "pct3"),
  list("off_prs", "Pressure rate allowed", "Chart", FALSE, "pct"), list("def_prs", "Pressure rate generated", "Chart", TRUE, "pct"),
  list("off_prs_l4", "Pressure rate allowed, last 4 games", "Chart", FALSE, "pct"),
  list("def_prs_l4", "Pressure rate generated, last 4 games", "Chart", TRUE, "pct"))

tab <- eff |> inner_join(pts, by = "team") |> inner_join(pass, by = "team") |> inner_join(box, by = "team") |> inner_join(dsr, by = "team") |>
  inner_join(prs, by = "team") |> inner_join(adj, by = "team") |> inner_join(strength, by = "team") |>
  inner_join(ats |> select(team, spread_win_pct = cover_pct), by = "team") |>
  inner_join(elo, by = "team")
stopifnot(nrow(tab) == 32)
for (m in metrics) {
  x <- tab[[m[[1]]]]; better_high <- m[[4]]
  # Early weeks: a team with no value yet (no wins, so no strength of victory) gets no
  # z-score or rank, and the rest are compared with each other
  tab[[paste0(m[[1]], "_z")]]  <- (if (better_high) 1 else -1) * (x - mean(x, na.rm = TRUE)) / sd(x, na.rm = TRUE)
  tab[[paste0(m[[1]], "_rk")]] <- rank(if (better_high) -x else x, ties.method = "min", na.last = "keep")
}
# Composites: the average z-score of six offensive and six defensive measures
off_keys <- c("off_epa", "off_pass", "off_rush", "off_sr", "off_l4", "pf")
def_keys <- c("def_epa", "def_pass", "def_rush", "def_sr", "def_l4", "pa")
tab <- tab |> mutate(off_comp = rowMeans(across(all_of(paste0(off_keys, "_z")))),
                     def_comp = rowMeans(across(all_of(paste0(def_keys, "_z")))),
                     overall = (off_comp + def_comp) / 2,
                     off_comp_rk = rank(-off_comp, ties.method = "min"),
                     def_comp_rk = rank(-def_comp, ties.method = "min"),
                     overall_rk = rank(-overall, ties.method = "min"))

# ---- Playoff odds and next week's games -------------------------------------------
cat("Simulating the rest of the season for playoff odds...\n")
# Games after the week being looked at are simulated, even if they've been played
sim_games <- schedules |> filter(season == !!season) |>
  mutate(result = if_else(game_type == "REG" & week <= through, result, NA_integer_))
odds <- playoff_odds(sim_games, elo)
cat("Working out the playoff picture...\n")
picture <- playoff_picture(sim_games, through)
next_games <- reg |> filter(week == through + 1L) |> arrange(gameday, gametime, game_id) |>
  transmute(week, date = as.character(gameday), weekday, away = away_team, home = home_team,
            away_score, home_score)   # final scores in a look-back; null for games not yet played

# ---- Write the JSON ---------------------------------------------------------------
info <- nflreadr::load_teams() |> filter(team_abbr %in% tab$team) |>
  transmute(team = team_abbr, name = team_name, conf = team_conf, division = team_division,
            color = team_color, color2 = team_color2)
tg <- team_games(played)
records <- tg |> group_by(team) |>
  summarise(wins = sum(w == 1), losses = sum(w == 0), ties = sum(w == 0.5), .groups = "drop") |>
  mutate(record = if_else(ties > 0, sprintf("%d-%d-%d", wins, losses, ties), sprintf("%d-%d", wins, losses)))
fmt_record <- function(a, b, c) if (c > 0) sprintf("%d-%d-%d", a, b, c) else sprintf("%d-%d", a, b)

teams_out <- lapply(seq_len(nrow(tab)), function(i) {
  r <- tab[i, ]; inf <- info[info$team == r$team, ]; s <- ats[ats$team == r$team, ]
  list(team = r$team, name = inf$name, conf = inf$conf, division = inf$division,
       color = inf$color, color2 = inf$color2,
       record = records$record[records$team == r$team],
       playoff_odds = as.list(odds[odds$team == r$team, -1]),
       playoff_status = if (!is.null(picture)) as.list(picture$teams[picture$teams$team == r$team,
                                                                     c("conf_rank", "group", "division", "playoffs", "top_seed")]),
       spread_record = fmt_record(s$covers, s$fails, s$pushes),
       elo_history = lapply(which(elo_hist$team == r$team), function(k) c(elo_hist$week[k], round(elo_hist$elo_pre[k], 1))),
       composite = list(offense = list(score = round(r$off_comp, 2), rank = r$off_comp_rk),
                        defense = list(score = round(r$def_comp, 2), rank = r$def_comp_rk),
                        overall = list(score = round(r$overall, 2), rank = r$overall_rk)),
       metrics = setNames(lapply(metrics, function(m) list(
         value = round(r[[m[[1]]]], 4), z = round(r[[paste0(m[[1]], "_z")]], 2), rank = r[[paste0(m[[1]], "_rk")]])),
         vapply(metrics, `[[`, "", 1)))
})

out <- list(
  season = season, through_week = through, stats_season = stat_season, stats_through_week = stat_through,
  pressure_through_week = pressure_through, playoff_sims = 10000L,
  generated_utc = format(Sys.time(), "%Y-%m-%dT%H:%M:%SZ", tz = "UTC"),
  metric_defs = lapply(metrics, function(m) list(key = m[[1]], label = m[[2]], group = m[[3]],
                                                 higher_is_better = m[[4]], format = m[[5]])),
  teams = teams_out,
  matchups = lapply(seq_len(nrow(next_games)), function(i) as.list(next_games[i, ])),
  # What next week's results would settle: NULL entries mean the file has no playoff picture
  playoff_scenarios = if (!is.null(picture)) lapply(seq_len(nrow(picture$scenarios)), function(i) {
    x <- picture$scenarios[i, ]
    list(team = x$team, goal = x$goal, outcome = x$outcome, games = x$games[[1]])
  }),
  sources = list(stats = "nflverse (nflfastR play-by-play, nflreadr schedules and closing spreads)",
                 pressure = "Pro Football Reference charting, via nflverse (nflreadr::load_pfr_advstats)",
                 elo = "Elo ratings computed from game results"))
json <- toJSON(out, auto_unbox = TRUE, null = "null", na = "null", digits = NA)
paths <- if (through == latest) c(out_path, week_path) else week_path
for (p in paths) {
  dir.create(dirname(p), showWarnings = FALSE, recursive = TRUE)
  writeLines(json, p)
}
cat(sprintf("Wrote %s: %d teams, %d games in week %d\n", paste(paths, collapse = " and "),
            length(teams_out), nrow(next_games), through + 1L))
