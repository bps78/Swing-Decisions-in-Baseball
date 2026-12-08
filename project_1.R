library(sabRmetrics)
df_2025 <- download_baseballsavant(start_date = "2025-03-18",
                                   end_date   = "2025-09-28")

df_final <-
  df_2025 |>
  dplyr::filter(
    !(description %in% c('automatic_ball', 'automatic_strike', 'hit_by_pitch',
                         'pitchout', 'missed_bunt', 'foul_bunt', 'bunt_foul_tip')),
    !(events %in% c('sac_bunt', 'sac_bunt_double_play', 'catcher_interf',
                    'hit_by_pitch', 'intent_walk', 'strikeout_double_play',
                    'truncated_pa', 'caught_stealing_2b', 'pickoff_1b')))

df_final <- 
  df_final|> 
  dplyr::select(batter_name, plate_x, plate_z, strike_zone_top, strike_zone_bottom, 
                balls, strikes, description, delta_run_exp, bat_side, bat_speed)

df_final <-
  df_final |>
  dplyr::filter(!is.na(plate_x), !is.na(plate_z), !is.na(strike_zone_top), !is.na(strike_zone_bottom), !is.na(balls), !is.na(strikes), !is.na(description), !is.na(delta_run_exp), !is.na(bat_side))

swing_desc <- c('swinging_strike', 'swinging_strike_blocked',
                'foul', 'foul_tip', 'hit_into_play')

df_final <-
  df_final |>
  dplyr::mutate(
    swing        = description %in% swing_desc,
    count        = factor(paste0(balls, '-', strikes)),
    bat_side     = factor(bat_side),
    plate_z_norm = (plate_z - strike_zone_bottom) /
      (strike_zone_top - strike_zone_bottom)
  )

df_final<-
  df_final |>
  dplyr::filter(
    dplyr::between(plate_z_norm, -1.5, 2.5),
    dplyr::between(plate_x, -3, 3)
  )

# Take model
takes <-
  df_final |>
  dplyr::filter(!swing) |>
  dplyr::mutate(called_strike = description == 'called_strike')

take_gam <- mgcv::bam(
  called_strike ~ bat_side + s(plate_x, plate_z_norm, by = bat_side, k = 60),
  data = takes, family = binomial, method = 'fREML', discrete = TRUE
)

count_rv <-
  takes |>
  dplyr::group_by(count, called_strike) |>
  dplyr::summarise(rv = mean(delta_run_exp, na.rm = TRUE), .groups = 'drop')

swings <- df_final |> dplyr::filter(swing)

swing_gam <- mgcv::bam(
  delta_run_exp ~ count + bat_side +
    te(plate_x, plate_z_norm, by = count),
  data = swings, method = 'fREML', discrete = TRUE
)

# ---------------------------------------------------------------
# Lookup tables: run value of a ball / strike in each count
# ---------------------------------------------------------------
rv_strike_tbl <-
  count_rv |>
  dplyr::filter(called_strike) |>
  dplyr::select(count, rv_strike = rv)

rv_ball_tbl <-
  count_rv |>
  dplyr::filter(!called_strike) |>
  dplyr::select(count, rv_ball = rv)

# ---------------------------------------------------------------
# League-average swing probability model
# ---------------------------------------------------------------
swing_prob_gam <- mgcv::bam(
  swing ~ count + bat_side + te(plate_x, plate_z_norm, by = count, k = c(7, 7)),
  data = df_final, family = binomial, method = 'fREML', discrete = TRUE
)

# ---------------------------------------------------------------
# Pitch-level predictions and decision values
# Outside the competitive region, a swing is valued as a strike
# (empirically, 1-0 swings below the zone averaged -0.050,
#  matching the 1-0 called-strike value of -0.050)
# ---------------------------------------------------------------
df_pred <-
  df_final |>
  dplyr::mutate(
    p_strike     = as.numeric(predict(take_gam, newdata = df_final, type = 'response')),
    rv_swing_gam = as.numeric(predict(swing_gam, newdata = df_final)),
    p_swing      = as.numeric(predict(swing_prob_gam, newdata = df_final, type = 'response')),
    in_region    = abs(plate_x) <= 1.5 &
      plate_z_norm >= -0.75 & plate_z_norm <= 1.75
  ) |>
  dplyr::left_join(rv_strike_tbl, by = 'count') |>
  dplyr::left_join(rv_ball_tbl,   by = 'count') |>
  dplyr::mutate(
    rv_swing       = dplyr::if_else(in_region, rv_swing_gam, rv_strike),
    rv_take        = p_strike * rv_strike + (1 - p_strike) * rv_ball,
    best_action    = dplyr::if_else(rv_swing > rv_take, 'swing', 'take'),
    decision_value = dplyr::if_else(swing, rv_swing - rv_take, rv_take - rv_swing),
    decision_rae   = (swing - p_swing) * (rv_swing - rv_take)   # vs. average hitter
  )

# ---------------------------------------------------------------
# Leaderboards (3-0 excluded: green-light decisions, thin data)
# ---------------------------------------------------------------
df_scored <- df_pred |> dplyr::filter(count != '3-0')

# Raw version (vs. opposite choice) -- kept for comparison
leaderboard <-
  df_scored |>
  dplyr::group_by(batter_name) |>
  dplyr::summarise(
    pitches         = dplyr::n(),
    decision_rv_100 = 100 * mean(decision_value),
    pct_correct     = mean((best_action == 'swing') == swing),
    chase_rate      = mean(swing[p_strike < 0.5]),
    zone_swing_rate = mean(swing[p_strike >= 0.5])
  ) |>
  dplyr::filter(pitches >= 1000) |>
  dplyr::arrange(dplyr::desc(decision_rv_100))

# Main metric: decision runs above average (pitch-mix adjusted)
leaderboard_adj <-
  df_scored |>
  dplyr::group_by(batter_name) |>
  dplyr::summarise(
    pitches          = dplyr::n(),
    decision_rae_100 = 100 * mean(decision_rae),
    decision_rae_tot = sum(decision_rae),
    dec_2k           = 100 * mean(decision_rae[strikes == 2]),
    dec_pre2k        = 100 * mean(decision_rae[strikes < 2]),
    chase_rate       = mean(swing[p_strike < 0.5]),
    zone_swing_rate  = mean(swing[p_strike >= 0.5])
  ) |>
  dplyr::filter(pitches >= 1000) |>
  dplyr::arrange(dplyr::desc(decision_rae_100))

# ---------------------------------------------------------------
# Validation 1: rank changes from the pitch-mix adjustment
# ---------------------------------------------------------------
rank_compare <-
  leaderboard |>
  dplyr::mutate(rank_raw = dplyr::row_number()) |>
  dplyr::select(batter_name, rank_raw) |>
  dplyr::inner_join(
    leaderboard_adj |>
      dplyr::mutate(rank_adj = dplyr::row_number()) |>
      dplyr::select(batter_name, rank_adj),
    by = 'batter_name'
  ) |>
  dplyr::mutate(change = rank_raw - rank_adj) |>
  dplyr::arrange(dplyr::desc(abs(change)))

# ---------------------------------------------------------------
# Validation 2: relationship to chase rate / zone swing rate
# ---------------------------------------------------------------
cor(leaderboard_adj$decision_rae_100, leaderboard_adj$chase_rate)
cor(leaderboard_adj$decision_rae_100, leaderboard_adj$zone_swing_rate)

rates_lm <- lm(decision_rae_100 ~ chase_rate + zone_swing_rate, data = leaderboard_adj)
summary(rates_lm)

leaderboard_adj <-
  leaderboard_adj |>
  dplyr::mutate(resid = residuals(rates_lm))

# ---------------------------------------------------------------
# Diagnostics (run as needed)
# ---------------------------------------------------------------
mgcv::k.check(take_gam); mgcv::k.check(swing_gam); mgcv::k.check(swing_prob_gam)
table(df_pred$in_region, df_pred$swing)
mean(df_pred$decision_rae)    # should be ~0
head(leaderboard_adj, 15); tail(leaderboard_adj, 15)
head(rank_compare, 15)
leaderboard_adj |> dplyr::arrange(dplyr::desc(abs(resid))) |> head(10)


# ---------------------------------------------------------------
# Decision Heatmap (run as needed)
# ---------------------------------------------------------------
library(dplyr)
library(ggplot2)

# Pick the situation you want to visualize
count_to_plot <- "0-0"
side_to_plot  <- "R"

decision_grid <-
  expand.grid(
    plate_x = seq(-1.5, 1.5, length.out = 120),
    plate_z_norm = seq(-0.75, 1.75, length.out = 120),
    count = factor(count_to_plot, levels = levels(df_final$count)),
    bat_side = factor(side_to_plot, levels = levels(df_final$bat_side))
  )


decision_grid <-
  decision_grid |>
  mutate(
    rv_swing = as.numeric(
      predict(swing_gam, newdata = decision_grid)
    ),
    
    p_strike = as.numeric(
      predict(take_gam, newdata = decision_grid, type = "response")
    )
  )

rv_strike_plot <-
  rv_strike_tbl |>
  filter(count == count_to_plot) |>
  pull(rv_strike)

rv_ball_plot <-
  rv_ball_tbl |>
  filter(count == count_to_plot) |>
  pull(rv_ball)


decision_grid <-
  decision_grid |>
  mutate(
    rv_take =
      p_strike * rv_strike_plot +
      (1 - p_strike) * rv_ball_plot,
    
    swing_advantage =
      rv_swing - rv_take
  )


ggplot(
  decision_grid,
  aes(
    x = plate_x,
    y = plate_z_norm,
    fill = swing_advantage
  )
) +
  geom_raster() +
  geom_contour(
    aes(z = swing_advantage),
    breaks = 0,
    linewidth = 1
  ) +
  coord_fixed() +
  scale_fill_gradient2(
    midpoint = 0,
    limits = c(-0.75, 0.5),
    name = "Swing RV - Take RV"
  ) +
  labs(
    title = paste("Swing vs. Take Decision Map:", count_to_plot, "Count"),
    subtitle = paste(side_to_plot, "Handed Hitters"),
    x = "Horizontal Pitch Location",
    y = "Normalized Vertical Pitch Location"
  ) +
  theme_minimal()

# -----------------------------------
# Player decision heatmap
# -----------------------------------
player_name <- "Báez, Javier"

player_map <-
  df_pred |>
  filter(
    batter_name == player_name,
    count != "3-0",
    between(plate_x, -1.5, 1.5),
    between(plate_z_norm, -0.75, 1.75)
  ) |>
  mutate(
    x_bin = floor(plate_x / 0.15) * 0.15,
    z_bin = floor(plate_z_norm / 0.15) * 0.15
  ) |>
  group_by(x_bin, z_bin) |>
  summarise(
    mean_decision = mean(decision_value, na.rm = TRUE),
    n = n(),
    .groups = "drop"
  ) |>
  filter(n >= 3)

ggplot(
  player_map,
  aes(
    x = x_bin,
    y = z_bin,
    fill = mean_decision
  )
) +
  geom_tile(width = 0.15, height = 0.15) +
  coord_fixed(
    xlim = c(-1.5, 1.5),
    ylim = c(-0.75, 1.75)
  ) +
  scale_fill_gradient2(
    midpoint = 0,
    name = "Decision Value"
  ) +
  labs(
    title = paste("Decision Quality by Pitch Location:", player_name),
    subtitle = "Positive = better decision, Negative = worse decision",
    x = "Horizontal Pitch Location",
    y = "Normalized Vertical Location"
  ) +
  theme_minimal()

