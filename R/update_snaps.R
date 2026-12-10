# Snap counts from the stored gbs, built by nflapi::nflapi_gbs_snaps(). They
# go to the snap_counts release of nflverse-data as snap_counts_new_{season},
# next to the PFR snap counts that nflreadr loads until the switch. The release
# timestamp stays that of the PFR snap counts.
release_snaps <- function(season) {
  if (season < 2012) {
    cli::cli_alert_info("{season}: snap counts start in 2012. Skipped.")
    return(invisible())
  }
  gbs <- nflapi::nflapi_gbs_stored(season)
  snaps <- nflapi::nflapi_gbs_snaps(gbs)
  if (nrow(snaps) == 0) {
    cli::cli_abort("{season}: no snap counts built. Kept the stored season.")
  }
  nflversedata::nflverse_save(
    snaps,
    file_name = paste0("snap_counts_new_", season),
    nflverse_type = "snap counts",
    release_tag = "snap_counts",
    timestamp = FALSE
  )
  cli::cli_alert_success(
    "Saved {season} snap counts: {nrow(snaps)} rows in \\
    {dplyr::n_distinct(snaps$game_id)} games."
  )
}
