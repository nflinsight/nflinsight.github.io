# elo.R — Elo ratings following FiveThirtyEight's published NFL method
#
#   Expected result:  E = 1 / (1 + 10^(-(Elo_home + HFA - Elo_away) / 400)),  HFA = 65
#   Margin factor:    G = ln(|margin| + 1) * 2.2 / (|winner's Elo edge| * 0.001 + 2.2)
#   Update:           Elo_new = Elo_old + 20 * G * (result - E)
#   Each offseason:   Elo_start = 1/3 * 1505 + 2/3 * Elo_end   (regression to the mean)
#
# Ratings start at 1505 for every team in 1999 and chain forward through every
# regular-season and playoff game. By the 2010s the arbitrary starting point has
# washed out. Relocated franchises keep their rating (Oakland -> Las Vegas, etc.).
# Neutral-site games (international, Super Bowl) get no home-field advantage.

library(dplyr)

ELO_MEAN <- 1505
ELO_HFA  <- 65
ELO_K    <- 20
ELO_REGRESS <- 1 / 3

#' One game's Elo update
#'
#' @param elo_h,elo_a Home and away ratings before the game
#' @param pts_h,pts_a Final scores
#' @param hfa Home-field advantage in Elo points (0 at a neutral site)
elo_update <- function(elo_h, elo_a, pts_h, pts_a, hfa = ELO_HFA, k = ELO_K) {
  e_h <- 1 / (1 + 10^(-(elo_h + hfa - elo_a) / 400))
  s_h <- if (pts_h > pts_a) 1 else if (pts_h < pts_a) 0 else 0.5
  winner_edge <- if (pts_h >= pts_a) elo_h - elo_a else elo_a - elo_h
  g <- log(abs(pts_h - pts_a) + 1) * 2.2 / (abs(winner_edge) * 0.001 + 2.2)
  shift <- k * g * (s_h - e_h)
  c(home = elo_h + shift, away = elo_a - shift)
}

#' Elo ratings from 1999 through the latest completed game
#'
#' @param schedules nflreadr::load_schedules(1999:season)
#' @return list(ratings = current rating per team,
#'              history = rating entering each game, one row per team-game)
compute_elo <- function(schedules) {
  games <- schedules |>
    filter(!is.na(result)) |>
    mutate(home_team = nflreadr::clean_team_abbrs(home_team),
           away_team = nflreadr::clean_team_abbrs(away_team)) |>
    arrange(season, week, gameday, gametime, game_id)

  teams <- sort(unique(c(games$home_team, games$away_team)))
  rating <- setNames(rep(ELO_MEAN, length(teams)), teams)
  history <- vector("list", nrow(games))
  current_season <- games$season[1]

  for (i in seq_len(nrow(games))) {
    g <- games[i, ]
    if (g$season != current_season) {   # new season: pull everyone partway back to the mean
      rating <- ELO_REGRESS * ELO_MEAN + (1 - ELO_REGRESS) * rating
      current_season <- g$season
    }
    h <- g$home_team; a <- g$away_team
    history[[i]] <- tibble(season = g$season, week = g$week, game_type = g$game_type,
                           team = c(h, a), elo_pre = c(rating[[h]], rating[[a]]))
    hfa <- if (identical(g$location, "Neutral")) 0 else ELO_HFA
    new <- elo_update(rating[[h]], rating[[a]], g$home_score, g$away_score, hfa = hfa)
    rating[[h]] <- new[["home"]]
    rating[[a]] <- new[["away"]]
  }
  list(ratings = tibble(team = names(rating), elo = unname(rating)),
       history = bind_rows(history))
}
