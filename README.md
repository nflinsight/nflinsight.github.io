<p align="center"><img src="images/readme_banner.png" width="700" alt="nflinsight, NFL Team Analytics: a blue lowercase n and i, with a football as the dot on the i"></p>

<p align="center"><a href="https://nflinsight.github.io"><b>Visit the site → nflinsight.github.io</b></a></p>

**nflinsight** is a free, interactive look at how every NFL team is really playing.

- **Compare teams** side by side, or pick one of this week's games, across offense, defense, passing, rushing, and record and schedule, with league ranks and z-scores for every measure.
- **League table:** all 32 teams, sortable by any stat and filterable by conference or division.
- **Playoff odds:** each team's chances of making the playoffs, winning its division, earning the #1 seed, and winning the Super Bowl, from 10,000 simulations of the rest of the season.
- **Charts:** offense vs defense for EPA, points, drive success, passing and pressure (pass rush vs pass protection), for the full season or the last 4 games, plus every team's Elo rating over the season.

One measure, opponent-adjusted EPA, accounts for how good each team's opponents were, so you can see who's good and who's just had easy games. Other stats are raw.

Everything is calculated from [nflverse](https://github.com/nflverse)'s open play-by-play data and updated weekly during the season. Stats are our own calculations; nflverse isn't affiliated with this site and isn't responsible for these numbers. For information and insight only; not betting advice. Not affiliated with the NFL.

## Special thanks

- To **Sebastian Carl** and **Ben Baldwin** for [nflfastR](https://github.com/nflverse/nflfastR), the play-by-play data and EPA models behind nearly every number here
- To **Lee Sharpe** for curating the game and schedule data, and for the offense-vs-defense chart style that inspired our Charts tab
- To **Pro Football Reference** for its pressure charting, and to nflverse's [nflverse-pfr](https://github.com/nflverse/nflverse-pfr) for publishing it
- To **Tan Ho** and **Sebastian Carl** for [nflreadr](https://github.com/nflverse/nflreadr), which makes the data easy to load
- To **Lee Sharpe** and **Sebastian Carl** for [nflseedR](https://github.com/nflverse/nflseedR), which runs our playoff simulations and NFL tiebreakers
- To **FiveThirtyEight**, whose published NFL Elo method our ratings follow
- And to the original nflscrapR team, **Maksim Horowitz**, **Ron Yurko**, and **Samuel Ventura**, whose work opened up public NFL research

## The code

Every number on the site comes from the R code in this repository, using only nflverse's open data. You're welcome to use it in your own analyses.

| File | What it calculates |
|---|---|
| `R/team_efficiency.R` | EPA per play, pass and rush EPA, success rate, points per game |
| `R/passing.R` | NFL passer rating, EPA per dropback, CPOE, passing yards, TDs, interceptions, sacks |
| `R/rushing.R` | Rushing yards, TDs, yards per carry, rush success rate |
| `R/drive_success.R` | Drive success rate |
| `R/pressure.R` | Pressure rate allowed and generated (Pro Football Reference charting via nflverse) |
| `R/opponent_adjust.R` | Opponent-adjusted EPA per play (season and last 4 games) |
| `R/elo.R` | Elo ratings (FiveThirtyEight's published method, from 1999) |
| `R/schedule_strength.R` | Win %, strength of schedule, strength of victory, record vs the spread |
| `R/playoff_odds.R` | Playoff odds from nflseedR simulations |
| `scripts/build_site_data.R` | Runs everything and writes `data/site_data.json` (plus one file per week in `data/weeks/`) |

## How to reproduce

You can rebuild every number on the site on your own computer, using only free, open data.

**1. Get the code.** Click **Code → Download ZIP** at the top of this page and unzip it, or run:

```sh
git clone https://github.com/nflinsight/nflinsight.github.io.git
```

**2. Install R and the packages.** You need [R](https://cran.r-project.org) 4.1 or newer. Then, in R:

```r
install.packages(c("dplyr", "tidyr", "jsonlite", "nflreadr", "nflseedR", "future"))
```

`future` is optional. It runs the playoff simulations on several cores, which makes them faster.

**3. Build the data.** From the top folder of the repository:

```sh
Rscript scripts/build_site_data.R 2026
```

This downloads the season's play-by-play and schedules from nflverse, calculates every measure, and writes `data/site_data.json`. It takes about a minute, most of it simulating the rest of the season 10,000 times. By default it uses every week where all the games are final. Each run also saves a copy as `data/weeks/week_NN.json`, where NN is the upcoming week; the site's Week menu reads these. The weekly update also rebuilds the file for the week that just finished, to add its final scores. To build a look-back at an earlier week, add the last completed week before it. For example, `Rscript scripts/build_site_data.R 2026 10` writes `data/weeks/week_11.json`: the site as it stood going into Week 11, with Week 11's final scores. A look-back simulates playoff odds from that point, as if later games hadn't been played yet. Week 0 builds the Week 1 look-back (`data/weeks/week_01.json`): no games have been played yet, so team stats and records come from the previous full regular season, while starting Elo ratings (pulled a third of the way back to average over the offseason), playoff odds and matchups are the new season's.

**4. View the site.** Browsers won't load the data file from a page opened straight from your disk, so start a small local web server in the top folder:

```sh
python3 -m http.server 8000
```

Then open <http://localhost:8000>.

**Notes**

- **Same data, same numbers.** The playoff simulations use a fixed random seed (123), so running the same week twice gives identical odds.
- **Small differences can happen.** nflverse sometimes corrects past play-by-play, so a rebuild weeks later can differ slightly from what the site showed at the time.
- **Right after games.** If the play-by-play for a finished game hasn't been published yet, the script stops and names the missing games instead of building incomplete numbers. Try again a few hours later.
- **Using a single function.** You can load one file and use it in your own analysis, for example `source("R/elo.R")`. One exception: `R/opponent_adjust.R` uses a helper from `R/team_efficiency.R`, so load that file first. `playoff_odds()` takes the ratings from `R/elo.R` as its input.
