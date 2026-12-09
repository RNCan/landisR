# ARCH0506: lifecycle contracts. Providers retain authority over native state.
landis_extension_lifecycle <- function(extension, initialize_project=NULL, persistence=NULL,
                                       apply_update=NULL, inspect=NULL, update=NULL) {
  stopifnot(inherits(extension,"landisR_extension"))
  for(f in list(initialize_project,apply_update,inspect,update))
    if(!is.null(f)&&!is.function(f)) stop("Invalid lifecycle callback.")
  if(!is.null(persistence)) {
    if(!is.list(persistence)||!identical(names(persistence),c("package","save","load")) ||
       !all(vapply(persistence,function(v)is.character(v)&&length(v)==1L&&!is.na(v)&&nzchar(v),logical(1))))
      stop("Invalid persistence provider.")
  }
  attr(extension,"landis_project_initializer") <- initialize_project
  attr(extension,"landis_lifecycle") <- list(persistence=persistence,apply_update=apply_update,inspect=inspect,update=update)
  extension
}
landisR_initialize_with_extensions <- function(project, extensions, seed, ...) {
  if(!is.null(extensions) && !is.list(extensions)) stop("Expected a named extension list.")
  if(length(extensions) && (is.null(names(extensions))||anyNA(names(extensions))||any(!nzchar(names(extensions)))||anyDuplicated(names(extensions))|| !all(vapply(extensions,inherits,logical(1),"landisR_extension")))) stop("Invalid extension list.")
  # Explicit historical succession argument retains its established behavior.
  if("succession" %in% names(list(...))) return(landis_initialize(project,seed=seed,...))
  s <- Filter(function(e) identical(e$type,"succession"),extensions)
  if(length(s)>1L) stop("Only one succession model may be selected.")
  f <- if(length(s)) attr(s[[1L]],"landis_project_initializer",exact=TRUE) else NULL
  if(is.null(f)) return(landis_initialize(project,seed=seed,...))
  landisR_validate_simulation(f(project,seed,...))
}
landisR_run_succession <- function(run) {
  ids <- names(Filter(function(e) identical(e$type,"succession"),run$extensions))
  if(length(ids)>1L) stop("Multiple succession extensions.")
  ids
}
landisR_lifecycle <- function(extension) attr(extension,"landis_lifecycle",exact=TRUE)
landis_apply <- function(simulation, update) {
  if(!inherits(simulation,"landisR_coupled_run")) return(.landisR_apply_simulation(simulation,update))
  run <- simulation; id <- landisR_run_succession(run)
  if(length(id)) {
    e <- run$extensions[[id]]; hook <- landisR_lifecycle(e)$apply_update
    if(is.function(hook)) return(hook(run,update,id))
    # Never edit only a native receiver's projection.
    cap <- landis_extension_capabilities(e)$receiver$capabilities
    if("physiology" %in% cap || !is.null(landisR_lifecycle(e)$persistence) ||
       inherits(run$extension_states[[id]],c("pnet_file_checkpoint","pnet_checkpoint")) ||
       (is.list(run$extension_states[[id]]) && inherits(run$extension_states[[id]]$checkpoint,c("pnet_file_checkpoint","pnet_checkpoint"))))
      stop("This receiver needs its own cohort-update hook; rebuild with a compatible extension.")
  }
  run$simulation <- .landisR_apply_simulation(run$simulation,update)
  run
}
# State-only producer hooks work for both top-level and receiver-owned states.
landisR_extension_location <- function(run, extension) {
  stopifnot(inherits(run,"landisR_coupled_run"),is.character(extension),length(extension)==1L,!is.na(extension),nzchar(extension))
  owners <- names(Filter(function(e) extension %in% names(attr(e,"landis_nested_producers",exact=TRUE)),run$extensions))
  direct <- extension %in% names(run$extensions)
  if(length(owners)+as.integer(direct)!=1L) stop("Unknown or ambiguous extension ID: ",extension)
  if(direct) return(list(owner=extension,nested=FALSE,hook=attr(run$extensions[[extension]],"landis_parameter_state_update",exact=TRUE)))
  owner <- owners[[1L]]
  list(owner=owner,nested=TRUE,hook=attr(run$extensions[[owner]],"landis_nested_producers",exact=TRUE)[[extension]])
}
landis_extension_state <- function(run, extension) {
  loc <- landisR_extension_location(run,extension)
  if(loc$nested) return(run$extension_states[[loc$owner]]$disturbances[[extension]])
  f <- landisR_lifecycle(run$extensions[[extension]])$inspect
  if(is.function(f)) f(run,extension) else run$extension_states[[extension]]
}
landis_extension_update <- function(run, extension, ...) {
  loc <- landisR_extension_location(run,extension)
  if(is.function(loc$hook)) {
    if(run$simulation$year >= run$simulation$project$canonical$duration) stop("Cannot update a finished simulation.")
    z <- loc$hook(landis_extension_state(run,extension),run$simulation,...)
    if(loc$nested) run$extension_states[[loc$owner]]$disturbances[extension] <- list(z)
    else run$extension_states[extension] <- list(z)
    return(run)
  }
  if(loc$nested) stop("This disturbance has no boundary parameter-update hook.")
  f <- landisR_lifecycle(run$extensions[[extension]])$update
  if(!is.function(f)) stop("This extension has no boundary parameter-update hook.")
  f(run,extension,...)
}
# A versioned outer envelope; providers save their own resources. Exact versions
# are checked on restore. Only trusted R objects/bundles may be loaded.
landisR_bundle_files <- function(path) {
  files <- sort(list.files(path,recursive=TRUE,all.files=TRUE,no..=TRUE))
  files <- setdiff(files,"integrity.csv")
  data.frame(path=files,bytes=as.double(file.info(file.path(path,files))$size),
             md5=unname(tools::md5sum(file.path(path,files))),stringsAsFactors=FALSE)
}
landisR_bundle_packages <- function() {
  pkgs <- sort(grep("^landisR($|[.])",loadedNamespaces(),value=TRUE))
  data.frame(package=pkgs,version=vapply(pkgs,function(p) as.character(getNamespaceVersion(p)),""),stringsAsFactors=FALSE)
}
landis_save <- function(run,path) {
  if(!inherits(run,"landisR_coupled_run")) stop("Save a complete coupled run (landis_sim(..., steps=0) or a completed step).")
  stopifnot(is.character(path),length(path)==1L,!is.na(path),nzchar(path))
  dir.create(dirname(path),recursive=TRUE,showWarnings=FALSE)
  path <- file.path(normalizePath(dirname(path),winslash="/",mustWork=TRUE),basename(path))
  if(file.exists(path)||dir.exists(path)) stop("Save directory already exists.")
  tmp <- tempfile(".landis_bundle_",tmpdir=dirname(path));stopifnot(dir.create(tmp))
  on.exit(unlink(tmp,recursive=TRUE),add=TRUE)
  ids <- names(Filter(function(e)!is.null(landisR_lifecycle(e)$persistence),run$extensions))
  if(length(ids)>1L) stop("Multiple external persistence providers are not supported by bundle-v1.")
  provider <- NULL
  if(length(ids)) {
    provider <- landisR_lifecycle(run$extensions[[ids]])$persistence
    getExportedValue(provider$package,provider$save)(run,file.path(tmp,"provider"),extension=ids)
  } else {
    id <- landisR_run_succession(run)
    if(length(id)) {
      e <- run$extensions[[id]]; z <- run$extension_states[[id]]
      if("physiology" %in% landis_extension_capabilities(e)$receiver$capabilities ||
         inherits(z,c("pnet_file_checkpoint","pnet_checkpoint")) ||
         (is.list(z)&&inherits(z$checkpoint,c("pnet_file_checkpoint","pnet_checkpoint"))))
        stop("Native receiver has no persistence hook. Use its historical portable save API.")
    }
    saveRDS(run,file.path(tmp,"run.rds"))
  }
  saveRDS(list(format="landis-bundle-v1",provider=provider,packages=landisR_bundle_packages()),file.path(tmp,"bundle.rds"))
  m <- landisR_bundle_files(tmp);stopifnot(nrow(m)>0L,!anyNA(m))
  utils::write.csv(m,file.path(tmp,"integrity.csv"),row.names=FALSE)
  if(file.exists(path)||dir.exists(path)||!file.rename(tmp,path)) stop("Cannot commit save directory.")
  invisible(path)
}
landis_load <- function(path) {
  path <- normalizePath(path,winslash="/",mustWork=TRUE)
  m <- utils::read.csv(file.path(path,"integrity.csv"),stringsAsFactors=FALSE)
  current <- landisR_bundle_files(path)
  if(!identical(names(m),names(current))||anyNA(m)||anyDuplicated(m$path)||
     !identical(m$path,current$path)||!identical(as.double(m$bytes),current$bytes)||!identical(m$md5,current$md5))
    stop("Missing, unexpected or corrupt bundle file.")
  meta <- readRDS(file.path(path,"bundle.rds"))
  if(!identical(meta$format,"landis-bundle-v1")) stop("Unknown landisR bundle format.")
  for(i in seq_len(nrow(meta$packages))) {
    p <- meta$packages$package[i]
    if(!requireNamespace(p,quietly=TRUE)||!identical(as.character(getNamespaceVersion(p)),meta$packages$version[i]))
      stop("Incompatible package version: ",p,"; expected ",meta$packages$version[i])
  }
  provider <- meta$provider
  run <- if(is.null(provider)) readRDS(file.path(path,"run.rds")) else
    getExportedValue(provider$package,provider$load)(file.path(path,"provider"))
  if(!inherits(run,"landisR_coupled_run")) stop("Invalid coupled run.")
  landisR_validate_simulation(run$simulation)
  run
}
