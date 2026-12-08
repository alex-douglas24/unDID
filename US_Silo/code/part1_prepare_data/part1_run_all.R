# =============================================================================
# part1_run_all.R: Part 1 controller script for the BRFSS silo (US control states 2016-2022)
#
# WHAT IT DOES
#   Runs Part 1 of the pipeline, from the raw BRFSS files to the two analysis
#   datasets, one for each analysis case:
#     00_config.R          shared settings
#     01_extract_rename.R  read the raw files, keep the six states, rename
#     02_clean_append.R    clean non-response codes and stack all years
#     03_harmonize.R       harmonized case: female, minority, educ (3 categories)
#     03_not_harmonized.R  not-harmonized case: female, ethnicity (5 categories),
#                          educ (original 6 categories)
#   Part 1 does not need anything from Central, so it can be run first. Part 2
#   (code/part2_undid_stage_two) then prepares one of these datasets for undidR
#   once you get Central's empty_diff_df.csv file. The analysis_case setting
#   in part2_run_all.R picks which one.
#
# BEFORE RUNNING
#   1. Put the raw BRFSS files LLCP2016.XPT ... LLCP2022.XPT in data/raw/
#      (see data/raw/README.md for where to download them).
#               These files can be downloaded here: https://www.cdc.gov/brfss/annual_data/annual_data.htm
#               (Click on the year, then download the SAS Transport file for that year)
#
# HOW TO RUN
#   Nothing needs to be edited by hand. Open a terminal and run:
#     cd <path to this repository>/code/part1_prepare_data
#     R CMD BATCH part1_run_all.R
#   This also saves a log of the run as part1_run_all.Rout.
#   Or open this file in RStudio or VS Code and source it. It will run all the
#   component scripts in order for part 1. 
#
# INPUT/OUTPUT
#   Input:  data/raw/LLCP{year}.XPT (one per year)
#   Output: data/clean/brfss_clean_{year}.rds   (one per year)
#           data/clean/brfss_analysis_2016_2022.rds   (all years, cleaned)
#           data/clean/brfss_harmonized.rds           (harmonized case, from 03_harmonize.R)
#           data/clean/brfss_not_harmonized.rds       (not-harmonized case, from 03_not_harmonized.R)
# =============================================================================



# --- Required packages ---------------------------------------------------------
# List every package the project needs, install any that are
# missing, then check they are all there before going on.
# In this project six packages are needed across Part 1 and Part 2, so the
# same checks are used in both run_all scripts and the first one to run installs
# everything. undidR is checked separately below, because it needs a minimum
# version. Tested with R 4.4.1 and undidR 3.0.3.
required_packages <- c("here", "haven", "dplyr", "tidyr", "purrr")
missing_packages  <- setdiff(required_packages,
                             rownames(installed.packages()))

if (length(missing_packages) > 0) {
  cat("Installing missing packages:",
      paste(missing_packages, collapse = ", "), "\n")
  install.packages(missing_packages, repos = "https://cloud.r-project.org")
}

# CHECK 1: PACKAGE ERROR: script will stop if an install failed.
still_missing <- setdiff(required_packages, rownames(installed.packages()))
if (length(still_missing) > 0) {
  stop("These R packages could not be installed: ",
       paste(still_missing, collapse = ", "),
       ". Install them by hand, then run part1_run_all.R again.")
}


# --- undidR version check -------------------------------------------------------
# undidR is handled here, not in required_packages above, because the project
# needs undidR 3.0.3 or newer. Version 3.0.2 rejects factor covariates ("Ensure
# the following columns are numeric"). CRAN's Mac and Windows binaries can still
# be 3.0.2, so undidR is installed from source.
min_undidr <- "3.0.3"
undidr_ok <- function() {
  requireNamespace("undidR", quietly = TRUE) &&
    utils::packageVersion("undidR") >= min_undidr
}

if (!undidr_ok()) {
  cat("Installing undidR >=", min_undidr, "from source...\n")
  install.packages("undidR", repos = "https://cloud.r-project.org", type = "source")
}

# CHECK 1b: UNDIDR VERSION ERROR: script will stop if undidR is still missing or
# older than 3.0.3.
if (!undidr_ok()) {
  found <- if (requireNamespace("undidR", quietly = TRUE)) {
    as.character(utils::packageVersion("undidR"))
  } else {
    "not installed"
  }
  stop("This project needs undidR ", min_undidr, " or newer (found: ", found,
       "). Install it from source with\n",
       "  install.packages(\"undidR\", repos = \"https://cloud.r-project.org\", type = \"source\")\n",
       "then restart R and run part1_run_all.R again.")
}


# --- Find the project folder ---------------------------------------------------
# root_dir is the top folder of this repository: the folder that contains
# code/, data/ and appendix/. Every other path in the project is built from it.
# here::here() works this out and looks upward from the folder you
# are running in until it finds a .git folder or a file named .here. So the
# repository only needs to keep its original layout (code/, data/, ...).
# Meaning that nothing needs to be edited by hand on your computer! 
root_dir  <- here::here()
part1_dir <- file.path(root_dir, "code", "part1_prepare_data")

# CHECK 2: PROJECT FOLDER ERROR: script will stop if the code folder isn't where
# it's expected. This can happen if you run part1_run_all.R from the wrong folder
# or move the repo!
if (!file.exists(file.path(part1_dir, "00_config.R"))) {
  stop("Could not find code/part1_prepare_data/00_config.R under ", root_dir,
       ". Run part1_run_all.R from inside the repository, and keep its original ",
       "folder layout (code/, data/, appendix/).")
}


# --- Run the component scripts in order ---------------------------------------
# echo = TRUE prints each line of code as it runs, so the log shows exactly
# what was done.

# 00: Shared settings (paths, target states, years, variable names)
source(file.path(part1_dir, "00_config.R"), echo = TRUE)

# 01: Read the raw .XPT files, keep the 6 target states, rename variables
source(file.path(part1_dir, "01_extract_rename.R"), echo = TRUE)

# 02: Clean non-response codes, create derived variables, stack all years
source(file.path(part1_dir, "02_clean_append.R"), echo = TRUE)

# 03: Harmonized case: recode to match the CCHS (female, minority, educ)
source(file.path(part1_dir, "03_harmonize.R"), echo = TRUE)

# 03: Make the not-harmonized analysis dataset (education and ethnicity in their original categories)
source(file.path(part1_dir, "03_not_harmonized.R"), echo = TRUE)

# --- Record the computing environment -----------------------------------------
# Printing the session info puts the R version and package versions in the log.
cat("\n============================================================\n")
cat("SESSION INFO\n")
cat("============================================================\n\n")
cat("Date:", format(Sys.time(), "%Y-%m-%d %H:%M:%S"), "\n\n")
print(sessionInfo())

cat("\n\nPart 1 complete.\n")