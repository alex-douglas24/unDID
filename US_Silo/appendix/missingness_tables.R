# =============================================================================
# missingness_tables.R: Missing data and state-year coverage tables for the
#                       appendix
#
# WHAT IT DOES
#   Builds descriptive tables and one figure about the BRFSS data for the
#   appendix. No later script reads them, so the undidR results do not depend
#   on this step.
#   1. How much of each variable is missing, by year.
#   2. How many respondents each control state has in each year (the cannabis
#      module is optional, so the states do not all contribute every year), as
#      a table and a tile figure. Two versions are made: everyone asked the
#      cannabis questions, and the final analysis sample.
#   3. How much of the sample is kept under different sets of covariates.
#
# BEFORE RUNNING
#   Part 1 must have run, so that data/clean/brfss_analysis_2016_2022.rds
#   exists. Part 2 must also have run for the analysis-sample version of
#   table 2 (it is skipped if Part 2 has not been run).
#
# HOW TO RUN
#   Not part of the main pipeline. Open a terminal inside the US_Silo folder and
#   run these two lines:
#     cd appendix
#     R CMD BATCH missingness_tables.R
#   This saves a log of the run as missingness_tables.Rout.
#
# INPUT/OUTPUT
#   Input:  data/clean/brfss_analysis_2016_2022.rds   from Part 1
#           data/clean/brfss_undid_input.rds          from Part 2 (optional)
#   Output: appendix/tables/missingness_by_year.csv   percent missing, per year
#           appendix/tables/module_coverage.csv       respondents asked the
#                                                     cannabis questions, per
#                                                     state and year
#           appendix/tables/analysis_sample_coverage.csv   same, for the final
#                                                     analysis sample
#           appendix/tables/covariate_cost.csv        sample kept under each set
#                                                     of covariates
#           appendix/figures/state_year_coverage.png  tile figure of the state
#                                                     and year coverage
# =============================================================================


# --- Required packages ---------------------------------------------------------
# In general: list every package the project needs, install any that are
# missing, then check they are all there before going on.
# In this project: the same six packages as the run_all scripts.
required_packages <- c("here", "haven", "dplyr", "tidyr", "purrr", "undidR")
missing_packages  <- setdiff(required_packages, rownames(installed.packages()))

if (length(missing_packages) > 0) {
  cat("Installing missing packages:",
      paste(missing_packages, collapse = ", "), "\n")
  install.packages(missing_packages, repos = "https://cloud.r-project.org")
}

# CHECK 1: PACKAGE ERROR: script stops if an install failed.
still_missing <- setdiff(required_packages, rownames(installed.packages()))
if (length(still_missing) > 0) {
  stop("These R packages could not be installed: ",
       paste(still_missing, collapse = ", "),
       ". Install them by hand, then run missingness_tables.R again.")
}

library(dplyr)
library(tidyr)
library(purrr)


# --- Find the project folder and load the shared settings ----------------------
# here::here() finds US_Silo through the .here file. 00_config.R gives the
# folder paths (clean_dir), the study years and the state names.
root_dir <- here::here()

# CHECK 2: PROJECT FOLDER ERROR: script stops if the code folder isn't found.
config_file <- file.path(root_dir, "code", "part1_prepare_data", "00_config.R")
if (!file.exists(config_file)) {
  stop("Could not find code/part1_prepare_data/00_config.R under ", root_dir,
       ". Run missingness_tables.R from inside US_Silo.")
}
source(config_file)

out_dir     <- file.path(root_dir, "appendix", "tables")
figures_dir <- file.path(root_dir, "appendix", "figures")
dir.create(out_dir,     showWarnings = FALSE, recursive = TRUE)
dir.create(figures_dir, showWarnings = FALSE, recursive = TRUE)

state_names <- unname(state_labels)   # the six states, in the config's order

cat("============================================================\n")
cat("APPENDIX TABLES: MISSINGNESS AND STATE-YEAR COVERAGE\n")
cat("============================================================\n\n")

# CHECK 3: INPUT FILE ERROR: script stops if Part 1 has not been run.
module_file <- file.path(clean_dir, "brfss_analysis_2016_2022.rds")
if (!file.exists(module_file)) {
  stop("Missing ", module_file, ". Run Part 1 first.")
}
brfss <- readRDS(module_file)


# --- Table 1: percent missing by variable and year ----------------------------
# The variables used in the undidR analysis, plus all the race variables (kept
# for the case where race is not harmonized). Some of them are missing for a
# whole year because the raw variable does not exist in that year's file.
miss_vars <- c("marijuana_days_clean",
               "age_6grp",
               "sex_reported",
               "education_raw",
               "income_raw", "income_8cat",
               "general_health",
               "race_imputed", "race_multi", "race_binary_wh", "race_5level",
               "race_detailed", "race_preferred")
miss_vars <- intersect(miss_vars, names(brfss))

missingness_by_year <- brfss %>%
  group_by(year) %>%
  summarise(across(all_of(miss_vars), ~ round(100 * mean(is.na(.x)), 1)),
            .groups = "drop") %>%
  pivot_longer(-year, names_to = "variable", values_to = "pct_na") %>%
  pivot_wider(names_from = year, values_from = pct_na)

write.csv(missingness_by_year,
          file.path(out_dir, "missingness_by_year.csv"), row.names = FALSE)

cat("Percent missing by year:\n")
print(as.data.frame(missingness_by_year))


# --- Table 2: state and year coverage -----------------------------------------
# The cannabis module is optional and states choose each year whether to use it.
# A blank means the state has no respondents with cannabis answers that year,
# because it did not include the module.
# In general: complete() adds a row for every state-year pair, so a state with no
# data in a year shows as blank, not as a missing row.
# In this project: 6 states x 7 years = 42 state-years.
count_state_year <- function(df) {
  df %>%
    mutate(year = as.integer(year)) %>%
    count(state_name, year) %>%
    complete(state_name = state_names, year = years) %>%
    mutate(state_name = factor(state_name, levels = state_names)) %>%
    arrange(state_name, year)
}

# Wide table (one row per state, one column per year) plus two summary rows:
# the number of states with data in that year, and the total respondents.
make_wide_table <- function(counts) {
  wide <- counts %>%
    pivot_wider(names_from = year, values_from = n) %>%
    mutate(state_name = as.character(state_name))

  year_cols <- as.character(years)

  summary_rows <- bind_rows(
    c(list(state_name = "States contributing"),
      as.list(colSums(!is.na(wide[, year_cols])))),
    c(list(state_name = "Total respondents"),
      as.list(colSums(wide[, year_cols], na.rm = TRUE)))
  )

  bind_rows(wide, summary_rows) %>%
    rename(State = state_name)
}

# Version 1: everyone who was asked the cannabis questions (Part 1 output).
counts_module <- count_state_year(brfss)
module_coverage <- make_wide_table(counts_module)

write.csv(module_coverage,
          file.path(out_dir, "module_coverage.csv"),
          row.names = FALSE, na = "")

cat("\n\nRespondents asked the cannabis questions, by state and year:\n")
print(as.data.frame(module_coverage), row.names = FALSE)

# Version 2: the final analysis sample (Part 2 output), after respondents with a
# missing value are removed. This is the sample the estimates use.
analysis_file <- file.path(clean_dir, "brfss_undid_input.rds")

if (file.exists(analysis_file)) {
  brfss_analysis <- readRDS(analysis_file) %>%
    mutate(state_name = state_labels[as.character(state)])

  counts_analysis <- count_state_year(brfss_analysis)
  analysis_coverage <- make_wide_table(counts_analysis)

  write.csv(analysis_coverage,
            file.path(out_dir, "analysis_sample_coverage.csv"),
            row.names = FALSE, na = "")

  cat("\n\nAnalysis sample, by state and year:\n")
  print(as.data.frame(analysis_coverage), row.names = FALSE)
} else {
  cat("\n\nPart 2 has not been run, so the analysis-sample table was skipped.\n")
}


# --- Figure: state and year coverage ------------------------------------------
# One tile per state-year, shaded by the number of respondents. A dash means the
# state has no data that year. Base R graphics are used so that no extra package
# is needed. The figure uses the analysis sample if it exists, and the cannabis
# module respondents otherwise.
fig_counts <- if (exists("counts_analysis")) counts_analysis else counts_module

counts_mat <- fig_counts %>%
  pivot_wider(names_from = year, values_from = n) %>%
  arrange(state_name)
count_values <- as.matrix(counts_mat[, as.character(years)])
rownames(count_values) <- as.character(counts_mat$state_name)

max_n  <- max(count_values, na.rm = TRUE)
shades <- colorRampPalette(c("#deebf7", "#08519c"))(100)

png(file.path(figures_dir, "state_year_coverage.png"),
    width = 1000, height = 520, res = 130)
par(mar = c(4, 8.5, 2, 1))
plot(NA, xlim = c(0.5, length(years) + 0.5),
     ylim = c(0.5, length(state_names) + 0.5),
     xaxt = "n", yaxt = "n", xlab = "", ylab = "", bty = "n")

for (i in seq_along(state_names)) {
  for (j in seq_along(years)) {
    n_ij <- count_values[i, j]
    y_ij <- length(state_names) - i + 1
    if (is.na(n_ij)) {
      rect(j - 0.5, y_ij - 0.5, j + 0.5, y_ij + 0.5,
           col = "white", border = "grey80")
      text(j, y_ij, "-", col = "grey60")
    } else {
      shade <- shades[max(1, ceiling(n_ij / max_n * 100))]
      rect(j - 0.5, y_ij - 0.5, j + 0.5, y_ij + 0.5,
           col = shade, border = "white")
      text(j, y_ij, format(n_ij, big.mark = ","), cex = 0.7,
           col = if (n_ij / max_n > 0.5) "white" else "black")
    }
  }
}
axis(1, at = seq_along(years), labels = years, tick = FALSE)
axis(2, at = rev(seq_along(state_names)), labels = state_names,
     las = 1, tick = FALSE)
title(main = "Respondents with cannabis data, by state and year", cex.main = 0.9)
invisible(dev.off())


# --- Table 3: sample kept under each covariate set ----------------------------
# Every covariate with missing values removes respondents from the sample.
# A smaller sample gives a larger variance (diff_var) and a larger standard
# error for the ATT.
# Below are sets of covariates from none to all six agreed covariates. 
#The table shows how many respondents are kept under each set,
# which is useful when choosing variables. The undidR analysis uses the last
# set, "+ minority" (all six).
cov_sets <- list(
  "none"             = character(0),
  "age + sex"        = c("age_6grp", "sex_reported"),
  "+ education"      = c("age_6grp", "sex_reported", "education_raw"),
  "+ income"         = c("age_6grp", "sex_reported", "education_raw",
                         "income_8cat"),
  "+ general health" = c("age_6grp", "sex_reported", "education_raw",
                         "income_8cat", "general_health"),
  "+ minority"       = c("age_6grp", "sex_reported", "education_raw",
                         "income_8cat", "general_health", "race_binary_wh")
)

# For each covariate set and each year, this reports how many respondents would
# be kept if we required an answer on the outcome (marijuana_days_clean) AND on
# every covariate in that set. It makes three columns:
#   n         all respondents in that year
#   kept      respondents with no missing answer on the outcome or on any
#             covariate in the set
#   pct_kept  kept as a percent of n
# Example: for the "age + sex" set, a respondent counts as kept only if
# marijuana_days_clean, age_6grp and sex_reported are all filled in.
covariate_cost <- purrr::imap_dfr(cov_sets, function(vars, label) {
  brfss %>%
    group_by(year) %>%
    summarise(n = n(),
              kept = sum(complete.cases(
                pick(all_of(c(vars, "marijuana_days_clean"))))),
              .groups = "drop") %>%
    mutate(covariate_set = label,
           pct_kept = round(100 * kept / n, 1))
}) %>%
  select(covariate_set, year, n, kept, pct_kept) %>%
  pivot_wider(names_from = year, values_from = c(n, kept, pct_kept))

write.csv(covariate_cost,
          file.path(out_dir, "covariate_cost.csv"), row.names = FALSE)

cat("\n\nSample retained by covariate set:\n")
print(as.data.frame(
  covariate_cost %>% select(covariate_set, starts_with("pct_kept"))))

# --- Table and figure: how the sample shrinks, by year -------------------------
# For each year: all respondents asked the cannabis questions (asked), those left
# after removing anyone with a missing outcome or covariate (kept), and the
# percent kept. This uses the full covariate set, "+ minority", which is the
# set the undidR analysis uses.
all_vars <- c(cov_sets[["+ minority"]], "marijuana_days_clean")

attrition <- brfss %>%
  group_by(year) %>%
  summarise(asked = n(),
            kept  = sum(complete.cases(pick(all_of(all_vars)))),
            .groups = "drop") %>%
  mutate(dropped  = asked - kept,
         pct_kept = round(100 * kept / asked, 1))

write.csv(attrition, file.path(out_dir, "sample_attrition_by_year.csv"),
          row.names = FALSE)

cat("\n\nSample kept, by year:\n")
print(as.data.frame(attrition))

bar_values <- rbind(Kept = attrition$kept, Dropped = attrition$dropped)
colnames(bar_values) <- attrition$year

png(file.path(figures_dir, "sample_attrition_by_year.png"),
    width = 1000, height = 520, res = 130)
par(mar = c(4, 5, 2, 1))
bar_mids <- barplot(bar_values, col = c("#08519c", "#c6dbef"),
                    border = NA, ylab = "Respondents", xlab = "Year",
                    ylim = c(0, max(attrition$asked) * 1.12),
                    main = "Respondents kept and dropped, by year",
                    cex.main = 0.9)
text(bar_mids, attrition$asked, labels = paste0(attrition$pct_kept, "% kept"),
     pos = 3, cex = 0.75)
legend("topright", legend = c("Kept", "Dropped"),
       fill = c("#08519c", "#c6dbef"), border = NA, bty = "n")
invisible(dev.off())

# --- Table: how the sample shrinks, by state -----------------------------------
# For each control state (pooled across years): all respondents asked the cannabis
# questions (asked), those left after removing anyone with a missing outcome or
# covariate (kept), and the percent kept. missing_income is the number missing
# household income, which is the largest single reason for dropping respondents.
summarise_attrition <- function(df) {
  df %>%
    summarise(asked          = n(),
              kept           = sum(complete.cases(pick(all_of(all_vars)))),
              missing_income = sum(is.na(income_8cat)))
}

by_state <- brfss %>%
  group_by(state_name) %>%
  summarise_attrition() %>%
  arrange(match(state_name, state_names))

all_states <- brfss %>%
  summarise_attrition() %>%
  mutate(state_name = "All states")

attrition_state <- bind_rows(by_state, all_states) %>%
  mutate(dropped            = asked - kept,
         pct_kept           = round(100 * kept / asked, 1),
         pct_missing_income = round(100 * missing_income / asked, 1)) %>%
  select(State = state_name, asked, kept, dropped,
         pct_kept, pct_missing_income)

write.csv(attrition_state, file.path(out_dir, "sample_attrition_by_state.csv"),
          row.names = FALSE)

cat("\n\nSample kept, by state:\n")
print(as.data.frame(attrition_state), row.names = FALSE)


# --- Sample flow: everyone -> asked the cannabis questions -> analysis sample ---
# The yearly files from Part 1 hold all respondents in the six states, before the
# cannabis filter. "asked" means the respondent has an answer to the cannabis
# question. "kept" means they also have every covariate (the analysis sample).
all_vars <- c(cov_sets[["+ minority"]], "marijuana_days_clean")

all_resp <- purrr::map_dfr(years, function(yr) {
  readRDS(file.path(clean_dir, paste0("brfss_clean_", yr, ".rds"))) %>%
    select(state, year, marijuana_days)
}) %>%
  mutate(state_name = state_labels[as.character(state)],
         asked      = !is.na(marijuana_days))

kept_flag <- brfss %>%
  mutate(kept           = complete.cases(pick(all_of(all_vars))),
         missing_income = is.na(income_8cat))

# Counts by one grouping variable ("year" or "state_name").
flow_by <- function(group_var) {
  total <- all_resp %>%
    group_by(.data[[group_var]]) %>%
    summarise(total = n(), asked = sum(asked), .groups = "drop")
  kept <- kept_flag %>%
    group_by(.data[[group_var]]) %>%
    summarise(kept = sum(kept), missing_income = sum(missing_income),
              .groups = "drop")
  left_join(total, kept, by = group_var) %>%
    mutate(not_asked = total - asked,
           dropped   = asked - kept,
           pct_kept  = round(100 * kept / total, 1))
}

# By year: table and stacked bar figure.
flow_year <- flow_by("year")
write.csv(flow_year, file.path(out_dir, "sample_flow_by_year.csv"),
          row.names = FALSE)

cat("\n\nSample flow, by year:\n")
print(as.data.frame(flow_year), row.names = FALSE)

bar_values <- rbind(Kept      = flow_year$kept,
                    Dropped   = flow_year$dropped,
                    Not_asked = flow_year$not_asked)
colnames(bar_values) <- flow_year$year
bar_colors <- c("#08519c", "#9ecae1", "grey80")

png(file.path(figures_dir, "sample_flow_by_year.png"),
    width = 1000, height = 520, res = 130)
par(mar = c(4, 5, 2, 1))
bar_mids <- barplot(bar_values, col = bar_colors, border = NA,
                    ylab = "Respondents", xlab = "Year",
                    ylim = c(0, max(flow_year$total) * 1.12),
                    main = "Respondents in the control states, by year",
                    cex.main = 0.9)
text(bar_mids, flow_year$total, labels = paste0(flow_year$pct_kept, "% kept"),
     pos = 3, cex = 0.75)
legend("topright",
       legend = c("Kept (analysis sample)",
                  "Dropped (missing data)",
                  "Not asked cannabis questions"),
       fill = bar_colors, border = NA, bty = "n", cex = 0.8)
invisible(dev.off())

# By state: table only, with a total row.
flow_state <- flow_by("state_name") %>%
  arrange(match(state_name, state_names))

total_row <- flow_state %>%
  summarise(across(c(total, asked, kept, missing_income, not_asked, dropped),
                   sum)) %>%
  mutate(state_name = "All states",
         pct_kept   = round(100 * kept / total, 1))

flow_state <- bind_rows(flow_state, total_row) %>%
  mutate(pct_missing_income = round(100 * missing_income / asked, 1)) %>%
  select(State = state_name, total, not_asked, asked, dropped, kept,
         pct_kept, pct_missing_income)

write.csv(flow_state, file.path(out_dir, "sample_flow_by_state.csv"),
          row.names = FALSE)

cat("\n\nSample flow, by state:\n")
print(as.data.frame(flow_state), row.names = FALSE)

cat("\n\nAppendix tables complete.\n")
cat("Tables written to:", out_dir, "\n")
cat("Figure written to:", figures_dir, "\n\n")