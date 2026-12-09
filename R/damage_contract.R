# ARCH02B: receiver registration and ordered, model-neutral dispatch.
# No new RNG calls. The receiver owns the biological commit.
landis_succession_receiver <- function(extension, model, capabilities = character()) {
  if (!inherits(extension,"landisR_extension") || !identical(extension$type,"succession") ||
      !is.character(model) || length(model)!=1L || is.na(model) || !nzchar(model) ||
      !is.character(capabilities) || anyNA(capabilities) || any(!nzchar(capabilities)) ||
      anyDuplicated(capabilities)) stop("Invalid succession receiver declaration.")
  attr(extension,"landis_succession_receiver") <- list(version=1L,model=model,capabilities=capabilities)
  extension
}

# Descriptive metadata only. No inference of biological capability from the CSR.
landis_extension_capabilities <- function(extension) {
  if (!inherits(extension,"landisR_extension")) stop("Expected a landis_extension object.")
  list(type=extension$type,phase=extension$phase,
       producer=attr(extension,"landis_disturbance_producer",exact=TRUE),
       receiver=attr(extension,"landis_succession_receiver",exact=TRUE))
}

landis_dispatch_disturbances <- function(disturbances, simulation, states, receiver_state, year, receive) {
  ids <- names(disturbances)
  if (!is.list(disturbances) || !is.list(states) || !is.function(receive) ||
      (length(disturbances) && (is.null(ids)||anyNA(ids)||any(!nzchar(ids))||anyDuplicated(ids))) ||
      !identical(names(states),ids)) stop("Invalid ordered disturbance dispatch.")
  events <- list()
  for (id in ids) {
    z <- receive(disturbances[[id]],simulation,states[[id]],receiver_state,year,id)
    if (!is.list(z) || !all(c("simulation","state","receiver_state","event") %in% names(z)))
      stop("Invalid receiver result: ",id)
    after <- z$simulation
    if (!inherits(after,"landisR_simulation") || !identical(after$format,simulation$format) ||
        !identical(after$year,simulation$year) || !identical(after$ctx$ids,simulation$ctx$ids) ||
        !identical(after$ctx$nrow,simulation$ctx$nrow) || !identical(after$ctx$ncol,simulation$ctx$ncol) ||
        !identical(after$project,simulation$project)) stop("Receiver changed clock or grid: ",id)
    simulation <- after
    states[id] <- list(z$state)
    receiver_state <- z$receiver_state
    events[id] <- list(z$event)
  }
  list(simulation=simulation,states=states,receiver_state=receiver_state,events=events)
}

# An event ID is supplied by the caller, unique in its run; request_id is
# event-local. Cell/species/age identifies a cohort only within this transaction.
# The v1 contract is deliberately restricted to integer CSR biomass removals.
landis_damage_event <- function(event_id, year, type, cells) {
  scalar <- function(x) is.character(x) && length(x)==1L && !is.na(x) && nzchar(x)
  if (!scalar(event_id) || !scalar(type) || !is.numeric(year) || length(year)!=1L ||
      !is.finite(year) || year<0 || year!=trunc(year) || year>.Machine$integer.max ||
      !is.numeric(cells) || any(!is.finite(cells)|cells<1|cells!=trunc(cells)|cells>.Machine$integer.max) ||
      anyDuplicated(cells)) stop("Invalid damage event.")
  structure(list(version=1L,event_id=event_id,year=as.integer(year),type=type,cells=as.integer(cells)),
            class="landis_damage_event")
}

landis_damage_request <- function(event, journal) {
  if (!inherits(event,"landis_damage_event")) stop("Expected a damage event.")
  q <- landis_disturbance_requests(journal,event$cells)
  if (any(grepl("\r",q$species,fixed=TRUE))) stop("Invalid species identity in damage request.")
  structure(list(version=1L,event=event,unit="g/m2_CSR",request_id=seq_len(nrow(q)),journal=q),
            class="landis_damage_request")
}

# Receipts refer to a single request, preserve its ordering and do not change
# the simulation. A model supplies the actual observed CSR removal, not a copy
# of the requested amount. A negative actual value is allowed for projection
# rounding (never for a physical loss), but a resulting negative stock is not.
landis_damage_receipt <- function(request, applied, receiver, scope="csr_projection") {
  if (!inherits(request,"landis_damage_request") || !identical(request$version,1L) ||
      !is.numeric(applied) || length(applied)!=nrow(request$journal) || any(!is.finite(applied)) ||
      any(applied>request$journal$above) || !is.character(receiver) || length(receiver)!=1L ||
      is.na(receiver) || !nzchar(receiver) || !identical(scope,"csr_projection")) stop("Invalid damage receipt.")
  structure(list(version=1L,event_id=request$event$event_id,year=request$event$year,
    receiver=receiver,scope=scope,unit=request$unit,request_id=request$request_id,
    requested=as.numeric(request$journal$requested),applied=as.numeric(applied),
    difference=as.numeric(applied-request$journal$requested)),class="landis_damage_receipt")
}

# The following adapter is for explicit CSR edits, not fire/harvest ecological
# processes. It never applies serotiny, dead pools, defoliation or recruitment.
# Verify the complete target before editing, then read the resulting stock.
landis_apply_damage <- function(simulation, request, receiver="csr") {
  if (!inherits(request,"landis_damage_request") || !identical(request$version,1L)) stop("Invalid damage request.")
  simulation <- landisR_validate_simulation(simulation)
  e <- request$event
  if (!all(e$cells %in% simulation$ctx$ids) ||
      e$year != simulation$year + simulation$project$canonical$timestep) stop("Damage event does not match the active grid or next step.")
  q <- landis_disturbance_requests(request$journal,simulation$ctx$ids)
  key <- function(z) if (!nrow(z)) character() else paste(z$cell_id,z$species,z$age,sep="\r")
  k <- key(q)
  if (anyDuplicated(k)) stop("Repeated cohort in one CSR transaction; use separate ordered events.")
  ids <- unique(q$cell_id)
  if (!length(ids)) return(list(simulation=simulation,receipt=landis_damage_receipt(request,numeric(),receiver)))
  before <- landis_state(simulation,"cohorts",cells=ids)
  kb <- key(before)
  if (anyDuplicated(kb)) stop("Ambiguous CSR cohort identity.")
  at <- match(k,kb)
  if (anyNA(at) || any(before$biomass[at]!=q$above)) stop("Stale or unknown cohort request.")
  # No writes for zero requests. Unvisited cohorts retain their original order.
  changed <- unique(q$cell_id[q$requested>0L])
  after <- simulation
  target <- before
  target$biomass[at] <- target$biomass[at]-q$requested
  killed <- at[q$requested>0L & q$requested==q$above]
  if (length(killed)) target <- target[-killed,,drop=FALSE]
  if (length(changed)) {
    edit <- target[target$cell_id %in% changed,c("cell_id","species","age","biomass"),drop=FALSE]
    after <- landis_apply_cohort_batch(simulation,cohorts=edit,clear_cells=changed,preserve_cohort_order=TRUE)
  }
  observed <- landis_state(after,"cohorts",cells=ids)
  ko <- key(observed)
  kt <- key(target)
  if (anyDuplicated(ko) || !setequal(ko,kt) || any(observed$biomass[match(kt,ko)]!=target$biomass))
    stop("Unexpected CSR state after damage.")
  remaining <- observed$biomass[match(k,ko)]; remaining[is.na(remaining)] <- 0
  receipt <- landis_damage_receipt(request,q$above-remaining,receiver)
  if (any(receipt$applied!=receipt$requested)) stop("CSR damage differs from the request.")
  list(simulation=after,receipt=receipt)
}

# A run can use a legacy built-in engine or a registered external receiver.
landis_run_receiver <- function(run) {
  if (!inherits(run,"landisR_coupled_run")) stop("Expected a coupled run.")
  succession <- Filter(function(e) identical(e$type,"succession"),run$extensions)
  if (length(succession)) return(landis_extension_capabilities(succession[[1L]])$receiver)
  id <- run$simulation$growth_engine$id
  if (identical(id,"biomass52")) return(landisR_biomass_backend()$receiver)
  if (identical(id,"none")) return(list(version=1L,model="none",capabilities="csr.legacy"))
  NULL
}
