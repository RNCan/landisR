# ARCH07C: opt-in wall/CPU profiling; never persisted in a simulation.
# Native producer timings include any nested segment commits; do not sum them.
landisR_profile_disturbance <- function(scope, id, year, expr) {
  hook <- getOption("landisR.disturbance.profile", NULL)
  if (is.null(hook)) return(force(expr))
  if (!is.function(hook)) stop("Invalid disturbance profiling hook.")
  start <- proc.time()
  value <- force(expr)
  hook(scope, id, year, proc.time()-start)
  value
}

# ARCH02A: shared ordered producer transport. No biology or random draws here.
# The historical wire field is retained for old serialized extensions.
landis_disturbance_producer <- function(extension, kind, segmented = FALSE, update_state = NULL) {
  if (!inherits(extension, "landisR_extension") || !identical(extension$type, "disturbance"))
    stop("Expected a disturbance extension.")
  if (!is.character(kind) || length(kind) != 1L || is.na(kind) || !nzchar(kind) ||
      !is.logical(segmented) || length(segmented) != 1L || is.na(segmented))
    stop("Invalid disturbance producer metadata.")
  if (!is.null(update_state) && !is.function(update_state)) stop("Invalid producer update hook.")
  attr(extension, "landis_disturbance_producer") <- list(version=1L, kind=kind, segmented=segmented)
  if (!is.null(update_state)) attr(extension,"landis_parameter_state_update") <- update_state
  extension
}

landisR_bind_extensions <- function(extensions, phases) {
  id <- names(phases)[phases == "succession"]
  if (!length(id)) return(extensions)
  d <- names(phases)[phases == "before_succession"]
  e <- extensions[[id]]
  bind <- attr(e, "landis_bind_disturbances", exact=TRUE)
  if (is.null(bind)) {
    if (length(d) && isTRUE(attr(e, "landis_exclusive_disturbances", exact=TRUE)))
      stop("This succession manages ordered disturbances: use its flat-list damage policy or its legacy nested adapters, not both.")
    return(extensions)
  }
  if (!is.function(bind)) stop("Invalid succession binding hook.")
  bound <- bind(extensions[d])
  if (!inherits(bound, "landisR_extension") || !identical(bound$type, "succession") ||
      !identical(bound$phase, "succession") || !is.null(attr(bound, "landis_bind_disturbances", exact=TRUE)))
    stop("Invalid bound succession extension.")
  extensions[[id]] <- bound
  extensions[setdiff(names(extensions), d)]
}

# Execute a producer exactly once. The receiver owns the application and
# synchronisation of its authoritative biological state. No commit is replayed.
# A segment ledger is local to this call, never persisted on the simulation.
landis_disturbance_transaction <- function(extension, before, extension_state, year,
                                          apply_segment, segmented=FALSE, require_segments=FALSE) {
  if (!inherits(extension, "landisR_extension") || !identical(extension$type,"disturbance") ||
      !is.function(apply_segment) || !is.logical(segmented) || length(segmented)!=1L || is.na(segmented) ||
      !is.logical(require_segments) || length(require_segments)!=1L || is.na(require_segments) ||
      (require_segments && !segmented)) stop("Invalid disturbance transaction.")
  if (!is.null(before$pnet_callback_journal) || !is.null(before$landis_disturbance_commit))
    stop("Reserved disturbance protocol field already present.")
  validate <- function(after) {
    if (!inherits(after,"landisR_simulation") || !identical(after$format,before$format) ||
        !identical(after$project,before$project) || !identical(after$ctx$ids,before$ctx$ids) ||
        !identical(after$ctx$nrow,before$ctx$nrow) || !identical(after$ctx$ncol,before$ctx$ncol) ||
        !identical(after$year,before$year)) stop("Native disturbance changed project, clock or grid.")
  }
  producer <- attr(extension,"landis_disturbance_producer",exact=TRUE)
  profile_id <- if(is.null(producer)) "custom" else producer$kind
  segments <- list()
  active <- TRUE; on.exit(active <- FALSE,add=TRUE)
  input <- before; input$pnet_callback_journal <- TRUE
  if (segmented) {
    input$landis_disturbance_commit <- function(a,b,events,requests,y) {
      if (!active) stop("Disturbance commit outside its transaction.")
      if (!identical(as.integer(y),as.integer(year))) stop("Invalid commit calendar.")
      validate(a); validate(b)
      z <- landisR_profile_disturbance("native_segment",profile_id,y,
        apply_segment(a,b,list(events=events,cohort_requests=requests),y))
      validate(z$simulation)
      entry <- list(report=z$report,callbacks=z$callbacks)
      if (!is.null(z$receipt)) entry$receipt <- z$receipt
      segments[[length(segments)+1L]] <<- entry
      z$simulation
    }
  }
  result <- landisR_profile_disturbance("native_producer_inclusive",profile_id,year,
    extension$step(input,extension_state,year))
  active <- FALSE
  if (!is.list(result)||!all(c("simulation","state")%in%names(result))) stop("Invalid native disturbance result.")
  after <- result$simulation; validate(after)
  after$pnet_callback_journal <- NULL; after$landis_disturbance_commit <- NULL
  final <- NULL
  if (!length(segments)) {
    if (require_segments) stop("Producer requires intermediate commits.")
    if (!is.null(result$disturbance_commits)) stop("Producer claims a commit that did not occur.")
    final <- landisR_profile_disturbance("native_final_commit",profile_id,year,
      apply_segment(before,after,result,year))
    after <- final$simulation; validate(after)
  } else if (!identical(result$disturbance_commits,as.integer(length(segments)))) {
    stop("Producer commit count mismatch.")
  }
  after$pnet_callback_journal <- NULL; after$landis_disturbance_commit <- NULL
  list(simulation=after, result=result, segments=segments, final=final)
}

# Prepare producers in declared order. The receiver validates the encoded RNG
# continuation; this routine never samples or chooses a stream.
landis_prepare_disturbances <- function(extensions, simulation, prepare_ids, verify_rng) {
  if (!is.list(extensions) || !is.function(verify_rng) || !all(prepare_ids %in% names(extensions)))
    stop("Invalid disturbance preparation specification.")
  states <- setNames(vector("list",length(extensions)),names(extensions))
  rng0 <- simulation$landis_rng
  for (id in names(extensions)) {
    e <- extensions[[id]]
    prepare <- if (id %in% prepare_ids) attr(e,"landis_prepare",exact=TRUE) else NULL
    if (is.null(prepare)) states[id] <- list(e$initialize(simulation))
    else {
      if (!is.function(prepare)) stop("Invalid disturbance preparation hook: ",id)
      z <- prepare(simulation)
      if (!is.list(z)||!all(c("state","rng")%in%names(z))) stop("Invalid disturbance preparation result: ",id)
      simulation$landis_rng <- verify_rng(simulation$landis_rng,z$rng)
      states[id] <- list(z$state)
    }
  }
  list(states=states,pending_rng=if (!identical(rng0,simulation$landis_rng)) simulation$landis_rng else NULL)
}

# Version-1 ordered integer biomass request schema. Fractions, defoliation,
# persistent cohort IDs and additional compartments belong to later versions.
landis_disturbance_requests <- function(requests, active_cells) {
  keys <- c("visit","cell_id","species","age","above","requested","prescription")
  q <- requests
  if (!is.data.frame(q)||anyDuplicated(names(q))||!all(keys%in%names(q)))
    stop("Missing native cohort request journal; use a compatible ordered producer.")
  q <- q[keys]
  for(k in c("visit","cell_id","age","above","requested")) {
    x <- q[[k]];lo <- if(k=="requested")0 else 1
    if(!is.numeric(x)||any(!is.finite(x)|x!=trunc(x)|x<lo|x>.Machine$integer.max))stop("Invalid native request column: ",k)
    q[[k]] <- as.integer(x)
  }
  if(!is.character(q$species)||anyNA(q$species)||any(!nzchar(q$species))||
      !is.character(q$prescription)||anyNA(q$prescription)||!all(q$cell_id%in%active_cells))stop("Invalid native journal identities.")
  if (any(q$requested > q$above)) stop("Requested removal exceeds available biomass.")
  q
}
