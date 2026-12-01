
# Swing Decisions in Baseball

![R](https://img.shields.io/badge/Language-R-276DC3?logo=r&logoColor=white)
![Statcast](https://img.shields.io/badge/Data-MLB%20Statcast-red)
![GAM](https://img.shields.io/badge/Model-Generalized%20Additive%20Models-blue)
![Sport](https://img.shields.io/badge/Sport-Baseball-green)

## Project Overview

Which Major League Baseball hitters make the best decisions at the plate, independent of the actual outcome of their swing?

Traditional batting statistics often combine plate discipline, contact ability, and outcome variability. This project develops a run-value-based metric that isolates swing and take decision-making by estimating the expected value of each action given the pitch location and ball-strike count.

Using over 700,000 pitches from the 2025 MLB season, we construct statistical models to evaluate individual pitch decisions, rank hitters, and identify opportunities for improving plate discipline.

## Key Findings

- Kyle Tucker ranked first among qualified hitters, generating an estimated **20.2 runs above average** through his swing and take decisions.
- Javier Báez ranked last, losing an estimated **22.1 runs** relative to average decision-making.
- The decision-making metric achieved a **0.88 split-half reliability**, indicating strong within-season consistency.
- Traditional chase rate and zone swing rate explained approximately **85% of the variation** in decision-making scores.
- Incorporating count-specific run values provides additional insight into the cost of individual decisions, particularly in two-strike situations.

## Data

Pitch-level tracking data was collected from [Baseball Savant](https://baseballsavant.mlb.com/) using the `sabRmetrics` R package.

| Dataset Characteristic | Value |
|---|---:|
| Season | 2025 |
| Qualifying Pitches | 704,233 |
| Swings | 336,832 |
| Takes | 367,401 |
| Unique Hitters | 672 |
| Minimum Pitches for Leaderboard | 1,000 |

Key variables include pitch location, batter handedness, strike zone dimensions, ball-strike count, pitch outcome, and change in run expectancy.

## Methodology

### 1. Data Preparation

- Remove pitches that do not represent conventional swing or take decisions.
- Classify each pitch as a swing or take.
- Normalize vertical pitch location relative to each hitter's individual strike zone.
- Construct count-specific and handedness-specific features.
- Remove pitches in extreme locations that provide limited decision-making information.

### 2. Statistical Modeling

Three Generalized Additive Models (GAMs) are fitted using the `mgcv` package.

| Model | Purpose |
|---|---|
| Called Strike Probability | Estimate the probability of a called strike if a pitch is taken |
| Expected Swing Run Value | Estimate the expected value of swinging based on count and location |
| Swing Probability | Estimate how likely an average MLB hitter is to swing in the same situation |

These models produce smooth, nonlinear surfaces across pitch locations rather than relying on rigid strike zone boundaries.

### 3. Expected Run Value

The expected value of taking a pitch is calculated by weighting the count-specific run values of a ball and called strike by their estimated probabilities.

$$
RV_{take} = P(strike) \cdot RV_{strike} + (1-P(strike)) \cdot RV_{ball}
$$

The expected value of swinging is estimated using the swing run value model.

Comparing these two expected values identifies the model's preferred action for each pitch.

### 4. Decision Runs Above Expected

The primary metric, Decision Runs Above Expected (Decision RAE), measures the value of a hitter's decision relative to the expected behavior of an average MLB hitter facing the same pitch.

$$
DecisionRAE = (Swing - P(Swing)) \cdot (RV_{swing} - RV_{take})
$$

Where:

- `Swing` is 1 if the hitter swings and 0 if the hitter takes.
- `P(Swing)` is the estimated league-average swing probability.
- `RV_swing` is the expected run value of swinging.
- `RV_take` is the expected run value of taking.

Positive values indicate above-average decision-making, while negative values indicate below-average decision-making.

Player-level scores are calculated both per 100 pitches and cumulatively across the season. Three-ball, zero-strike counts are excluded from the final scoring.

## Results

### Top Five Decision-Makers — 2025

| Rank | Player | Runs Above Expected / 100 Pitches | Total Runs Above Expected |
|---:|---|---:|---:|
| 1 | Kyle Tucker | +0.893 | +20.18 |
| 2 | George Springer | +0.747 | +16.90 |
| 3 | Taylor Walls | +0.735 | +9.16 |
| 4 | Gleyber Torres | +0.714 | +18.64 |
| 5 | Ronald Acuña Jr. | +0.683 | +11.72 |

*Rankings include hitters with at least 1,000 qualifying scored pitches.*

### Metric Reliability

Split-half reliability is evaluated using randomly divided pitch samples and the Spearman–Brown correction.

| Metric | Reliability |
|---|---:|
| Decision RAE | 0.88 |
| Chase Rate | 0.92 |
| Two-Strike Decision RAE | 0.77 |
| Pre-Two-Strike Decision RAE | 0.87 |

### Decision Maps

The fitted models generate spatial decision maps that visualize where swinging or taking produces the greater expected run value.

These maps illustrate how optimal swing decisions change across ball-strike counts and how the consequences of poor decisions increase in deeper counts.

### Two-Strike Decision Analysis

Two-strike situations demonstrate an important advantage of the proposed metric over traditional chase rate.

For example, Jeff McNeil recorded a higher chase rate than Joey Bart but generated substantially more value through his two-strike decisions. This illustrates how weighting decisions by their expected consequences can reveal differences that traditional plate discipline statistics overlook.

## Tools & Technologies

| Tool | Application |
|---|---|
| R | Statistical computing and analysis |
| sabRmetrics | Statcast data acquisition |
| mgcv | Generalized Additive Modeling |
| dplyr / tidyr | Data cleaning and feature engineering |
| ggplot2 | Spatial visualization and decision maps |
| knitr | Statistical reporting |

## Practical Applications

- **Player Evaluation:** Identify hitters with strong decision-making independent of observed contact outcomes.
- **Scouting:** Identify players whose plate discipline may be undervalued by traditional statistics.
- **Player Development:** Diagnose specific pitch locations and counts where hitters make costly decisions.
- **Game Strategy:** Visualize context-dependent swing and take opportunities.

## Limitations

- Expected run values are based on league-wide behavior rather than individualized hitting ability.
- The models do not explicitly account for every contextual factor, such as pitch type or velocity.
- Reliability is evaluated within a single season rather than across multiple seasons.
- The proposed metric overlaps substantially with existing plate discipline statistics.

## Conclusion

Decision Runs Above Expected provides a context-aware approach to evaluating hitter decision-making. By weighting swing and take choices according to their expected run value, the metric captures nuances of plate discipline that conventional swing and chase rates may overlook.

The metric is best used as a complementary tool alongside existing player evaluation statistics.

## Contributors

- Noah Saivetz
- Ben Schweitzer
- Austin Reeves
- Charles Frank

---

*Completed as part of STAT 441 at the University of Wisconsin–Madison.*
