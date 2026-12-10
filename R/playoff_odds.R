# playoff_odds.R — playoff odds by simulating the rest of the season with nflseedR
#
# nflseedR plays out every remaining game and the playoffs many times. Each game is
# decided at random, weighted by the two teams' Elo ratings and home field, with
# ratings updated after each simulated game; NFL tiebreakers decide seeding.
# The odds are how often each outcome happened across all simulations.

library(dplyr)

#' Simulate the rest of the season
#'
#' @param season Season to simulate
#' @param elo Tibble with columns team, elo (current ratings)
#' @param sims Number of simulated seasons
#' @param seed Random seed, so results can be reproduced exactly
#' @return One row per team: playoffs, division, top_seed, conference, super_bowl
playoff_odds <- function(season, elo, sims = 10000L, seed = 123L) {
  # Use several cores if the future package is installed. Rounds are a fixed 1,000
  # sims and each round's random numbers come from the seed, so the results are the
  # same on any number of cores.
  if (requireNamespace("future", quietly = TRUE)) {
    old_plan <- future::plan(future::multisession, workers = max(1L, parallel::detectCores() - 1L))
    on.exit(future::plan(old_plan), add = TRUE)
  }
  set.seed(seed)
  options(nflseedR.verbose = FALSE)
  nflseedR::simulate_nfl(nfl_season = season, elo = elo |> select(team, elo),
                         simulations = sims, sims_per_round = 1000L, print_summary = FALSE)$overall |>
    transmute(team, playoffs = playoff, division = div1, top_seed = seed1,
              conference = won_conf, super_bowl = won_sb)
}
