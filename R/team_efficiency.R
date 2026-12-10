# team_efficiency.R — EPA per play, success rate, and points, for offense and defense
#
# Uses nflfastR play-by-play (via nflreadr), with the nflverse tutorials' standard
# filter: plays where the offense passed or ran (pass == 1 | rush == 1) and EPA exists.
#   - Quarterback scrambles count as PASS plays: nflfastR's play_type calls them "run",
#     but its pass flag is 1 because the quarterback dropped back to throw.
#   - Plays wiped out by a penalty (play_type "no_play") still count when nflfastR
#     records the pass or run the offense attempted, e.g. pass interference.
#   - Kicks, kneel-downs, and spikes are left out.

library(dplyr)

#' Keep the plays every efficiency stat is built on
#'
#' @param pbp Play-by-play from nflreadr::load_pbp()
#' @param through_week Last regular-season week to include
efficiency_plays <- function(pbp, through_week) {
  pbp |>
    filter(season_type == "REG", week <= through_week,
           pass == 1 | rush == 1, !is.na(epa))
}

#' EPA per play, pass and rush EPA, and success rate for one side of the ball
#'
#' @param plays Output of efficiency_plays()
#' @param side "posteam" for offense, "defteam" for defense (what it allowed)
#' @param last4 If TRUE, only each team's own 4 most recent games
efficiency_side <- function(plays, side, last4 = FALSE) {
  d <- plays |> group_by(team = .data[[side]])
  if (last4) d <- d |> filter(dense_rank(desc(week)) <= 4)
  d |> summarise(
    # Splits first: once `epa` is summarised it would shadow the column
    pass = mean(epa[pass == 1]),
    rush = mean(epa[rush == 1]),
    sr   = mean(success),
    epa  = mean(epa),
    .groups = "drop")
}

#' Points for, points against, and average margin per game
#'
#' @param games Completed games from nflreadr::load_schedules(), one row per game
#' @param last4 If TRUE, only each team's own 4 most recent games
points_per_game <- function(games, last4 = FALSE) {
  tg <- bind_rows(
    games |> transmute(team = home_team, week, pf = home_score, pa = away_score),
    games |> transmute(team = away_team, week, pf = away_score, pa = home_score))
  if (last4) tg <- tg |> group_by(team) |> filter(dense_rank(desc(week)) <= 4) |> ungroup()
  tg |> group_by(team) |>
    summarise(pf = mean(pf), pa = mean(pa), margin = mean(pf - pa), games = n(), .groups = "drop")
}
