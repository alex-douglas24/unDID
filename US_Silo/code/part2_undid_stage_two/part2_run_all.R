# =============================================================================
# part2_run_all.R: Part 2 controller script. Prepare the silo data and run undidR
#               stage two 
#
# WHAT IT DOES
#   This is the script for part 2 of the undidR analysis. This can only occur once
#   the empty_diff_df.csv is received from central.
#   Stage two happens inside each silo. The silo prepares its data to match that file,
#   points undidR to the file, and sends two filled files back to central:
#     filled_diff_df_<silo>.csv    the ATT estimates (with and without
#                                  covariates) and their variances
#     trends_data_<silo>.csv       the mean outcome for every year
#
#   In this project: this is stage two for the US silo, which is the six BRFSS
#   control states pooled into one silo named "USA". It runs stage two twice,
#   once for common adoption and once for staggered adoption. Stage one is not
#   run here, because central or in this case the CCHS silo does it.
#   This script checks the packages, the project folder and the input files,
#   then runs 01_data_cleaning.R and 02_undid_stage2.R.
#
# ANALYSIS CASE
#   analysis_case (set below) picks which case to run:
#     "harmonized"      female, minority, ageg6, educ (3 categories), hh_inc,
#                       health5
#     "not_harmonized"  female, ethnicity (race_5level, 5 categories), ageg6,
#                       educ (original 6 categories), hh_inc, health5
#   It picks the Part 1 file data/clean/brfss_<case>.rds and the folders
#   data/undid/<case>/common_adoption and data/undid/<case>/staggered_adoption,
#   which hold Central's files and the outputs. To run both cases, run this
#   script once with each setting.
#
# INPUT/OUTPUT (<case> is the value of analysis_case)
#   Input:  data/clean/brfss_<case>.rds                          from Part 1
#           data/undid/<case>/common_adoption/empty_diff_df.csv     from Central
#           data/undid/<case>/staggered_adoption/empty_diff_df.csv  from Central
#   Output: data/clean/brfss_undid_input.rds                     the undidR input data
#                                                                (overwritten on each run)
#           data/undid/<case>/common_adoption/                   filled_diff_df_USA.csv and
#                                                                trends_data_USA.csv
#           data/undid/<case>/staggered_adoption/                filled_diff_df_USA.csv and
#                                                                trends_data_USA.csv
#   The filled_diff_df_USA.csv and trends_data_USA.csv files in the two undid
#   folders are the files to send back to the CCHS silo. In this case we are demonstrating
#   both staggered and common adoption, but in a real project only one would be used.
#
# HOW TO RUN
#   Set analysis_case below, then open a terminal and run:
#     cd <path to this repository>/code/part2_undid_stage_two
#     R CMD BATCH part2_run_all.R
#   This also saves a log of the run as part2_run_all.Rout.
#   Or open this file in RStudio or VS Code and source it.
#
# BEFORE RUNNING
#   - Part 1 must have run, so that data/clean/brfss_<case>.rds exists.
#   - The empty_diff_df.csv files from the CCHS silo must be saved in
#     data/undid/<case>/common_adoption/ (common adoption) and
#     data/undid/<case>/staggered_adoption/ (staggered adoption).
#   - undidR 3.0.3 or newer. The check below installs it from source if needed.
# =============================================================================

# --- Required packages ---------------------------------------------------------
# List every package the project needs, install any that are
# missing, then check they are all there before going on.
# In this project the same six packages as part1_run_all.R, so whichever script
# runs first installs everything. undidR is checked separately below, because
# it needs a minimum version. Tested with R 4.4.1 and undidR 3.0.3.
required_packages <- c("here", "haven", "dplyr", "tidyr", "purrr")
missing_packages  <- setdiff(required_packages, rownames(installed.packages()))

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
       ". Install them by hand, then run part2_run_all.R again.")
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
       "then restart R and run part2_run_all.R again.")
}

library(dplyr)
library(undidR)


# --- Find the project folder ---------------------------------------------------
# root_dir is the top folder of this repository: the folder that contains
# code/, data/ and appendix/. Every other path in the project is built from it.
root_dir  <- here::here()

# CHECK 2: PROJECT FOLDER ERROR: script will stop if the code folder isn't where its supposed to be. 
if (!file.exists(file.path(root_dir, "code", "part2_undid_stage_two", "01_data_cleaning.R"))) {
  stop("Could not find code/part2_undid_stage_two/01_data_cleaning.R under ",
       root_dir, ". Run part2_run_all.R from inside the repository, and keep its ",
       "original folder layout.")
}


# --- Settings and files received from the CCHS silo ----------------------------
# In general: stage two starts from the empty_diff_df.csv file sent by Central
# The silo name must be spelled exactly as it is in that file.
# In this project: the US silo is called "USA". The two received files are kept
# in separate folders so that the filled files are saved next to them.

# Which case to run: "harmonized" or "not_harmonized". This picks the Part 1
# file (brfss_<case>.rds) and the folder holding Central's files (empty diff) and the outputs.
analysis_case <- "harmonized"  # or "not_harmonized"
stopifnot(analysis_case %in% c("harmonized", "not_harmonized"))

clean_dir  <- file.path(root_dir, "data", "clean")
common_dir <- file.path(root_dir, "data", "undid", analysis_case, "common_adoption")
stag_dir   <- file.path(root_dir, "data", "undid", analysis_case, "staggered_adoption")

silo_name   <- "USA"
common_file <- file.path(common_dir, "empty_diff_df.csv")
stag_file   <- file.path(stag_dir,   "empty_diff_df.csv")

# CHECK 3: INPUT FILE ERROR: script will stop if the input file is not in place.
input_file <- file.path(clean_dir, paste0("brfss_", analysis_case, ".rds"))
if (!file.exists(input_file)) {
  stop("Missing ", input_file, ". Run Part 1 first.")
}


for (f in c(common_file, stag_file)) {
  if (!file.exists(f)) {
    stop("Missing ", f, ". Save the empty_diff_df.csv file received from the ", "CCHS silo there.")
  }
}

part2_dir <- file.path(root_dir, "code", "part2_undid_stage_two")

# 01: Prepare the data to match Central's files, then check it
source(file.path(part2_dir, "01_data_cleaning.R"), echo = TRUE)

# 02: Run undidR stage two for common and staggered adoption
source(file.path(part2_dir, "02_undid_stage2.R"), echo = TRUE)