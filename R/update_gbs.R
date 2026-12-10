# gbs of a season are stored as one rds file in a release of the private
# nflapi repo. An update only replaces the games it loaded, so a failed
# download never removes stored text. The logs show counts, never texts.
gbs_repo <- "nflverse/nflapi"
gbs_tag <- "gbs"

release_gbs <- function(season) {
  file_name <- paste0("gbs_", season, ".rds")
  dir <- tempfile("gbs")
  dir.create(dir)
  path <- file.path(dir, file_name)

  # read the stored season first: if that fails, nothing gets replaced
  stored <- download_stored_gbs(file_name, dir)

  failed <- FALSE
  # other warnings, e.g. of pdftools about fonts, don't fail the job
  new <- withCallingHandlers(
    nflapi::nflapi_gbs(season),
    nflapi_gbs_failed = function(w) failed <<- TRUE
  )
  if (nrow(new) == 0) {
    cli::cli_abort("{season}: no gbs loaded. Kept the stored season.")
  }

  changed <- changed_gbs_games(stored, new)
  # a season that isn't stored yet starts empty
  stored <- dplyr::bind_rows(stored, new[0, ]) |>
    dplyr::filter(!is.na(content))

  if (length(changed) == 0) {
    cli::cli_alert_info(
      "{season}: no new or changed gbs. Kept the stored season."
    )
  } else {
    out <- stored |>
      dplyr::anti_join(new, by = "game_id") |>
      dplyr::bind_rows(new) |>
      dplyr::arrange(game_id, page)

    saveRDS(out, path, compress = "xz")
    # the timestamp files are only useful for public data
    nflversedata::nflverse_upload(
      path,
      tag = gbs_tag,
      repo = gbs_repo,
      timestamp = FALSE
    )
    cli::cli_alert_success(
      "Saved {season} gbs: {dplyr::n_distinct(out$game_id)} games, \\
      {length(changed)} of them new or changed."
    )
    mark_gbs_updated(season)
  }

  # the job fails so a rerun can load the missing games
  if (failed) {
    cli::cli_abort(
      "{season}: some downloads failed, see the warning above. Uploaded the others."
    )
  }
}

# The games whose pages differ between the stored and the loaded gbs, new
# games included. Every loaded game counts if the season isn't stored yet or
# the columns differ, so a new column of nflapi_gbs() gets stored.
changed_gbs_games <- function(stored, new) {
  if (is.null(stored) || !setequal(names(stored), names(new))) {
    return(unique(new$game_id))
  }
  cols <- c("game_id", "page", "content", "left")
  new <- dplyr::select(new, dplyr::all_of(cols))
  stored <- stored |>
    dplyr::filter(!is.na(content), game_id %in% new$game_id) |>
    dplyr::select(dplyr::all_of(cols))
  unique(c(
    dplyr::anti_join(new, stored, by = cols)$game_id,
    dplyr::anti_join(stored, new, by = cols)$game_id
  ))
}

# Leaves an empty file named after the season in NFLVERSE_GBS_UPDATED_DIR, if
# set. The workflow uploads it as an artifact, so the snaps job knows which
# seasons have new gbs. It holds no gbs text.
mark_gbs_updated <- function(season) {
  dir <- Sys.getenv("NFLVERSE_GBS_UPDATED_DIR")
  if (dir == "") {
    return(invisible())
  }
  dir.create(dir, showWarnings = FALSE, recursive = TRUE)
  file.create(file.path(dir, season))
  invisible()
}

# The stored season, or NULL if the release doesn't have it yet. gh exits
# with 1 on every error, so only its message tells a missing file apart. If
# that message ever changes, a new season errors instead of starting empty.
download_stored_gbs <- function(file_name, dir) {
  out <- suppressWarnings(system2(
    "gh",
    c(
      "release", "download", gbs_tag, "-R", gbs_repo,
      "-p", file_name, "-D", dir, "--clobber"
    ),
    stdout = TRUE,
    stderr = TRUE
  ))
  status <- attr(out, "status")
  if (is.null(status) || status == 0) {
    return(readRDS(file.path(dir, file_name)))
  }
  if (any(grepl("no assets match the file pattern", out, fixed = TRUE))) {
    cli::cli_alert_info("{file_name} isn't stored yet.")
    return(NULL)
  }
  cli::cli_abort(c(
    "Can't download the stored {file_name} (status {status}).",
    i = "{out}"
  ))
}
