# Sparse, serializable recruitment policies. Years refer to succession end boundaries.
# No random draws, and no mutation of existing cohorts or legacy Harvest flags.
.arch34_edit <- function(x, fun) {
  if (inherits(x, "landisR_coupled_run")) { x$simulation <- fun(x$simulation); return(x) }
  fun(landisR_validate_simulation(x))
}
.arch34_year <- function(sim, year, infinite=FALSE) {
  if (infinite && identical(as.numeric(year), Inf)) return(Inf)
  step <- sim$project$canonical$timestep
  if (!is.numeric(year) || length(year)!=1L || !is.finite(year) || year<=sim$year ||
      year>sim$project$canonical$duration || (year-sim$year)%%step!=0)
    stop("Year must be a future succession boundary.",call.=FALSE)
  as.numeric(year)
}
.arch34_cells <- function(sim, cells) {
  if (!is.numeric(cells)||anyNA(cells)||any(!cells %in% sim$ctx$ids)) stop("Unknown or inactive cell.",call.=FALSE)
  unique(as.integer(cells))
}
.arch34_species <- function(sim, species) {
  if (!is.character(species)||anyNA(species)||any(!species %in% sim$ctx$config$species$species)) stop("Unknown species.",call.=FALSE)
  unique(species)
}
landis_set_establishment <- function(x, cells, species=NULL, allow=FALSE, from=NULL, until=Inf) {
  .arch34_edit(x,function(sim) {
    if (!is.logical(allow)||length(allow)!=1L||is.na(allow)) stop("allow must be TRUE or FALSE.")
    cells <- .arch34_cells(sim,cells)
    species <- if(is.null(species)) NA_character_ else .arch34_species(sim,species)
    if(!length(cells)||!length(species)) return(sim)
    first <- .arch34_year(sim,if(is.null(from)) sim$year+sim$project$canonical$timestep else from)
    last <- .arch34_year(sim,until,TRUE)
    if(last<first) stop("until precedes from.")
    rules <- expand.grid(cell_id=cells,species=species,KEEP.OUT.ATTRS=FALSE,stringsAsFactors=FALSE)
    rules$allow <- allow; rules$from <- first; rules$until <- last
    sim$recruitment_policy$rules <- rbind(sim$recruitment_policy$rules,rules)
    sim
  })
}
landis_recruitment_policy <- function(x, year=NULL) {
  sim <- if(inherits(x,"landisR_coupled_run")) x$simulation else x
  sim <- landisR_validate_simulation(sim)
  if(is.null(year)) year <- sim$year+sim$project$canonical$timestep
  if(!is.numeric(year)||length(year)!=1L||!is.finite(year)) stop("Invalid evaluation year.")
  r <- sim$recruitment_policy$rules
  if(NROW(r)) {
    r <- r[r$from<=year & r$until>=year,,drop=FALSE]
    # Last active rule for the identical scope wins. Cell-wide blocks win over species allows.
    r <- r[!duplicated(r[c("cell_id","species")],fromLast=TRUE) & !r$allow,,drop=FALSE]
  }
  whole <- as.integer(r$cell_id[is.na(r$species)])
  specific <- if(NROW(r)) r[!is.na(r$species)&!r$cell_id%in%whole,c("cell_id","species"),drop=FALSE] else data.frame(cell_id=integer(),species=character())
  list(excluded_cells=whole,excluded_species=specific)
}
landis_recruitment_allowed <- function(policy, cells, species) {
  if(length(cells)!=length(species)) stop("cells and species must have equal lengths.")
  ok <- !cells %in% policy$excluded_cells
  b <- policy$excluded_species
  if(NROW(b)) ok <- ok & !paste(cells,species,sep="\r") %in% paste(b$cell_id,b$species,sep="\r")
  ok
}
# Filter existing Harvest planting directives against the active Core policy.
# Planting production and scheduling remain the responsibility of Harvest.
landis_recruitment_prepare <- function(simulation, year, policy=landis_recruitment_policy(simulation,year)) {
  if(is.null(simulation$recruitment_policy)) return(simulation)
  p <- simulation$establishment$planting
  if(NROW(p)) {
    p <- p[landis_recruitment_allowed(policy,p$cell_id,p$species),,drop=FALSE]
    simulation$establishment$planting <- if(NROW(p)) p else NULL
  }
  simulation
}
landis_recruitment_filter_mask <- function(mask, policy, ids, species) {
  if(length(policy$excluded_cells)) mask[match(policy$excluded_cells,ids)] <- 0L
  b <- policy$excluded_species
  if(NROW(b)) {
    i <- match(b$cell_id,ids); j <- match(b$species,species)
    if(anyNA(i)||anyNA(j)||length(species)>30L) stop("Invalid recruitment mask policy.")
    for(k in seq_along(i)) mask[i[k]] <- bitwAnd(mask[i[k]],bitwNot(bitwShiftL(1L,j[k]-1L)))
  }
  mask
}
# Deterministic inspection of mature propagule sources. Decode only states used
# by requested cells; no full landscape cohort expansion or RNG.
landis_seed_sources <- function(simulation,cells=simulation$ctx$ids,positive_biomass=TRUE,ordinary=FALSE) {
  simulation <- landisR_validate_simulation(simulation)
  cells <- .arch34_cells(simulation,cells)
  sp <- simulation$ctx$config$species
  if(!"maturity"%in%names(sp)||any(!is.finite(sp$maturity))) stop("Species maturity is required.")
  if(!is.logical(positive_biomass)||length(positive_biomass)!=1L||is.na(positive_biomass)) stop("Invalid positive_biomass.")
  if(!is.logical(ordinary)||length(ordinary)!=1L||is.na(ordinary)) stop("Invalid ordinary flag.")
  strict <- if(ordinary) landis_normalize_serotiny_traits(sp)$serotiny_type=="strict" else rep(FALSE,nrow(sp))
  csr <- landis_csr(simulation); st <- csr$states; pos <- csr$cell_state[match(cells,csr$cell_id)]
  u <- unique(pos)
  sources <- lapply(u,function(i) {
    a <- st$offset[i]+1L; b <- st$offset[i+1L]
    if(a>b) return(integer())
    k <- seq.int(a,b); j <- st$species_id[k]+1L
    unique(j[!strict[j] & st$age[k]>=sp$maturity[j] & (!positive_biomass | st$biomass[k]>0)])
  })
  z <- sources[match(pos,u)]
  data.frame(cell_id=rep(cells,lengths(z)),species=as.character(sp$species[unlist(z,use.names=FALSE)]),stringsAsFactors=FALSE)
}
# Potential post-disturbance signals, not establishment or actual reproduction.
landis_regeneration_sources <- function(mortality, species, fire=FALSE) {
  if(!is.data.frame(mortality)||!all(c("cell_id","species","age")%in%names(mortality))||
     !is.logical(fire)||length(fire)!=1L||is.na(fire)) stop("Invalid mortality or fire flag.")
  if(!all(c("species","maturity","post_fire_regeneration","min_sprout_age","max_sprout_age","vegetative_probability")%in%names(species))) stop("Missing regeneration traits.")
  j <- match(mortality$species,species$species)
  if(anyNA(j)||any(!is.finite(mortality$age))||any(mortality$age<1)) stop("Invalid mortality traits.")
  type <- landis_normalize_serotiny_traits(species)$serotiny_type[j]
  sero <- fire & type!="none" & mortality$age>=species$maturity[j]
  sprout <- .landisR_sprout_eligible(mortality$age, species$post_fire_regeneration[j], species$min_sprout_age[j], species$max_sprout_age[j], fire) & species$vegetative_probability[j]>0
  if(anyNA(sero)||anyNA(sprout)) stop("Missing regeneration trait values.")
  unique(data.frame(cell_id=c(mortality$cell_id[sero],mortality$cell_id[sprout]),species=c(as.character(mortality$species[sero]),as.character(mortality$species[sprout])),mechanism=c(rep("serotiny",sum(sero)),rep("resprout",sum(sprout))),stringsAsFactors=FALSE))
}

landis_normalize_serotiny_traits <- function(species) {
  if (!is.data.frame(species) || !"species" %in% names(species)) {
    stop("species doit etre un data.frame contenant la colonne species.",
         call. = FALSE)
  }

  n <- nrow(species)
  if (!n) return(species)

  has_post_fire <- "post_fire_regeneration" %in% names(species)
  post_fire <- if (has_post_fire) {
    tolower(trimws(as.character(species$post_fire_regeneration)))
  } else {
    rep("none", n)
  }
  post_fire[is.na(post_fire) | !nzchar(post_fire)] <- "none"

  default_type <- ifelse(post_fire == "serotiny", "facultative", "none")

  if (!"serotiny_type" %in% names(species)) {
    species$serotiny_type <- default_type
  } else {
    x <- tolower(trimws(as.character(species$serotiny_type)))
    missing <- is.na(x) | !nzchar(x)
    x[missing] <- default_type[missing]
    species$serotiny_type <- x
  }

  valid_type <- c("none", "facultative", "strict")
  if (any(!species$serotiny_type %in% valid_type)) {
    bad <- unique(species$serotiny_type[!species$serotiny_type %in% valid_type])
    stop(
      "serotiny_type invalide : ", paste(bad, collapse = ", "),
      ". Valeurs permises : none, facultative, strict.",
      call. = FALSE
    )
  }

  default_dispersal <- ifelse(species$serotiny_type == "none", "none", "local")

  if (!"serotiny_dispersal" %in% names(species)) {
    species$serotiny_dispersal <- default_dispersal
  } else {
    x <- tolower(trimws(as.character(species$serotiny_dispersal)))
    missing <- is.na(x) | !nzchar(x)
    x[missing] <- default_dispersal[missing]
    species$serotiny_dispersal <- x
  }

  valid_disp <- c("none", "local", "kernel")
  if (any(!species$serotiny_dispersal %in% valid_disp)) {
    bad <- unique(species$serotiny_dispersal[
      !species$serotiny_dispersal %in% valid_disp
    ])
    stop(
      "serotiny_dispersal invalide : ", paste(bad, collapse = ", "),
      ". Valeurs permises : none, local, kernel.",
      call. = FALSE
    )
  }

  if (any(species$serotiny_type == "none" &
          species$serotiny_dispersal != "none")) {
    stop(
      "Une espece avec serotiny_type='none' doit avoir ",
      "serotiny_dispersal='none'.",
      call. = FALSE
    )
  }

  if (any(species$serotiny_type != "none" &
          species$serotiny_dispersal == "none")) {
    stop(
      "Une espece serotineuse doit utiliser serotiny_dispersal='local' ",
      "ou 'kernel'.",
      call. = FALSE
    )
  }

  species
}

# Ordinary sources exclude strict species; fire capture uses all mature sources.
landis_serotiny_sources <- function(simulation, cells, traits=simulation$ctx$config$species) {
  traits <- landis_normalize_serotiny_traits(traits)
  if (!length(cells) || !any(traits$serotiny_type!="none"))
    return(data.frame(cell_id=integer(),species=character()))
  z <- landis_seed_sources(simulation,cells)
  z[z$species %in% traits$species[traits$serotiny_type!="none"],,drop=FALSE]
}
# Deterministic arrival only; callers own RNG, establishment and cohort creation.
landis_serotiny_arrival <- function(simulation,sources,traits=simulation$ctx$config$species,variant="ward2019") {
  traits <- landis_normalize_serotiny_traits(traits)
  if(!is.data.frame(sources)||!all(c("cell_id","species")%in%names(sources))) stop("Invalid serotinous sources.")
  if(any(!sources$cell_id%in%simulation$ctx$ids)||any(!sources$species%in%traits$species)) stop("Invalid source identities.")
  ids <- simulation$ctx$ids; nr <- simulation$ctx$nrow; nc <- simulation$ctx$ncol
  if(!NROW(sources)) return(data.frame(cell_id=integer(),species=character(),probability=double()))
  active <- targets <- NULL
  out <- list()
  for(j in which(traits$serotiny_type!="none")) {
    sp <- as.character(traits$species[j]); src <- unique(sources$cell_id[sources$species==sp])
    if(!length(src)) next
    if(traits$serotiny_dispersal[j]=="local") {out[[sp]] <- data.frame(cell_id=src,species=sp,probability=1);next}
    effective <- traits$effective_seed_distance[j]; maximum <- traits$max_seed_distance[j]
    if(!length(effective)||!length(maximum)) stop("Kernel dispersal requires seed distances.")
    if(is.null(active)) {active <- matrix(FALSE,nr,nc); active[ids] <- TRUE; targets <- cbind((ids-1L)%%nr+1L,(ids-1L)%/%nr+1L)}
    mature <- matrix(FALSE,nr,nc); mature[src] <- TRUE
    prob <- landis_ward_probability(mature,active,targets,effective,maximum,simulation$ctx$config$cell_length,
      landis_ward_neighborhood(simulation$ctx$config$cell_length,maximum),variant)
    keep <- prob>0
    if(any(keep)) out[[sp]] <- data.frame(cell_id=ids[keep],species=sp,probability=prob[keep])
  }
  if(!length(out)) return(data.frame(cell_id=integer(),species=character(),probability=double()))
  z <- do.call(rbind,out);rownames(z)<-NULL;z
}
