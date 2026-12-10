<p align="center"><img src="logo.svg" width="120" alt="nflinsight logo: a football whose laces form a rising bar chart"></p>

<h1 align="center">nflinsight</h1>

<p align="center"><a href="https://nflinsight.github.io"><b>Visit the site → nflinsight.github.io</b></a></p>

**nflinsight** is a free, interactive look at how every NFL team is really playing.

- **Compare teams** side by side, or pick one of this week's games, across offense, defense, passing, and record and schedule, with league ranks and z-scores for every measure.
- **League table:** all 32 teams, sortable by any stat and filterable by conference or division.
- **Playoff odds:** each team's chances of making the playoffs, winning its division, earning the #1 seed, and winning the Super Bowl, from 10,000 simulations of the rest of the season.
- **Charts:** offense vs defense for EPA, points, drive success and passing, for the full season or the last 4 games, plus every team's Elo rating over the season.

Stats include opponent-adjusted EPA, which takes the schedule out so you can see who's good and who's just had easy opponents.

Everything is calculated from [nflverse](https://github.com/nflverse)'s open play-by-play data and updated weekly during the season. Stats are our own calculations; nflverse isn't affiliated with this site and isn't responsible for these numbers. For information and insight only; not betting advice. Not affiliated with the NFL.

## Special thanks

- To **Sebastian Carl** and **Ben Baldwin** for [nflfastR](https://github.com/nflverse/nflfastR), the play-by-play data and EPA models behind nearly every number here
- To **Lee Sharpe** for curating the game and schedule data, and for the offense-vs-defense chart style that inspired our Charts tab
- To **Tan Ho** and **Sebastian Carl** for [nflreadr](https://github.com/nflverse/nflreadr), which makes the data easy to load
- To **Lee Sharpe** and **Sebastian Carl** for [nflseedR](https://github.com/nflverse/nflseedR), which runs our playoff simulations and NFL tiebreakers
- To **FiveThirtyEight**, whose published NFL Elo method our ratings follow
- And to the original nflscrapR team, **Maksim Horowitz**, **Ron Yurko**, and **Samuel Ventura**, whose work opened up public NFL research

## The code

Every number on the site comes from the R code in this repository, using only nflverse's open data. You're welcome to use it in your own analyses.

| File | What it calculates |
|---|---|
| `R/team_efficiency.R` | EPA per play, pass and rush EPA, success rate, points per game |
| `R/passing.R` | NFL passer rating, EPA per dropback, CPOE |
| `R/drive_success.R` | Drive success rate |
| `R/opponent_adjust.R` | Opponent-adjusted EPA per play (season and last 4 games) |
| `R/elo.R` | Elo ratings (FiveThirtyEight's published method, from 1999) |
| `R/schedule_strength.R` | Win %, strength of schedule, strength of victory, record vs the spread |
| `R/playoff_odds.R` | Playoff odds from nflseedR simulations |
| `scripts/build_site_data.R` | Runs everything and writes `data/site_data.json` |

To rebuild the data yourself, install the packages and run from the top folder:

```r
install.packages(c("dplyr", "tidyr", "jsonlite", "nflreadr", "nflseedR", "future"))
```

```sh
Rscript scripts/build_site_data.R 2026
```

It takes about a minute, most of it simulating the rest of the season 10,000 times.
