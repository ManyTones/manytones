# =============================================================================
# discrete_helpers.R
# Shared helper functions for the ManyTones RQ1 analyses (scripts 02-05)
# =============================================================================
#
# WHY THIS FILE EXISTS
# --------------------
# Several analysis scripts need the same building blocks: the same
# interval coding of slider responses, the same model specification, the same
# posterior predictive checks and the same hypothesis contrasts. Copying this
# code between scripts has led to inconsistencies in the past (different
# credible-interval quantiles, different priors, different contrast
# definitions). Every script now sources this one file instead:
#
#     source(file.path(find_dir("R"), "discrete_helpers.R"))
#
# (find_dir() is defined in each script's setup chunk; it is repeated at the
# end of this file so that the helpers also work when sourced on their own.)
#
# THE STANDARD MODEL: A DISCRETE GAUSSIAN WITH A RESIDUAL SCALE BY PARTICIPANT
# ---------------------------------------------------------------------------
# Participants respond on a slider with 21 positions, from 100 to 200 Hz in
# 5 Hz steps. We assume that each listener forms a continuous pitch percept
# (in semitones, ST, relative to 150 Hz) and that the slider records the
# position whose +-2.5 Hz interval contains this percept. The likelihood of a
# response is therefore the probability that a Gaussian percept falls inside
# the interval of the chosen position:
#
#     P(response = position k) = Phi((upper_k - mu) / sigma) - Phi((lower_k - mu) / sigma)
#
# At the two ends of the slider the interval is open: a percept below 102.5 Hz
# can only be recorded as 100 Hz, a percept above 197.5 Hz only as 200 Hz.
#
# In brms this is an interval-censored Gaussian ("cens(censored, y2)") that
# combines two kinds of censoring:
#   * interval censoring for the inner positions (the discreteness of the slider)
#   * left / right censoring for the two end positions (the bounds of the slider)
# This is exactly the likelihood of a Gaussian rounded to the nearest slider
# position, so no custom brms family is needed.
#
# The residual scale sigma varies by participant:
#
#     log(sigma) ~ 1 + (1 | participantID)
#
# Participants differ strongly in how consistently they use the slider (some
# leave it at the midpoint on almost every trial, others spread their
# responses widely). A continuous likelihood cannot estimate such
# participant-specific scales: for a participant with (almost) only midpoint
# responses, the density of the data grows without bound as sigma -> 0, and the
# model does not converge. The discrete likelihood is a probability and can
# never exceed 1, so the likelihood stays bounded and sigma stays estimable.
#
# Sensitivity analysis: the continuous Student-t model (nu = 4) of the original
# analysis. Pre-registered fallback if the standard model fails: a cumulative
# probit model on the 21 slider positions (see the end of this file).
#
# CONTENTS
#   1. Slider constants and unit conversions
#   2. Interval coding of responses
#   3. Model specification: formula and priors
#   4. Fitting wrapper (with caching and timing)
#   5. Sampling diagnostics
#   6. Leave-one-out cross-validation on the slider scale
#   7. Posterior predictive checks on the slider grid
#   8. Directional hypotheses (RQ1.1)
#   9. Psychoacoustic benchmark (weighted time-average model)
#  10. Fallback: cumulative probit model
#  11. Utilities
#  12. Simulating the critical contrast (sample-size and design analyses)
# =============================================================================


# -----------------------------------------------------------------------------
# 1. SLIDER CONSTANTS AND UNIT CONVERSIONS
# -----------------------------------------------------------------------------

# Baseline f0 of the stimuli (Hz). All responses and perturbations are
# expressed in semitones relative to this value.
f0_baseline <- 150

# Slider: 21 positions from 100 to 200 Hz in 5 Hz steps.
slider_min_hz  <- 100
slider_max_hz  <- 200
slider_step_hz <- 5
slider_hz      <- seq(slider_min_hz, slider_max_hz, by = slider_step_hz)

# Hz -> semitones relative to the baseline, and back.
st <- function(f, ref = f0_baseline) 12 * log2(f / ref)
hz <- function(y_st, ref = f0_baseline) ref * 2^(y_st / 12)

# Half a slider step at the midpoint, in ST (about 0.29 ST). A response counts
# as a "midpoint response" if it lies within this distance of 0 ST.
half_step_st <- st(f0_baseline + slider_step_hz / 2)

# The two ends of the slider in ST: -7.02 ST (100 Hz) and +4.98 ST (200 Hz).
# Note that the scale is asymmetric around the baseline in semitones,
# because the slider is linear in Hz.
slider_range_st <- st(c(slider_min_hz, slider_max_hz))


# -----------------------------------------------------------------------------
# 2. INTERVAL CODING OF RESPONSES
# -----------------------------------------------------------------------------

#' Add the interval bounds and censoring codes needed by the discrete model.
#'
#' The interval of each slider position is +-2.5 Hz around it, converted to
#' semitones. Because the slider is linear in Hz but the model works in ST,
#' the intervals are computed in Hz first and then converted: the interval
#' widths in ST therefore differ slightly along the scale (about 0.58 ST
#' near 100 Hz, 0.43 ST near 200 Hz). Taking "+- half a step" directly on the
#' ST scale would be slightly wrong.
#'
#' brms expects the following coding (see ?brms::addition-terms):
#'   censored = "interval": the response lies between y_cens and y_hi
#'   censored = "left":     the response lies below y_cens (lowest position)
#'   censored = "right":    the response lies above y_cens (highest position)
#' For "left", y_cens is therefore the UPPER edge of the lowest position
#' (102.5 Hz); for "right" and "interval", y_cens is the LOWER edge.
#' y_hi is only used for interval-censored rows, but it is filled for all rows:
#' brms drops rows with missing values in any variable of the formula, and an
#' NA in y_hi could silently remove the censored end-point responses.
#'
#' @param df      data frame with the slider response in Hz
#' @param resp_hz name of the column holding the response in Hz
#' @return df with the added columns y_lo, y_hi, censored, y_cens, slider_pos
add_slider_intervals <- function(df, resp_hz = "response_f") {
  r <- df[[resp_hz]]

  # Sanity check: every response must be one of the 21 slider positions.
  off_grid <- sum(!r %in% slider_hz, na.rm = TRUE)
  if (off_grid > 0) {
    stop(off_grid, " responses are not on the 5 Hz slider grid (",
         slider_min_hz, "-", slider_max_hz, " Hz). Check the data cleaning.")
  }

  df$y_lo <- st(r - slider_step_hz / 2)
  df$y_hi <- st(r + slider_step_hz / 2)
  df$censored <- dplyr::case_when(
    r <= slider_min_hz ~ "left",    # lowest position: percept anywhere below 102.5 Hz
    r >= slider_max_hz ~ "right",   # highest position: percept anywhere above 197.5 Hz
    TRUE               ~ "interval" # inner positions: percept within +-2.5 Hz
  )
  df$y_cens <- ifelse(df$censored == "left", df$y_hi, df$y_lo)

  # Position index 1-21, used for posterior predictive checks and for the
  # cumulative probit fallback.
  df$slider_pos <- as.integer(round((r - slider_min_hz) / slider_step_hz)) + 1L
  df
}

#' Map continuous values in ST onto the slider grid.
#'
#' brms' posterior_predict() returns draws of the continuous latent percept;
#' it does not apply the censoring. Before simulated responses are compared
#' with observed responses, they are therefore mapped onto the nearest slider
#' position (rounding in Hz) and clipped at the two ends, exactly as the slider
#' would record them. This is used for both the discrete and the continuous
#' models, so that all models are checked on the scale of the data.
#'
#' @param y_st numeric vector or matrix of values in ST
#' @return values of the same shape, in ST, restricted to the 21 slider positions
to_slider <- function(y_st) {
  pos <- pmin(pmax(round((hz(y_st) - slider_min_hz) / slider_step_hz), 0),
              length(slider_hz) - 1)
  out <- st(slider_min_hz + slider_step_hz * pos)
  if (is.matrix(y_st)) dim(out) <- dim(y_st)
  out
}

#' Share of responses at each of the 21 slider positions.
#' @param y_st vector of responses in ST (on the slider grid)
position_share <- function(y_st) {
  pos <- round((hz(y_st) - slider_min_hz) / slider_step_hz)
  tabulate(pos + 1, nbins = length(slider_hz)) / length(y_st)
}


# -----------------------------------------------------------------------------
# 3. MODEL SPECIFICATION: FORMULA AND PRIORS
# -----------------------------------------------------------------------------

#' Build the formula of the standard discrete model from a mean structure.
#'
#' The mean structure (population-level effects and by-participant random
#' effects of the candidate models M1-M4) is passed as the right-hand side of a
#' formula, e.g. "delta_t * delta_f_raw_st + (delta_t * delta_f_raw_st | participantID)".
#' The response is replaced by the censored interval coding, and a
#' distributional term for sigma is added.
#'
#' log(sigma) varies by participant only. Varying it additionally by
#' condition (delta_f x delta_t) or by language would be possible but was
#' ruled out to keep the model feasible for the full data set.
#'
#' @param rhs character string: right-hand side of the mean formula
#' @param sigma_by_participant TRUE for the standard model; FALSE gives a
#'   common sigma (only used for checks)
#' @param group name of the participant identifier
discrete_formula <- function(rhs, sigma_by_participant = TRUE,
                             group = "participantID") {
  f_mu <- stats::as.formula(paste("y_cens | cens(censored, y_hi) ~", rhs))
  if (sigma_by_participant) {
    f_sigma <- stats::as.formula(paste0("sigma ~ 1 + (1 | ", group, ")"))
    brms::bf(f_mu, f_sigma)
  } else {
    brms::bf(f_mu)
  }
}

#' Priors for the participant-specific residual scale.
#'
#' brms models sigma on the log scale when it has its own formula, so the two
#' priors below are on log(sigma), with sigma in ST.
#'
#' (1) Intercept of log(sigma): normal(0, 1)
#'     This places the typical participant's residual SD at a median of
#'     exp(0) = 1 ST, with a 95% prior interval from exp(-1.96) = 0.14 ST to
#'     exp(1.96) = 7.1 ST. Both ends follow from the geometry of the slider:
#'       * Lower end: one slider step at the midpoint is 0.57 ST. A listener
#'         whose percept varies by less than about a quarter of a step
#'         (0.14 ST) lands on the same slider position on virtually every
#'         trial; smaller values cannot be distinguished in the data, so the
#'         prior does not need to extend much further down.
#'       * Upper end: the slider spans -7.0 to +5.0 ST. A residual SD of about
#'         7 ST would spread responses over the entire slider irrespective of
#'         the stimulus, i.e. random responding. Larger values are not
#'         meaningful for this response scale.
#'     Check against the pilot (not the source of the prior): participants'
#'     raw response SDs range from 0.11 to 1.58 ST (median 0.55 ST), well
#'     inside the prior interval.
#'
#' (2) Between-participant SD of log(sigma): half-normal(0, 1)
#'     (a normal(0, 1) prior on a parameter that brms bounds at 0).
#'     The prior median is 0.67 and 95% of its mass lies below 1.96. On the
#'     log scale, an SD of s means that participants 2 SD apart differ in
#'     their residual SD by a factor of exp(4 * s):
#'       * at the prior median (0.67), by a factor of about 15;
#'       * at the 95% bound (1.96), by a factor of about 2500, far more than
#'         the slider can express (the ratio of the widest to the narrowest
#'         meaningful sigma above is about 50).
#'     The prior thus comfortably allows the large differences we expect
#'     (a factor of 14.5 between the most and least variable participants
#'     in the pilot; the pilot's SD of log response SDs is 0.59), while ruling
#'     out absurd values.
#'
#' Earlier drafts used normal(0, 1.5) and cauchy(0, 1). They are wider than
#' the slider can express (the upper 95% bound of normal(0, 1.5) is 19 ST;
#' the 95% quantile of a half-Cauchy(0, 1) is 12.7, i.e. a factor of e^51
#' between participants). The data are informative enough that the choice
#' should matter little, but the priors above can be justified directly from
#' the response scale.
#'
#' NOTE: changing these priors means that cached fits made with the earlier
#' priors are refitted (file_refit = "on_change").
priors_sigma_by_participant <- function() {
  c(brms::prior(normal(0, 1), class = "Intercept", dpar = "sigma"),
    brms::prior(normal(0, 1), class = "sd",        dpar = "sigma"))
}

#' Combine the priors of a mean structure with the sigma priors.
#'
#' The priors for the mean structure (population-level effects, random-effect
#' SDs, correlations, intercept) are defined in script 04 and are the same for
#' the discrete and the continuous models. A common prior on "sigma" (used by
#' the continuous Student-t model) is removed, because sigma is now modelled
#' by its own formula.
#'
#' @param mean_priors brmsprior object of the mean structure
discrete_priors <- function(mean_priors, sigma_by_participant = TRUE) {
  if (!sigma_by_participant) return(mean_priors)
  c(mean_priors[mean_priors$class != "sigma", ], priors_sigma_by_participant())
}


# -----------------------------------------------------------------------------
# 4. FITTING WRAPPER (WITH CACHING AND TIMING)
# -----------------------------------------------------------------------------

#' Fit (or load) a discrete model and record its fitting time.
#'
#' Caching: fits are stored in model_dir/file_name.rds. With
#' file_refit = "on_change", brms only refits if the data, formula, priors or
#' Stan code have changed; otherwise it loads the stored fit within seconds.
#'
#' Timing: the wall-clock time of the call (including compilation) is stored
#' in model_dir/file_name_timing.rds. Because a cached fit loads in seconds,
#' a stored time is only overwritten if the call took longer than one minute,
#' i.e. if the model was actually refitted.
#'
#' Sampler settings:
#'   * init = 0: all chains start at sigma = 1 ST (log sigma = 0) and at a
#'     population mean of 0. With random initial values, the interval of an
#'     observation can lie so far in the tail that its probability is
#'     numerically 0 (log = -Inf), and the chain fails to start.
#'   * threads: within-chain parallelisation (reduce_sum). The Stan code
#'     differs with and without threading, so the number of threads is a
#'     fixed argument rather than derived from the machine; a value that
#'     changes between computers could trigger unnecessary refits.
#'   * save_pars(all = TRUE): needed for moment matching in LOO if Pareto k
#'     values are high.
#'   * brm() evaluates some arguments in a different environment (where, e.g.,
#'     `file` would resolve to base::file()), so all arguments are passed as
#'     evaluated values via do.call().
#'
#' @param formula   brmsformula, usually from discrete_formula()
#' @param data      data frame with the columns from add_slider_intervals()
#' @param prior     brmsprior, usually from discrete_priors()
#' @param file_name name of the cache file (without .rds)
#' @param model_dir folder for cached fits
#' @param threads   threads per chain
#' @param add_loo   compute and store PSIS-LOO in the model file
#' @param ...       further arguments passed to brm() (e.g. iter, control)
fit_discrete <- function(formula, data, prior, file_name, model_dir,
                         threads = 2, add_loo = TRUE, ...) {
  model_file  <- file.path(model_dir, file_name)
  timing_file <- paste0(model_file, "_timing.rds")

  args <- utils::modifyList(
    list(formula    = formula,
         data       = data,
         family     = stats::gaussian(),
         prior      = prior,
         file       = model_file,
         file_refit = "on_change",
         seed       = 123,
         chains     = 4,
         iter       = 4000,
         warmup     = 2000,
         init       = 0,
         threads    = brms::threading(threads),
         save_pars  = brms::save_pars(all = TRUE),
         control    = list(adapt_delta = 0.9, max_treedepth = 12)),
    list(...)
  )

  t0  <- Sys.time()
  fit <- do.call(brms::brm, args)
  wall <- as.numeric(difftime(Sys.time(), t0, units = "mins"))

  if (!file.exists(timing_file) || wall > 1) {
    saveRDS(list(wall_min = wall, threads = threads, date = Sys.time()), timing_file)
  }

  # LOO is stored inside the model file after the first computation
  if (add_loo) fit <- brms::add_criterion(fit, "loo")
  fit
}

#' Stored wall-clock time (minutes) of a fit made with fit_discrete().
read_fit_time <- function(file_name, model_dir) {
  f <- file.path(model_dir, paste0(file_name, "_timing.rds"))
  if (file.exists(f)) readRDS(f)$wall_min else NA_real_
}


# -----------------------------------------------------------------------------
# 5. SAMPLING DIAGNOSTICS
# -----------------------------------------------------------------------------

#' Lowest E-BFMI across chains.
#' E-BFMI (energy Bayesian fraction of missing information) below about 0.3
#' indicates that the sampler explores the posterior's tails poorly, often a
#' sign of a funnel-shaped posterior (e.g. in hierarchical scale parameters).
ebfmi_min <- function(fit) {
  brms::nuts_params(fit) |>
    dplyr::filter(Parameter == "energy__") |>
    dplyr::arrange(Chain, Iteration) |>
    dplyr::group_by(Chain) |>
    dplyr::summarise(bfmi = sum(diff(Value)^2) / sum((Value - mean(Value))^2),
                     .groups = "drop") |>
    dplyr::pull(bfmi) |>
    min()
}

#' Warmup and sampling time (minutes) of the slowest chain, as stored by Stan.
#' Returns NA if the brms version does not keep this information for fits made
#' with the cmdstanr backend.
chain_time_min <- function(fit) {
  tryCatch({
    et <- rstan::get_elapsed_time(fit$fit)   # chains x (warmup, sample), in seconds
    c(warmup = max(et[, 1]) / 60, sampling = max(et[, 2]) / 60)
  }, error = function(e) c(warmup = NA_real_, sampling = NA_real_))
}

#' One row of sampling diagnostics for a fitted model.
#'
#' Reported quantities and the usual thresholds:
#'   max R-hat        < 1.01   chains agree with each other
#'   min bulk ESS     > 400    enough effective draws for means and medians
#'   min tail ESS     > 400    enough effective draws for 95% intervals
#'   divergences      = 0      no regions the sampler cannot explore
#'   treedepth hits   few      sampler not limited by max_treedepth
#'   min E-BFMI       > 0.3    adequate exploration of the energy distribution
#'   steps/iteration           leapfrog steps per iteration: a measure of
#'                             sampling cost that does not depend on the
#'                             computer (fitting time ~ steps x cost of one
#'                             likelihood evaluation)
#' Non-centred random-effect parameters (z_), lp__ and lprior are excluded.
#'
#' @param max_treedepth the max_treedepth used for fitting
conv_diag <- function(fit, max_treedepth = 12) {
  vars <- posterior::variables(fit)
  vars <- vars[!grepl("^z_|^lp__|^lprior|^Intercept", vars)]
  dr <- posterior::summarise_draws(posterior::as_draws_df(fit, variable = vars),
                                   "rhat", "ess_bulk", "ess_tail")
  np <- brms::nuts_params(fit)
  ct <- chain_time_min(fit)
  tibble::tibble(
    `max R̂`                    = max(dr$rhat, na.rm = TRUE),
    `min bulk ESS`             = min(dr$ess_bulk, na.rm = TRUE),
    `min tail ESS`             = min(dr$ess_tail, na.rm = TRUE),
    `divergent transitions`    = sum(np$Value[np$Parameter == "divergent__"]),
    `max treedepth hits`       = sum(np$Value[np$Parameter == "treedepth__"] >= max_treedepth),
    `min E-BFMI`               = ebfmi_min(fit),
    `mean steps per iteration` = mean(np$Value[np$Parameter == "n_leapfrog__"]),
    `warmup (min)`             = ct[["warmup"]],
    `sampling (min)`           = ct[["sampling"]]
  )
}


# -----------------------------------------------------------------------------
# 6. LEAVE-ONE-OUT CROSS-VALIDATION ON THE SLIDER SCALE
# -----------------------------------------------------------------------------
#
# Discrete models compared with each other (e.g. the candidate mean
# structures M1-M4 under the standard model) can be compared directly with
# brms' PSIS-LOO: all ELPDs are log probabilities of the observed slider
# positions.
#
# A continuous model (the Student-t sensitivity model) has an ELPD that is a
# log DENSITY of exact values; it cannot be compared with a log PROBABILITY.
# loo_on_slider() therefore evaluates a continuous Student-t model on the
# slider scale: for each response, it computes the probability that the
# model's predictive distribution assigns to the interval of the chosen slider
# position, and estimates its leave-one-out value with the model's own PSIS
# importance weights (so the continuous model does not have to be refitted).

#' Pointwise leave-one-out log probability of the observed slider positions
#' under a continuous Student-t model.
#'
#' Computation, for each observation i and posterior draw s:
#'   p_is = F_t((y_hi_i - mu_is) / sigma_s; nu) - F_t((y_lo_i - mu_is) / sigma_s; nu)
#' (with the upper term set to 1 for the highest and the lower term to 0 for
#' the lowest slider position). The leave-one-out estimate is the importance-
#' weighted mean of p_is over draws, with PSIS weights computed from the
#' model's continuous log-likelihood (loo::E_loo).
#'
#' Memory: the function holds several draws x observations matrices. `thin`
#' uses every thin-th draw (8000 / 4 = 2000 draws by default). For data sets
#' much larger than the pilot, increase thin or loop over blocks of
#' observations.
#'
#' @param fit  continuous Student-t brmsfit (common sigma, fixed nu)
#' @param data data frame with y_lo, y_hi, censored (same rows as the fit)
#' @param nu   degrees of freedom of the fit
#' @return list(elpd_i = pointwise ELPD, pareto_k = Pareto k diagnostics)
loo_on_slider <- function(fit, data, nu = 4, thin = 4) {
  ids      <- seq(1, posterior::ndraws(fit), by = thin)
  chain_id <- rep(seq_len(posterior::nchains(fit)), each = length(ids) / posterior::nchains(fit))

  ll_cont <- brms::log_lik(fit, draw_ids = ids)
  mu      <- brms::posterior_linpred(fit, draw_ids = ids)
  sig     <- posterior::as_draws_df(fit, variable = "sigma")$sigma[ids]
  S <- nrow(mu); N <- ncol(mu)

  # (matrix - mu) / sig: sig has one value per draw (row) and is recycled
  # down the columns, i.e. row s is divided by sig[s]
  p_hi <- stats::pt((matrix(data$y_hi, S, N, byrow = TRUE) - mu) / sig, df = nu)
  p_lo <- stats::pt((matrix(data$y_lo, S, N, byrow = TRUE) - mu) / sig, df = nu)
  p_hi[, data$censored == "right"] <- 1
  p_lo[, data$censored == "left"]  <- 0
  p <- pmax(p_hi - p_lo, 1e-300)   # guard against log(0)
  rm(p_hi, p_lo, mu); gc()

  ps <- loo::psis(-ll_cont, r_eff = loo::relative_eff(exp(ll_cont), chain_id = chain_id))
  e  <- loo::E_loo(p, ps, type = "mean", log_ratios = -ll_cont)
  list(elpd_i = log(e$value), pareto_k = loo::pareto_k_values(ps))
}

#' Pointwise ELPD of a discrete model in the same format as loo_on_slider().
loo_pointwise <- function(fit) {
  list(elpd_i   = fit$criteria$loo$pointwise[, "elpd_loo"],
       pareto_k = fit$criteria$loo$diagnostics$pareto_k)
}

#' Compare models from pointwise ELPDs.
#'
#' Equivalent to loo::loo_compare(), but works on pointwise ELPDs from
#' different sources (loo_on_slider() and loo_pointwise()). The SE of a
#' difference is sqrt(N) x SD of the pointwise differences. ratio =
#' |delta ELPD| / SE(delta), used for the pre-registered rule (credibly
#' different if > 3).
#'
#' @param lst named list of list(elpd_i, pareto_k)
compare_pointwise <- function(lst) {
  tot  <- vapply(lst, function(x) sum(x$elpd_i), numeric(1))
  best <- names(which.max(tot))
  out <- lapply(names(lst), function(m) {
    x <- lst[[m]]
    d <- x$elpd_i - lst[[best]]$elpd_i
    tibble::tibble(id           = m,
                   elpd         = sum(x$elpd_i),
                   se           = sqrt(length(x$elpd_i)) * stats::sd(x$elpd_i),
                   elpd_diff    = sum(d),
                   se_diff      = sqrt(length(d)) * stats::sd(d),
                   pareto_k_bad = sum(x$pareto_k > 0.7))
  })
  dplyr::bind_rows(out) |>
    dplyr::mutate(ratio = ifelse(se_diff > 0, abs(elpd_diff) / se_diff, NA_real_)) |>
    dplyr::arrange(dplyr::desc(elpd_diff))
}


# -----------------------------------------------------------------------------
# 7. POSTERIOR PREDICTIVE CHECKS ON THE SLIDER GRID
# -----------------------------------------------------------------------------
#
# Posterior predictive checks compare statistics of the observed data with the
# same statistics computed on data simulated from the fitted model. Simulated
# values are first mapped onto the slider grid (to_slider()), so that, e.g.,
# the share of midpoint responses means the same thing in observed and
# simulated data. For each statistic we record whether the observed value lies
# inside the 95% posterior predictive interval ("coverage").
#
# Three groups of statistics are checked:
#   * per design cell (Delta f0 x Delta t): mean, SD, share of midpoint responses
#   * per participant: response SD, share of midpoint responses, and
#     sensitivity (mean response to rising minus falling perturbations)
#   * overall: share of responses at each of the 21 slider positions
# The participant-level statistics test what the residual scale by
# participant is meant to capture; a model with a common sigma predicts the
# same spread and midpoint share for every participant.

#' Simulated responses on the slider grid (draws x observations).
ppc_draws_slider <- function(fit, ndraws = 200, seed = 2026) {
  set.seed(seed)
  to_slider(brms::posterior_predict(fit, ndraws = ndraws))
}

# statistics computed per design cell and per participant
cell_stats <- list(
  mean          = mean,
  sd            = stats::sd,
  prop_midpoint = function(y) mean(abs(y) < half_step_st)
)
participant_stats <- list(
  participant_sd       = stats::sd,
  participant_midpoint = function(y) mean(abs(y) < half_step_st)
)

# readable names for tables and figures
ppc_stat_names <- c(mean = "Cell mean", sd = "Cell SD", prop_midpoint = "Cell midpoint share",
                    participant_sd = "Participant response SD",
                    participant_midpoint = "Participant midpoint share",
                    participant_sensitivity = "Participant sensitivity (rising − falling)")

#' Observed vs simulated statistics for groups of observations.
#'
#' @param yrep  draws x observations matrix of simulated responses (slider grid)
#' @param y_obs observed responses (ST)
#' @param index named list of row indices, one element per group
#'              (e.g. split(seq_len(nrow(data)), data$participantID))
#' @param stats named list of functions
check_stats <- function(yrep, y_obs, index, stats) {
  out <- list()
  for (s in names(stats)) {
    f <- stats[[s]]
    for (key in names(index)) {
      idx  <- index[[key]]
      sims <- apply(yrep[, idx, drop = FALSE], 1, f)
      out[[length(out) + 1]] <- tibble::tibble(
        stat = s, key = key,
        observed  = f(y_obs[idx]),
        pred_mean = mean(sims),
        lower     = stats::quantile(sims, 0.025),
        upper     = stats::quantile(sims, 0.975))
    }
  }
  dplyr::bind_rows(out)
}

#' Participant sensitivity: mean response to rising (Delta f0 > 0) minus
#' falling (Delta f0 < 0) perturbations, observed vs simulated.
sensitivity_check <- function(yrep, y_obs, delta_f, participant) {
  idx_by_part <- split(seq_along(y_obs), participant)
  sgn <- sign(delta_f)
  out <- lapply(names(idx_by_part), function(key) {
    idx <- idx_by_part[[key]]
    pos <- idx[sgn[idx] > 0]
    neg <- idx[sgn[idx] < 0]
    sims <- rowMeans(yrep[, pos, drop = FALSE]) - rowMeans(yrep[, neg, drop = FALSE])
    tibble::tibble(stat = "participant_sensitivity", key = key,
                   observed  = mean(y_obs[pos]) - mean(y_obs[neg]),
                   pred_mean = mean(sims),
                   lower     = stats::quantile(sims, 0.025),
                   upper     = stats::quantile(sims, 0.975))
  })
  dplyr::bind_rows(out)
}

#' All cell- and participant-level checks for one model.
#'
#' @param yrep draws x observations matrix (from ppc_draws_slider())
#' @param data data frame with response_f_rel_st, delta_f_raw, delta_t,
#'             participantID (same rows as the fit)
#' @return one row per statistic and group, with a logical column `covered`
ppc_checks <- function(yrep, data) {
  y_obs <- data$response_f_rel_st
  cell_index <- split(seq_len(nrow(data)), list(data$delta_f_raw, data$delta_t), drop = TRUE)
  part_index <- split(seq_len(nrow(data)), data$participantID)
  dplyr::bind_rows(
    check_stats(yrep, y_obs, cell_index, cell_stats),
    check_stats(yrep, y_obs, part_index, participant_stats),
    sensitivity_check(yrep, y_obs, data$delta_f_raw, data$participantID)
  ) |>
    dplyr::mutate(covered = observed >= lower & observed <= upper)
}

#' Predicted share of responses per slider position (mean and 95% interval).
ppc_positions <- function(yrep) {
  shares <- t(apply(yrep, 1, position_share))   # draws x 21 positions
  tibble::tibble(hz        = slider_hz,
                 pred_mean = colMeans(shares),
                 lower     = apply(shares, 2, stats::quantile, 0.025),
                 upper     = apply(shares, 2, stats::quantile, 0.975))
}


# -----------------------------------------------------------------------------
# 8. DIRECTIONAL HYPOTHESES (RQ1.1)
# -----------------------------------------------------------------------------
#
# The three pre-registered directional hypotheses are evaluated on
# population-level predictions (random effects set to zero) for every
# Delta f0 x Delta t cell, averaging with equal weight over the levels of the
# respective other predictor. This makes the tests identical in meaning for
# all candidate mean structures (monotonic or linear), whose coefficients are
# not directly comparable.
#
#   Delta f0:    (prediction at +40 Hz - prediction at -40 Hz) / 8 steps,
#                averaged over all Delta t levels. ST per 10 Hz step.
#   Delta t:     sign(Delta f0) x (prediction at 140 ms - prediction at 20 ms)
#                / 6 steps, averaged over all non-zero Delta f0 levels. The
#                sign makes a positive value mean "a larger MAGNITUDE of
#                recovered pitch at longer durations" for rising and falling
#                perturbations alike; without it, the two directions cancel.
#   Interaction: the Delta f0 contrast (+40 vs -40 Hz) at 140 ms minus the
#                same contrast at 20 ms.
#
# The evidence ratio is P(estimate > 0) / P(estimate < 0) across posterior
# draws, i.e. the posterior odds of the hypothesised direction (labelled "BF"
# in the tables following the pre-registered terminology; it is not a Bayes
# factor against a point null).

#' The three directional contrasts, per posterior draw.
#'
#' For the discrete models, predictions refer to the mean of the latent
#' percept, which may lie beyond the ends of the slider.
#'
#' @param ep data frame of population-level predictions with columns
#'   model, .draw, delta_f_raw, delta_t, .epred (e.g. from tidybayes::epred_draws)
contrasts_from <- function(ep) {
  dplyr::bind_rows(
    ep |>
      dplyr::filter(delta_f_raw %in% c(-40, 40)) |>
      dplyr::select(model, .draw, delta_t, delta_f_raw, .epred) |>
      tidyr::pivot_wider(names_from = delta_f_raw, values_from = .epred, names_prefix = "f") |>
      dplyr::mutate(d = (f40 - `f-40`) / 8) |>
      dplyr::group_by(model, .draw) |>
      dplyr::summarise(estimate = mean(d), .groups = "drop") |>
      dplyr::mutate(hypothesis = "Δf0: Prec increases with Δf0 (ST per 10 Hz step)"),
    ep |>
      dplyr::filter(delta_f_raw != 0, delta_t %in% c(20, 140)) |>
      dplyr::select(model, .draw, delta_f_raw, delta_t, .epred) |>
      tidyr::pivot_wider(names_from = delta_t, values_from = .epred, names_prefix = "t") |>
      dplyr::mutate(d = sign(delta_f_raw) * (t140 - t20) / 6) |>
      dplyr::group_by(model, .draw) |>
      dplyr::summarise(estimate = mean(d), .groups = "drop") |>
      dplyr::mutate(hypothesis = "Δt: |Prec| increases with Δt (ST per 20 ms step)"),
    ep |>
      dplyr::filter(delta_f_raw %in% c(-40, 40), delta_t %in% c(20, 140)) |>
      dplyr::mutate(key = paste0("f", delta_f_raw, "_t", delta_t)) |>
      dplyr::select(model, .draw, key, .epred) |>
      tidyr::pivot_wider(names_from = key, values_from = .epred) |>
      dplyr::transmute(model, .draw,
                       estimate = (f40_t140 - `f-40_t140`) - (f40_t20 - `f-40_t20`),
                       hypothesis = "Interaction: Δf0 effect larger at longer Δt (ST)")
  )
}

#' Verbal label of an evidence ratio (pre-registered categories).
bf_label <- function(er) {
  dplyr::case_when(
    er >= 100  ~ "decisive",
    er >= 30   ~ "very strong",
    er >= 10   ~ "strong",
    er >= 3    ~ "moderate",
    er >= 1    ~ "anecdotal",
    er > 1/3   ~ "anecdotal (opposite direction)",
    er > 1/10  ~ "moderate (opposite direction)",
    er > 1/30  ~ "strong (opposite direction)",
    er > 1/100 ~ "very strong (opposite direction)",
    TRUE       ~ "decisive (opposite direction)"
  )
}

#' Summarise contrast draws: mean, 95% CrI, P(> 0), evidence ratio and label.
#'
#' If all draws are positive (or negative), the evidence ratio is infinite (or
#' zero); it is then reported as "> n draws" (or "< 1 / (n + 1)").
#'
#' @param draws data frame with columns hypothesis, estimate and any grouping
#'              columns passed in `...`
summarise_hypotheses <- function(draws, ...) {
  draws |>
    dplyr::group_by(hypothesis, ...) |>
    dplyr::summarise(mean  = mean(estimate),
                     lower = stats::quantile(estimate, 0.025),
                     upper = stats::quantile(estimate, 0.975),
                     n_pos = sum(estimate > 0),
                     n_neg = sum(estimate < 0),
                     n     = dplyr::n(),
                     .groups = "drop") |>
    dplyr::mutate(er = n_pos / n_neg,
                  BF = dplyr::case_when(n_neg == 0 ~ paste(">", n),
                                        n_pos == 0 ~ paste("<", signif(1 / (n + 1), 2)),
                                        TRUE       ~ as.character(signif(er, 3))),
                  evidence = bf_label(ifelse(n_neg == 0, Inf, er)))
}


# -----------------------------------------------------------------------------
# 9. PSYCHOACOUSTIC BENCHMARK (WEIGHTED TIME-AVERAGE MODEL)
# -----------------------------------------------------------------------------
#
# d'Alessandro, Rosset & Rossi (1998), eq. 5: the pitch matched to a short f0
# glide is a weighted average of f0 over time, with exponential weights
# w(t) = exp(a (t - t2)) up to t2 = d x vowel duration. We use their parameters
# for matches to the BEGINNING of the glide (Table III): part D for falling
# onsets (high onset, positive Delta f0: a = -19.4 1/s, d = 0.56) and part B for
# rising onsets (low onset, negative Delta f0: a = -7.5 1/s, d = 0.82). The
# averaging window is scaled to our 250 ms vowel.
#
# Our stimuli: f0 starts at base + Delta f0 and returns linearly to the base
# within Delta t ms, then stays at the base. The model describes auditory
# integration without speech-specific compensation; it was fitted to musically
# trained listeners and overestimates the recovery of untrained listeners
# (Hombert 1975), so it serves as an upper benchmark (calibrated version:
# see the descriptive supplement).

#' Matched pitch (Hz) predicted by the weighted time-average model.
wta_pitch <- function(delta_f, delta_t_ms, base = f0_baseline, vowel_ms = 250, n = 5000) {
  a  <- if (delta_f > 0) -19.4 else -7.5
  d  <- if (delta_f > 0)  0.56 else  0.82
  t2 <- d * vowel_ms / 1000
  t  <- seq(0, t2, length.out = n)
  dt <- delta_t_ms / 1000
  f0 <- ifelse(t < dt, base + delta_f * (1 - t / dt), base)
  w  <- exp(a * (t - t2))
  sum(w * f0) / sum(w)
}

#' Predicted proportion of the perturbation recovered (Prec%).
wta_prec <- function(delta_f, delta_t_ms, base = f0_baseline, vowel_ms = 250) {
  st(wta_pitch(delta_f, delta_t_ms, base, vowel_ms), ref = base) /
    st(base + delta_f, ref = base)
}

#' Direction of the onset perturbation.
onset_dir <- function(delta_f) ifelse(delta_f > 0, "high", "low")


# -----------------------------------------------------------------------------
# 10. FALLBACK: CUMULATIVE PROBIT MODEL
# -----------------------------------------------------------------------------
#
# Pre-registered fallback if the standard model fails (non-convergence or a
# clearly inadequate posterior predictive distribution).
#
# Relation to the standard model: a cumulative probit model also assumes a
# Gaussian latent percept that is cut into the 21 slider positions, but it
# ESTIMATES the 20 thresholds between positions instead of fixing them at the
# slider's +-2.5 Hz boundaries. It therefore does not assume that listeners
# use the slider evenly (e.g. it can accommodate avoidance of the extremes or a
# preference for "round" positions). The price:
#   * the latent scale is in SD units, not semitones: Prec% and the
#     comparison with the psychoacoustic benchmark must be derived by mapping
#     predictions back through the estimated thresholds;
#   * participant-specific noise enters as disc ~ 0 + (1 | participantID)
#     (discrimination = 1 / latent SD, modelled on the log scale), the
#     analogue of sigma by participant. The population-level intercept of
#     disc must stay at 0 (i.e. an average latent SD of 1), otherwise the
#     scale of the latent variable is not identified next to the thresholds;
#   * the directional hypotheses keep their meaning on the latent scale (sign
#     and evidence ratio), but their size in ST does not.
# Positions never used in the data cannot be estimated as separate
# categories; the factor below only contains observed positions.

#' Formula of the cumulative probit fallback for a given mean structure.
probit_formula <- function(rhs, group = "participantID") {
  brms::bf(stats::as.formula(paste("slider_pos_o ~", rhs)),
           # no population-level intercept for disc (identification, see above)
           stats::as.formula(paste0("disc ~ 0 + (1 | ", group, ")")))
}

#' Add the ordered slider position needed by the probit fallback.
add_probit_response <- function(df) {
  if (!"slider_pos" %in% names(df)) df <- add_slider_intervals(df)
  df$slider_pos_o <- factor(df$slider_pos, levels = sort(unique(df$slider_pos)), ordered = TRUE)
  df
}
# Fitting call (sketch; not run by default):
#   brm(probit_formula(rhs), data = add_probit_response(xdata),
#       family = cumulative("probit"), prior = <mean priors without Intercept/sigma>,
#       init = 0, chains = 4, iter = 4000, warmup = 2000)


# -----------------------------------------------------------------------------
# 11. UTILITIES
# -----------------------------------------------------------------------------

#' Find a project folder whether here() resolves to the repository root, to
#' 06_Analysis, or not at all (Quarto renders from the folder the .qmd is in).
#' Stops with the list of locations tried instead of silently using a wrong
#' folder (which would, e.g., refit all models in a new place).
if (!exists("find_dir")) {
  find_dir <- function(...) {
    candidates <- c(here::here("06_Analysis", ...),
                    here::here(...),
                    file.path("..", ...),
                    file.path(...))
    hit <- candidates[dir.exists(candidates)][1]
    if (is.na(hit)) {
      stop("Could not find '", file.path(...), "'. here() resolves to ",
           here::here(), ". Tried:\n", paste(candidates, collapse = "\n"))
    }
    normalizePath(hit)
  }
}

#' Format posterior mean and 95% CrI as "m [l, u]".
fmt_ci <- function(x, digits = 3) {
  sprintf(paste0("%.", digits, "f [%.", digits, "f, %.", digits, "f]"),
          mean(x), stats::quantile(x, 0.025), stats::quantile(x, 0.975))
}


# -----------------------------------------------------------------------------
# 12. SIMULATING THE CRITICAL CONTRAST (SAMPLE-SIZE AND DESIGN ANALYSES)
# -----------------------------------------------------------------------------
#
# The sample-size justification (script 03) and the design analysis for
# between-language variation (RQ2.1) simulate new studies of the critical
# contrast: -10 vs +10 Hz at the longest slope duration (140 ms). Both take
# their parameters from the same pilot model and generate data in the same
# way, so the two functions below are shared.

#' Joint posterior draws of the parameters of the critical contrast.
#'
#' Source: the full-design pilot model M1 fitted with the standard discrete
#' likelihood in script 04 (file models/Q1_M1_discrete.rds). It uses all
#' responses of each participant (about 30 times as many as a model of the two
#' critical cells alone), so the variance components and the participant-
#' specific residual scales are much better identified.
#'
#' For each of n_draws posterior draws, n_new hypothetical new participants are
#' simulated from the fitted random-effect distribution, and their mean percept
#' is predicted in both cells. From these, the function computes the implied
#'   intercept    mean percept of the two cells (ST)
#'   beta_pilot   population effect, +10 minus -10 Hz (ST)
#'   ran_int      between-participant SD of the cell mean (ST)
#'   ran_slope    between-participant SD of the effect (ST)
#'   ran_cor      correlation of participants' cell means and effects
#' and takes from the SAME draw the residual-scale parameters
#'   log_sigma    intercept of log(sigma): log residual SD of a typical participant
#'   sd_log_sigma between-participant SD of log(sigma)
#' so that each simulated study can use one joint draw from the pilot posterior.
#'
#' @param fit        discrete brmsfit of M1 (mo(delta_f_raw_st_o) * mo(delta_t_o))
#' @param n_new      hypothetical new participants per draw
#' @param n_draws    posterior draws
#' @param f_index    positions of -10 and +10 Hz among the sorted Delta f0 levels
#' @param delta_t    slope duration of the contrast (ms)
critical_contrast_draws <- function(fit, n_new = 1000, n_draws = 2000,
                                    f_index = c(4, 6), delta_t = 140) {
  f_levels <- sort(unique(fit$data$delta_f_raw_st_o))
  f_lo <- f_levels[f_index[1]]   # -10 Hz
  f_hi <- f_levels[f_index[2]]   # +10 Hz

  newdat <- tidyr::expand_grid(participantID = paste0("new_", seq_len(n_new)),
                               delta_f_raw_st_o = c(f_lo, f_hi),
                               delta_t_o = delta_t)
  # dummy values for the censoring variables, which brms may require in newdata
  newdat$y_cens <- 0; newdat$y_hi <- 0; newdat$censored <- "interval"

  draw_ids <- sample(posterior::ndraws(fit), n_draws)

  # predicted mean percept (mu) of the new participants: draws x rows
  ep <- brms::posterior_epred(fit, newdata = newdat, draw_ids = draw_ids,
                              allow_new_levels = TRUE, sample_new_levels = "gaussian")
  lo <- ep[, newdat$delta_f_raw_st_o == f_lo]
  hi <- ep[, newdat$delta_f_raw_st_o == f_hi]
  contrast <- hi - lo        # draws x participants
  cellmean <- (hi + lo) / 2

  sig <- as.data.frame(posterior::as_draws_df(
    fit, variable = c("b_sigma_Intercept", "sd_participantID__sigma_Intercept")))[draw_ids, ]

  tibble::tibble(
    intercept    = rowMeans(cellmean),
    beta_pilot   = rowMeans(contrast),
    ran_int      = apply(cellmean, 1, stats::sd),
    ran_slope    = apply(contrast, 1, stats::sd),
    ran_cor      = vapply(seq_len(n_draws),
                          function(i) stats::cor(cellmean[i, ], contrast[i, ]), numeric(1)),
    log_sigma    = sig$b_sigma_Intercept,
    sd_log_sigma = sig$sd_participantID__sigma_Intercept
  )
}

#' Simulate slider responses for the critical contrast.
#'
#' Generative model (the standard model, run forwards):
#'   percept_ij = b0 + u0_j + (b1 + u1_j) * x_i + e_ij,  e_ij ~ N(0, sigma_j)
#'   (u0_j, u1_j) ~ bivariate normal(0, SDs u0_sd, u1_sd, correlation r01)
#'   log(sigma_j) = log_sigma + v_j,                    v_j ~ N(0, sd_log_sigma)
#' with x_i = -0.5 for -10 Hz and +0.5 for +10 Hz. Each percept is recorded as
#' the nearest slider position (rounding in Hz, clipped at 100 and 200 Hz),
#' exactly as the slider would record it. The simulated data therefore show the
#' discreteness, the share of midpoint responses and the differences between
#' consistent and noisy participants of real data.
#'
#' The returned data frame contains everything the standard model needs:
#' subject (factor), delta_f (factor with deviation coding -0.5 / +0.5, so the
#' coefficient delta_f1 is the full difference), response_f (Hz),
#' response_f_rel_st (ST) and the interval coding from add_slider_intervals().
#'
#' @param subj_n participants; rep_n presentations per stimulus
sim_slider_data <- function(subj_n, rep_n = 2, b0, b1, u0_sd, u1_sd, r01,
                            log_sigma, sd_log_sigma) {
  S  <- matrix(c(u0_sd^2, r01 * u0_sd * u1_sd,
                 r01 * u0_sd * u1_sd, u1_sd^2), 2)
  re <- matrix(MASS::mvrnorm(subj_n, c(0, 0), S), ncol = 2)   # participant effects
  v  <- stats::rnorm(subj_n, 0, sd_log_sigma)                 # participant log-sigma deviations

  df <- expand.grid(repetition = seq_len(rep_n), delta_f_num = c(-0.5, 0.5),
                    subject = seq_len(subj_n))
  df <- df[order(df$subject, df$delta_f_num, df$repetition),
           c("subject", "delta_f_num", "repetition")]

  df$latent <- b0 + re[df$subject, 1] + (b1 + re[df$subject, 2]) * df$delta_f_num +
    stats::rnorm(nrow(df), 0, exp(log_sigma + v[df$subject]))
  # nearest slider position in Hz (round() removes floating-point noise)
  df$response_f        <- round(hz(to_slider(df$latent)))
  df$response_f_rel_st <- st(df$response_f)

  df$subject <- factor(df$subject)
  df$delta_f <- factor(df$delta_f_num)
  df <- tibble::as_tibble(add_slider_intervals(df, "response_f"))
  stats::contrasts(df$delta_f) <- c(-0.5, 0.5)
  df
}

#' Formula and priors of the two-cell analysis model used in simulations.
#'
#' Standard model for the critical contrast: censored Gaussian, by-participant
#' random intercepts and slopes, log(sigma) ~ 1 + (1 | subject). The priors of
#' the mean structure are those of the pilot estimate (script 02): the contrast
#' and the random-effect SDs on the scale of the critical contrast (0.38 ST),
#' the intercept as in the RQ1 models (Cauchy(0, 2), bounded to the slider
#' range); the priors of the residual scale are those of section 3.
sim_formula <- function() {
  discrete_formula("delta_f + (delta_f | subject)", group = "subject")
}
sim_priors <- function() {
  discrete_priors(c(
    brms::prior(cauchy(0, 0.38), class = "b", lb = -12, ub = 12),
    brms::prior(cauchy(0, 2), class = "Intercept", lb = -7.01955, ub = 4.98045),
    brms::prior(cauchy(0, 0.38), class = "sd", ub = 12),
    brms::prior(lkj(1), class = "cor")
  ))
}
