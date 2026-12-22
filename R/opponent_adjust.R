# opponent_adjust.R — opponent-adjusted EPA per play (season and last 4 games)
#
# Raw EPA doesn't know who a team played. Here every game's offensive EPA per play is
# explained as:
#
#   league average + offense strength + opposing defense strength + home field
#
# and all 32 offenses and 32 defenses are solved at once by weighted least squares
# (weight = plays), the same idea as SRS-style ratings. A team's adjusted number is
# its expected EPA per play against a league-average opponent at a neutral site.

library(dplyr)

#' Opponent-adjusted EPA per play for every team
#'
#' @param plays Output of efficiency_plays() (pass and rush plays with EPA, scrambles as passes)
#' @return One row per team: adj_off_epa, adj_def_epa (season) and
#'   adj_off_l4, adj_def_l4 (each team's last 4 games, judged against
#'   full-season opponent ratings)
opponent_adjusted_epa <- function(plays) {
  gp <- plays |>
    group_by(game_id, week, posteam, defteam, home_team) |>
    summarise(epa_sum = sum(epa), plays = n(), .groups = "drop") |>
    mutate(epa = epa_sum / plays,
           home = as.integer(posteam == home_team),
           off = factor(posteam),
           def = factor(defteam, levels = levels(factor(posteam))))

  # Sum-to-zero team effects: the intercept is the league average
  fit <- lm(epa ~ off + def + home, data = gp, weights = plays,
            contrasts = list(off = "contr.sum", def = "contr.sum"))
  cf <- coef(fit)
  teams <- levels(gp$off)
  k <- length(teams)
  # In the first weeks too few teams have met for the ratings to be solved: lm() then leaves
  # some effects NA and the others depend on which ones it dropped, so report none of them
  if (anyNA(cf)) {
    return(tibble(team = teams, adj_off_epa = NA_real_, adj_def_epa = NA_real_,
                  adj_off_l4 = NA_real_, adj_def_l4 = NA_real_))
  }
  effects <- function(prefix) {
    e <- cf[paste0(prefix, seq_len(k - 1))]
    c(e, -sum(e))   # the last team's effect is minus the sum of the others
  }
  off_eff <- setNames(effects("off"), teams)
  def_eff <- setNames(effects("def"), teams)
  hfa <- cf[["home"]]
  neutral_avg <- cf[["(Intercept)"]] + hfa / 2

  # Game by game: remove the opponent's season rating and home field. The play-weighted
  # season mean of these equals the fitted rating exactly; the last-4 version averages
  # each team's 4 most recent games the same way.
  gp <- gp |>
    mutate(off_game = epa - def_eff[as.character(defteam)] - hfa * (home - 0.5),
           def_game = epa - off_eff[as.character(posteam)] - hfa * (home - 0.5))
  wmean <- function(x, w) sum(x * w) / sum(w)
  last4 <- function(side, col) {
    gp |> group_by(team = as.character(.data[[side]])) |>
      filter(dense_rank(desc(week)) <= 4) |>
      summarise(v = wmean(.data[[col]], plays), .groups = "drop")
  }

  tibble(team = teams, adj_off_epa = neutral_avg + off_eff, adj_def_epa = neutral_avg + def_eff) |>
    inner_join(last4("posteam", "off_game") |> rename(adj_off_l4 = v), by = "team") |>
    inner_join(last4("defteam", "def_game") |> rename(adj_def_l4 = v), by = "team")
}
