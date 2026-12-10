# schedule_strength.R — win %, strength of schedule (SOS), strength of victory (SOV),
# and record against the closing spread
#
# SOS and SOV follow the NFL's tiebreaker definitions (ties count as half a win):
#   SOS = combined record of every opponent played (an opponent faced twice counts twice)
#   SOV = combined record of the opponents a team beat
# "Combined" means total wins / total games, not an average of win percentages.
#
# Note: opponents' records include their games against this team, so every loss a team
# suffers adds a win to its opponents' records. That makes bad teams' schedules look
# tougher than they were. Opponent-adjusted EPA (opponent_adjust.R) avoids this.

library(dplyr)

#' One row per team per completed game, from the team's point of view
team_games <- function(games) {
  bind_rows(
    games |> transmute(game_id, team = home_team, opp = away_team, home = TRUE, margin = result, spread_line),
    games |> transmute(game_id, team = away_team, opp = home_team, home = FALSE, margin = -result, spread_line)) |>
    mutate(w = case_when(margin > 0 ~ 1, margin < 0 ~ 0, TRUE ~ 0.5))
}

#' Win %, SOS, and SOV for every team
schedule_strength <- function(games) {
  tg <- team_games(games)
  opp_record <- tg |> group_by(opp = team) |> summarise(ow = sum(w), og = n(), .groups = "drop")
  tg |>
    left_join(opp_record, by = "opp") |>
    group_by(team) |>
    summarise(win_pct = mean(w),
              sos = sum(ow) / sum(og),
              sov = if (any(w == 1)) sum(ow[w == 1]) / sum(og[w == 1]) else NA_real_,
              .groups = "drop")
}

#' Record against nflverse's published closing spread
#'
#' nflverse's spread_line is positive when the home team is favored, so the home team
#' covers when margin - spread_line > 0. Pushes are counted separately and left out of
#' the cover percentage.
spread_record <- function(games) {
  team_games(games) |>
    filter(!is.na(spread_line)) |>
    mutate(ats = if_else(home, margin - spread_line, margin + spread_line)) |>
    group_by(team) |>
    summarise(covers = sum(ats > 0), fails = sum(ats < 0), pushes = sum(ats == 0), .groups = "drop") |>
    mutate(cover_pct = covers / (covers + fails))
}
