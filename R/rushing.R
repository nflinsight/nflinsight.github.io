# rushing.R — rushing yards, touchdowns and yards per carry, plus rush success rate
#
# Offense = what a team's ball carriers did; defense = what opponents' did against it.
#   - Yards, touchdowns and carries follow the official box score: quarterback
#     scrambles and kneel-downs count as rushes (nflfastR's rush_attempt flag).
#   - Rush success rate follows the nflverse EPA convention instead (designed runs
#     only, rush == 1), so it lines up with rush EPA per play on the Offense tab.

library(dplyr)

#' Rushing measures for one side of the ball
#'
#' @param pbp Play-by-play from nflreadr::load_pbp()
#' @param through_week Last regular-season week to include
#' @param side "posteam" (offense) or "defteam" (defense)
#' @param last4 If TRUE, only each team's own 4 most recent games
rushing_side <- function(pbp, through_week, side, last4 = FALSE) {
  d <- pbp |>
    filter(season_type == "REG", week <= through_week, !is.na(.data[[side]])) |>
    group_by(team = .data[[side]])
  if (last4) d <- d |> filter(dense_rank(desc(week)) <= 4)
  d |>
    summarise(
      games = n_distinct(game_id),
      car = sum(rush_attempt == 1 & two_point_attempt == 0, na.rm = TRUE),
      yds = sum(rushing_yards[rush_attempt == 1 & two_point_attempt == 0], na.rm = TRUE),
      td  = sum(rush_touchdown == 1 & two_point_attempt == 0, na.rm = TRUE),
      # Same play filter as efficiency_plays(): designed runs with EPA recorded
      sr  = mean(success[rush == 1 & !is.na(epa)], na.rm = TRUE),
      .groups = "drop") |>
    mutate(yds_pg = yds / games, td_pg = td / games, ypc = yds / car)
}
