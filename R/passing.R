# passing.R — passer rating, EPA per dropback, and completion % over expected (CPOE)
#
# Offense = what a team's passers did; defense = what opposing passers did against it.

library(dplyr)

#' The NFL's official passer rating formula
#'
#' Each of the four parts is capped between 0 and 2.375, then the average is scaled
#' to the familiar 0-158.3 range.
#'
#' @param cmp Completions
#' @param att Attempts (sacks and two-point tries excluded)
#' @param yds Passing yards
#' @param td Passing touchdowns
#' @param int Interceptions
passer_rating <- function(cmp, att, yds, td, int) {
  clamp <- function(x) pmin(pmax(x, 0), 2.375)
  a <- clamp((cmp / att - 0.3) * 5)
  b <- clamp((yds / att - 3) * 0.25)
  c <- clamp(td / att * 20)
  d <- clamp(2.375 - int / att * 25)
  (a + b + c + d) / 6 * 100
}

#' Passing measures for one side of the ball
#'
#' @param pbp Play-by-play from nflreadr::load_pbp()
#' @param through_week Last regular-season week to include
#' @param side "posteam" (offense) or "defteam" (defense)
#' @param last4 If TRUE, only each team's own 4 most recent games
passing_side <- function(pbp, through_week, side, last4 = FALSE) {
  d <- pbp |>
    filter(season_type == "REG", week <= through_week, !is.na(.data[[side]])) |>
    group_by(team = .data[[side]])
  if (last4) d <- d |> filter(dense_rank(desc(week)) <= 4)
  d |>
    summarise(
      att = sum(pass_attempt == 1 & sack == 0 & two_point_attempt == 0, na.rm = TRUE),
      cmp = sum(complete_pass == 1 & two_point_attempt == 0, na.rm = TRUE),
      yds = sum(passing_yards[two_point_attempt == 0], na.rm = TRUE),
      td  = sum(pass_touchdown == 1 & two_point_attempt == 0, na.rm = TRUE),
      int = sum(interception == 1, na.rm = TRUE),
      # Dropbacks include sacks and scrambles: the quarterback meant to pass
      epa_db = mean(epa[qb_dropback == 1 & two_point_attempt == 0], na.rm = TRUE),
      cpoe = mean(cpoe, na.rm = TRUE),
      .groups = "drop") |>
    mutate(rating = passer_rating(cmp, att, yds, td, int))
}
