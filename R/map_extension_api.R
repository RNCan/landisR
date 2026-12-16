# ARCH09A: read-only spatial views of coupled runs and extension journals.
# No engine calls, package dependencies or changes to the disturbance protocol.
.landisR_map_scalar_name <- function(x, label) {
  if (!is.character(x) || length(x) != 1L || is.na(x) || !nzchar(x))
    stop(label, " must be one non-empty string.", call. = FALSE)
  x
}

.landisR_map_run_year <- function(run, year, current_only = FALSE, positive = FALSE) {
  now <- run$simulation$year
  if (is.null(year)) year <- now
  if (is.numeric(year) && length(year) == 1L && is.finite(year) && year > .Machine$integer.max)
    stop("year is outside the supported integer range.", call. = FALSE)
  year <- landisR_scalar_integer(year, "year", 0L)
  if (is.na(year) || year > now || year %% run$simulation$project$canonical$timestep != 0L)
    stop("year must be a completed simulation boundary.", call. = FALSE)
  if (current_only && year != now)
    stop("Only the current state is available; load the checkpoint for the requested year.", call. = FALSE)
  if (positive && year == 0L)
    stop("No disturbance step has been completed at year 0.", call. = FALSE)
  year
}

# Direct producer metadata is authoritative. In ARCH08A.1, nested PnET
# producers retain their state and event journals, but not their kind in the
# nested index. Recognize those established state contracts, never their name.
.landisR_map_extension_info <- function(run, extension) {
  if (!inherits(run, "landisR_coupled_run"))
    stop("extension maps require a complete landis_sim() run.", call. = FALSE)
  extension <- .landisR_map_scalar_name(extension, "extension")
  loc <- landisR_extension_location(run, extension)
  if (!loc$nested) {
    e <- run$extensions[[extension]]
    cap <- landis_extension_capabilities(e)
    if (identical(cap$receiver$model, "pnet401"))
      return(list(kind = "pnet", loc = loc, state = NULL))
    if (identical(e$type, "succession"))
      return(list(kind = "core", loc = loc, state = NULL))
    kind <- cap$producer$kind
    if (is.null(kind)) kind <- "custom"
    return(list(kind = kind, loc = loc, state = run$extension_states[[extension]]))
  }
  state <- run$extension_states[[loc$owner]]$disturbances[[extension]]
  kind <- "custom"
  if (is.list(state)) {
    if (inherits(state$prepared, "landisR_fire_basefire_prepared_profile")) {
      kind <- "fire"
    } else if (all(c("agents", "grid", "history") %in% names(state)) ||
               all(c("schedule", "topology") %in% names(state))) {
      kind <- "bda"
    } else if (all(c("topology", "history", "seed", "rng_offset", "timestep") %in% names(state))) {
      kind <- "harvest"
    }
  }
  list(kind = kind, loc = loc, state = state)
}

.landisR_map_event <- function(run, info, extension, year) {
  key <- as.character(year)
  if (!info$loc$nested) return(run$events[[extension]][[key]])
  phase <- run$events[[info$loc$owner]][[key]]
  if (is.null(phase) || !extension %in% names(phase$disturbances))
    stop("No saved disturbance journal for this extension and year.", call. = FALSE)
  phase$disturbances[[extension]]$events
}

.landisR_map_pnet_sites <- c("n_cohorts", "water", "snow", "lai", "par",
  "surface_water", "frozen_depth", "frozen_water", "litter", "woody",
  "litter_decay", "woody_decay", "heterotrophic_respiration")
.landisR_map_pnet_cohorts <- c("biomass_internal", "foliage", "nsc")
.landisR_map_fire <- c("burned", "severity", "last_fire_year", "time_since_fire")
.landisR_map_bda_sparse <- c("disturbed", "severity", "cohorts_killed", "cfs_killed", "biomass_killed")
.landisR_map_bda_trace <- c("srd", "modified_srd", "nrd", "bdp", "srd_code", "nrd_code", "bdp_code", "severity_code")
.landisR_map_harvest <- c("selected", "visits")

#' List the standard map variables exposed by a coupled run
#' @param run A complete landis_sim() run.
#' @param extension Name of an extension in the run, or NULL for the shared forest.
#' @return A data.frame of variable names, source and temporal availability.
#' @export
landis_map_variables <- function(run, extension = NULL) {
  if (!inherits(run, "landisR_coupled_run")) stop("Expected a coupled run.", call. = FALSE)
  core <- c("TotalBiomass", "AGE_MAX", as.character(run$simulation$project$canonical$species$species))
  out <- function(vars, source, availability) data.frame(variable = vars,
    source = rep(source, length(vars)), availability = rep(availability, length(vars)), stringsAsFactors = FALSE)
  common <- out(core, "shared forest", "current state")
  if (is.null(extension)) return(common)
  kind <- .landisR_map_extension_info(run, extension)$kind
  switch(kind,
    core = common,
    pnet = rbind(common, out(.landisR_map_pnet_sites, "PnET site", "current checkpoint"),
                 out(.landisR_map_pnet_cohorts, "PnET sum of cohorts", "current checkpoint")),
    fire = rbind(out(.landisR_map_fire[1:2], "Fire burned cells", "completed step"),
                 out(.landisR_map_fire[3:4], "Fire memory", "current state")),
    bda = rbind(out(.landisR_map_bda_sparse, "BDA mortality sites", "completed step"),
                out(.landisR_map_bda_trace, "BDA trace", "recorded outbreak trace")),
    harvest = out(.landisR_map_harvest, "Harvest selection journal", "completed step"),
    # A user-defined extension can expose one numeric value per cell in a table.
    out(character(), "custom", "events data.frame or events$map"))
}

.landisR_map_cell_ids <- function(table, ctx) {
  if (!is.data.frame(table)) stop("Expected a spatial data.frame.", call. = FALSE)
  if ("cell_id" %in% names(table)) {
    ids <- table$cell_id
    if (!is.numeric(ids) || any(!is.finite(ids) | ids < 1 | ids != trunc(ids) | ids > .Machine$integer.max))
      stop("Invalid cell IDs in map source.", call. = FALSE)
  } else if (all(c("row", "col") %in% names(table))) {
    row <- table$row; col <- table$col
    valid <- function(x, n) is.numeric(x) && all(is.finite(x) & x == trunc(x) & x >= 1 & x <= n)
    if (!valid(row, ctx$nrow) || !valid(col, ctx$ncol)) stop("Invalid map coordinates.", call. = FALSE)
    # The Core uses column-major IDs; this is NOT terra's row-major numbering.
    ids <- as.double(row) + (as.double(col) - 1) * ctx$nrow
  } else stop("Map source requires cell_id or row and col.", call. = FALSE)
  ids <- as.integer(ids)
  at <- match(ids, ctx$ids)
  if (anyNA(at)) stop("Map source contains unknown or inactive cells.", call. = FALSE)
  if (all(c("row", "col") %in% names(table))) {
    meta <- landisR_context_cell_metadata(ctx, ids)
    if (!isTRUE(all(meta$row == table$row & meta$col == table$col))) stop("Inconsistent map cell coordinates.", call. = FALSE)
  }
  ids
}

# Fill the active domain only. Explicit NA in a recorded value stays NA.
.landisR_map_scatter <- function(table, variable, ctx, background = NA_real_, sum_cohorts = FALSE) {
  if (!is.data.frame(table) || !variable %in% names(table))
    stop("Missing map variable in the source journal: ", variable, call. = FALSE)
  ids <- .landisR_map_cell_ids(table, ctx)
  v <- table[[variable]]
  if (!(is.numeric(v) || is.logical(v)) || any(is.infinite(v)))
    stop("Map variable must be numeric or logical, without infinite values.", call. = FALSE)
  result <- rep(background, length(ctx$ids))
  if (length(ids)) {
    if (sum_cohorts) {
      totals <- rowsum(matrix(as.numeric(v), ncol = 1L), group = ids, reorder = FALSE, na.rm = FALSE)
      result[match(as.integer(rownames(totals)), ctx$ids)] <- totals[, 1L]
    } else {
      if (anyDuplicated(ids)) stop("Multiple map values for one cell; aggregate explicitly.", call. = FALSE)
      result[match(ids, ctx$ids)] <- as.numeric(v)
    }
  }
  result
}

.landisR_map_extension_values <- function(run, year, variable, species, age, cells, extension, agent, prescription) {
  info <- .landisR_map_extension_info(run, extension)
  kind <- info$kind
  sim <- run$simulation; ctx <- sim$ctx
  year <- .landisR_map_run_year(run, year)
  variable <- .landisR_map_scalar_name(variable, "variable")
  if (!is.null(agent)) agent <- .landisR_map_scalar_name(agent, "agent")
  if (!is.null(prescription)) prescription <- .landisR_map_scalar_name(prescription, "prescription")
  if (!is.null(agent) && kind != "bda") stop("agent is only used for BDA maps.", call. = FALSE)
  if (!is.null(prescription) && kind != "harvest") stop("prescription is only used for Harvest maps.", call. = FALSE)
  if (!is.null(cells) && (!is.numeric(cells) || any(!is.finite(cells) | cells != trunc(cells) | cells < 1 | cells > .Machine$integer.max)))
    stop("cells must contain integer active cell IDs.", call. = FALSE)
  ids <- landisR_map_selected_ids(ctx$ids, cells)
  # Preserve all existing compact and age-filtered shared-state behavior.
  if (kind == "core" || (kind == "pnet" &&
      (variable %in% c("TotalBiomass", "AGE_MAX") ||
       (variable %in% sim$project$canonical$species$species &&
        !tolower(variable) %in% c(.landisR_map_pnet_sites, .landisR_map_pnet_cohorts))))) {
    year <- .landisR_map_run_year(run, year, current_only = TRUE)
    if (is.null(age)) return(landisR_map_compact_values(sim, year, variable, species, cells))
    return(landisR_map_cohort_values(sim, year, species, age, cells))
  }
  if (kind == "pnet") {
    year <- .landisR_map_run_year(run, year, current_only = TRUE)
    variable <- tolower(variable)
    if (!variable %in% c(.landisR_map_pnet_sites, .landisR_map_pnet_cohorts))
      stop("Unknown PnET map variable: ", variable, ". See landis_map_variables().", call. = FALSE)
    # The registered lifecycle inspector restores a private checkpoint, not the live engine.
    z <- landis_extension_state(run, extension)
    if (!is.list(z) || !is.data.frame(z$sites) || !is.data.frame(z$cohorts) ||
        !identical(as.integer(z$time), as.integer(year))) stop("PnET checkpoint and map year do not agree.", call. = FALSE)
    site_ids <- .landisR_map_cell_ids(z$sites, ctx)
    if (anyDuplicated(site_ids) || !setequal(site_ids, ctx$ids)) stop("Incomplete PnET site grid.", call. = FALSE)
    if (variable %in% .landisR_map_pnet_sites) {
      if (!is.null(species) || !is.null(age)) stop("PnET site variables cannot be filtered by species or age.", call. = FALSE)
      values <- .landisR_map_scatter(z$sites, variable, ctx)
    } else {
      co <- z$cohorts
      if (!is.null(species)) {
        species <- .landisR_map_scalar_name(species, "species")
        if (!species %in% sim$project$canonical$species$species) stop("Unknown species: ", species, call. = FALSE)
        co <- co[co$species == species, , drop = FALSE]
      }
      if (!is.null(age)) {
        age <- landisR_map_validate_age(age)
        co <- co[co$age >= age[1L] & co$age <= age[2L], , drop = FALSE]
      }
      values <- .landisR_map_scatter(co, variable, ctx, 0, sum_cohorts = TRUE)
    }
  } else {
    if (!is.null(species) || !is.null(age)) stop("species and age filters are not available for this extension map.", call. = FALSE)
    if (kind %in% c("fire", "bda", "harvest")) variable <- tolower(variable)
    if (kind == "fire") {
      if (!variable %in% .landisR_map_fire) stop("Unknown Fire map variable: ", variable, call. = FALSE)
      if (variable %in% c("last_fire_year", "time_since_fire")) {
        year <- .landisR_map_run_year(run, year, current_only = TRUE)
        p <- info$state$prepared$model$prepared$ignition
        h <- data.frame(cell_id = p$cell_id, last_fire_year = p$last_fire_year)
        values <- .landisR_map_scatter(h, "last_fire_year", ctx)
        if (variable == "time_since_fire") values <- year - values
      } else {
        year <- .landisR_map_run_year(run, year, positive = TRUE)
        event <- .landisR_map_event(run, info, extension, year)
        if (is.null(event) || !is.data.frame(event$burned) || !"severity" %in% names(event$burned))
          stop("No Fire burned-cell journal for this step.", call. = FALSE)
        d <- event$burned
        if (variable == "burned") d$burned <- rep(1, nrow(d))
        values <- .landisR_map_scatter(d, variable, ctx, 0)
      }
    } else if (kind == "bda") {
      year <- .landisR_map_run_year(run, year, positive = TRUE)
      if (!variable %in% c(.landisR_map_bda_sparse, .landisR_map_bda_trace)) stop("Unknown BDA map variable: ", variable, call. = FALSE)
      event <- .landisR_map_event(run, info, extension, year)
      agents <- names(info$state$agents)
      if (length(agents)) {
        if (is.null(agent)) {
          if (length(agents) != 1L) stop("Specify agent for a multi-agent BDA extension.", call. = FALSE)
          agent <- agents[1L]
        }
        if (!agent %in% agents) stop("Unknown BDA agent: ", agent, call. = FALSE)
        event <- event[[agent]]
      } else if (!is.null(agent)) {
        if (is.null(event)) stop("No outbreak journal to verify this single-agent name; omit agent.", call. = FALSE)
        if (!identical(as.character(event$agent), agent)) stop("Unknown BDA agent: ", agent, call. = FALSE)
      }
      traced <- variable %in% .landisR_map_bda_trace
      if (is.null(event)) {
        # Base BDA does not record an event for ROS <= 0. No damage, but no potential/resource measurement either.
        values <- rep(if (traced) NA_real_ else 0, length(ctx$ids))
      } else if (traced) {
        if (!is.data.frame(event$trace) || !nrow(event$trace))
          stop("BDA trace not retained; use bda_extension(..., trace_cells = 'all') for these variables.", call. = FALSE)
        values <- .landisR_map_scatter(event$trace, variable, ctx)
      } else {
        d <- event$sites
        if (!is.data.frame(d)) stop("Invalid BDA site journal.", call. = FALSE)
        if (variable == "disturbed") d$disturbed <- rep(1, nrow(d))
        values <- .landisR_map_scatter(d, variable, ctx, 0)
      }
    } else if (kind == "harvest") {
      year <- .landisR_map_run_year(run, year, positive = TRUE)
      if (!variable %in% .landisR_map_harvest)
        stop("Harvest currently retains selection cells, not removal mass per cell; use selected or visits.", call. = FALSE)
      event <- .landisR_map_event(run, info, extension, year)
      values <- rep(0, length(ctx$ids))
      if (!is.null(event)) {
        if (!is.data.frame(event) || !"cells" %in% names(event) || !is.list(event$cells)) stop("Invalid Harvest selection journal.", call. = FALSE)
        if (!is.null(prescription)) {
          if (!"Prescription" %in% names(event)) stop("No prescription column.", call. = FALSE)
          event <- event[as.character(event$Prescription) == prescription, , drop = FALSE]
        }
        target <- unlist(event$cells, use.names = FALSE)
        if (length(target)) {
          at <- match(.landisR_map_cell_ids(data.frame(cell_id = target), ctx), ctx$ids)
          values <- as.numeric(tabulate(at, nbins = length(ctx$ids)))
          if (variable == "selected") values <- as.numeric(values > 0)
        }
      }
    } else {
      # Explicit convention for custom/output extensions. Unknown cells are NA;
      # duplicate cell records must be aggregated by the user's extension.
      year <- .landisR_map_run_year(run, year, positive = TRUE)
      d <- .landisR_map_event(run, info, extension, year)
      if (!is.data.frame(d) && is.list(d)) d <- d$map
      if (!is.data.frame(d)) stop("Custom maps require events as a spatial data.frame or events$map.", call. = FALSE)
      values <- .landisR_map_scatter(d, variable, ctx)
    }
  }
  metadata <- landisR_context_cell_metadata(ctx, ids)
  metadata$value <- values[match(ids, ctx$ids)]
  label <- paste0(extension, ": ", variable)
  if (!is.null(agent)) label <- paste0(label, " [", agent, "]")
  if (!is.null(prescription)) label <- paste0(label, " [", prescription, "]")
  list(data = metadata, year = year, label = label, ctx = ctx)
}
