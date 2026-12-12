# pressure.R — pass-rush and pass-protection pressure rates
#
# Pressures come from Pro Football Reference's charting, published by nflverse
# (nflreadr::load_pfr_advstats). Dropbacks come from nflfastR play-by-play.
#
# Offense = how often a team's own quarterbacks were pressured (lower is better).
# Defense = how often it pressured opposing quarterbacks (higher is better).
# Both use the same column (times_pressured, per quarterback per game): grouped by
# team for offense and by opponent for defense. Adding up individual defenders'
# pressures instead would count one play several times when two players share it.

library(dplyr)

#' Load PFR passing pressure data for a season
#'
#' @param season Season to load
#' @param through_week Last regular-season week to include
pressure_games <- function(season, through_week) {
  nflreadr::load_pfr_advstats(season, stat_type = "pass", summary_level = "week") |>
    filter(game_type == "REG", week <= through_week) |>
    mutate(team = nflreadr::clean_team_abbrs(team), opponent = nflreadr::clean_team_abbrs(opponent))
}

#' Pressure rate for one side of the ball
#'
#' @param pfr Output of pressure_games()
#' @param pbp Play-by-play from nflreadr::load_pbp()
#' @param side "posteam" (offense: pressure allowed) or "defteam" (defense: pressure generated)
#' @param last4 If TRUE, only each team's own 4 most recent games that PFR has charted
pressure_side <- function(pfr, pbp, side, last4 = FALSE) {
  # Only count dropbacks in games PFR has charted, so both parts cover the same games
  by_team <- if (side == "posteam") "team" else "opponent"
  games <- pfr |> distinct(game_id, team = .data[[by_team]], week)
  if (last4) games <- games |> group_by(team) |> filter(dense_rank(desc(week)) <= 4) |> ungroup()

  pressured <- pfr |>
    transmute(game_id, team = .data[[by_team]], times_pressured) |>
    semi_join(games, by = c("game_id", "team")) |>
    group_by(team) |>
    summarise(pressures = sum(times_pressured, na.rm = TRUE), .groups = "drop")

  dropbacks <- pbp |>
    filter(season_type == "REG", qb_dropback == 1, !is.na(.data[[side]])) |>
    transmute(game_id, team = nflreadr::clean_team_abbrs(.data[[side]])) |>
    semi_join(games, by = c("game_id", "team")) |>
    count(team, name = "dropbacks")

  inner_join(pressured, dropbacks, by = "team") |>
    transmute(team, prs = pressures / dropbacks)
}
