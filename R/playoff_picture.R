# playoff_picture.R — who has clinched, who would be in today, who is still alive,
# and what next week's results would settle
#
# nflseedR::nfl_clinching_status() (2.1.0 or later) proves, with the NFL tiebreakers,
# whether a team has clinched or been eliminated. For the scenarios, every set of up
# to max_games results of next week's games is added in turn and the status is worked
# out again. A set is kept only if no smaller set inside it already settles the matter.
# Sets use wins and losses only: they hold whatever happens elsewhere, but ties can
# open other paths, and the page says so.

library(dplyr)

GOALS <- c(division = "div_status", playoffs = "playoffs_status", top_seed = "seed1_status")

clinch_status <- function(games) {
  nflseedR::nfl_clinching_status(games, verbosity = "NONE") |> as_tibble() |>
    select(team, conf_rank, all_of(unname(GOALS)))
}

#' Which sets of next week's results clinch or eliminate a team?
#' @return Tibble: team, goal, outcome (clinched / eliminated), games (list of winner/loser)
clinch_scenarios <- function(games, week, now, max_games = 3L) {
  idx <- which(games$week == week & is.na(games$result))
  if (!length(idx)) return(tibble())
  sets <- unlist(lapply(seq_len(min(max_games, length(idx))), function(k) {
    wins <- as.matrix(expand.grid(rep(list(c(TRUE, FALSE)), k)))
    unlist(lapply(asplit(combn(length(idx), k), 2), function(g)
      lapply(seq_len(nrow(wins)), function(i) setNames(wins[i, ], as.vector(g)))), recursive = FALSE)
  }), recursive = FALSE)
  try_set <- function(s) {
    g <- games
    g$result[idx[as.integer(names(s))]] <- if_else(unname(s), 1L, -1L)   # only who won matters here
    then <- clinch_status(g)
    then <- then[match(now$team, then$team), ]
    bind_rows(lapply(names(GOALS), function(k) {
      hit <- which(now[[k]] == "alive" & then[[GOALS[[k]]]] %in% c("clinched", "eliminated"))
      tibble(team = now$team[hit], goal = k, outcome = then[[GOALS[[k]]]][hit])
    }))
  }
  cores <- if (.Platform$OS.type == "unix") max(1L, parallel::detectCores() - 1L) else 1L
  found <- parallel::mclapply(sets, try_set, mc.cores = cores)
  if (any(vapply(found, inherits, TRUE, "try-error"))) stop("A clinching scenario could not be worked out")
  hits <- bind_rows(found, .id = "set") |> mutate(set = as.integer(set))
  if (!nrow(hits)) return(tibble())
  # e.g. "3H" = the home team wins game 3
  codes <- lapply(sets, function(s) paste0(names(s), if_else(unname(s), "H", "A")))
  # Keep a set only if no kept set sits inside it (sets run from fewest games to most)
  smallest <- function(ids) {
    kept <- integer()
    for (a in sort(ids)) if (!any(vapply(kept, function(b) all(codes[[b]] %in% codes[[a]]), TRUE))) kept <- c(kept, a)
    ids %in% kept
  }
  hits |> group_by(team, goal, outcome) |>
    filter(smallest(set)) |>
    ungroup() |>
    mutate(games = lapply(set, function(a) lapply(seq_along(sets[[a]]), function(i) {
      row <- games[idx[as.integer(names(sets[[a]])[i])], ]
      home_wins <- unname(sets[[a]][i])
      list(winner = if (home_wins) row$home_team else row$away_team,
           loser = if (home_wins) row$away_team else row$home_team)
    }))) |>
    select(-set)
}

#' @param games This season's schedule, with results after `through` set to NA
#' @param through Latest week that counts
#' @param from_week Scenarios start here: earlier, almost nothing can be settled in a week
#' @return List: teams (one row per team) and scenarios; NULL if nflseedR is too old
playoff_picture <- function(games, through, from_week = 14L) {
  if (!"nfl_clinching_status" %in% getNamespaceExports("nflseedR")) {
    message("nflseedR 2.1.0 or later is needed for the playoff picture: left out")
    return(NULL)
  }
  games <- games |> filter(game_type == "REG") |>
    select(season, game_type, week, away_team, home_team, result)
  now <- clinch_status(games) |> rename(all_of(GOALS)) |>
    mutate(group = case_when(playoffs == "clinched" ~ "clinched", playoffs == "eliminated" ~ "eliminated",
                             conf_rank <= 7 ~ "in", TRUE ~ "hunt"))
  list(teams = now,
       scenarios = if (through >= from_week) clinch_scenarios(games, through + 1L, now) else tibble())
}
