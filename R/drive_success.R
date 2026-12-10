# drive_success.R — drive success rate (Football Outsiders' definition)
#
# The share of series (sets of downs) that earn a first down or a touchdown.
# nflfastR labels every series with how it ended (series_result). Kneel-downs and
# series cut off by the end of a half aren't real attempts, so they're left out.

library(dplyr)

#' Drive success rate for one side of the ball
#'
#' @param pbp Play-by-play from nflreadr::load_pbp()
#' @param through_week Last regular-season week to include
#' @param side "posteam" (offense) or "defteam" (defense, i.e. allowed)
#' @param last4 If TRUE, only each team's own 4 most recent games
drive_success_side <- function(pbp, through_week, side, last4 = FALSE) {
  series <- pbp |>
    filter(season_type == "REG", week <= through_week, !is.na(posteam), !is.na(series_result),
           !series_result %in% c("QB kneel", "End of half")) |>
    distinct(game_id, week, series, posteam, defteam, series_result)
  d <- series |> group_by(team = .data[[side]])
  if (last4) d <- d |> filter(dense_rank(desc(week)) <= 4)
  d |> summarise(dsr = mean(series_result %in% c("First down", "Touchdown")), .groups = "drop")
}
