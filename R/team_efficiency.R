# team_efficiency.R — EPA per play, success rate, and points, for offense and defense
#
# Uses nflfastR play-by-play (via nflreadr). Only pass and run plays with an EPA
# value count, which leaves out kicks, penalties with no play, and spikes/kneels
# that nflfastR doesn't tag as pass or run.

library(dplyr)

#' Keep the plays every efficiency stat is built on
#'
#' @param pbp Play-by-play from nflreadr::load_pbp()
#' @param through_week Last regular-season week to include
efficiency_plays <- function(pbp, through_week) {
  pbp |>
    filter(season_type == "REG", week <= through_week,
           play_type %in% c("pass", "run"), !is.na(epa))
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
    pass = mean(epa[play_type == "pass"]),
    rush = mean(epa[play_type == "run"]),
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
