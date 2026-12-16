# Non-square grid with inactive cells: deliberately catches transpositions,
# wrong cell numbering, and accidental zero-filling of inactive cells.
map_test_run <- function() {
  g <- expand.grid(row = 1:2, col = 1:3)
  g$cell_id <- seq_len(nrow(g)); g$active <- g$cell_id %in% c(1L, 3L, 4L, 6L)
  p <- landis_build_landscape(g, duration = 20L, timestep = 10L,
                            cell_length = 100, species = data.frame(species = c("PINE", "FIR")))
  s <- landis_initialize(p, seed = 4357L)
  s <- landis_apply(s, landis_update(cohorts = data.frame(cell_id = c(1L, 4L),
                   species = c("PINE", "FIR"), age = c(30L, 50L), biomass = c(100, 200))))
  landis_sim(s, steps = 2L, progress = FALSE)
}
map_test_extension <- function(kind) {
  landis_disturbance_producer(landis_extension(function(simulation, state, year)
    list(simulation = simulation, state = state)), kind)
}
map_test_vector <- function(run, variable, extension = NULL, ...) {
  as.numeric(landis_map(run, variable = variable, extension = extension, plot = FALSE, ...))
}
map_test_attach <- function(run, id, kind, state, events) {
  run$extensions[id] <- list(map_test_extension(kind))
  run$extension_states[id] <- list(state)
  run$events[id] <- list(events)
  run
}

test_that("coupled run uses the existing shared forest maps", {
  run <- map_test_run()
  expect_identical(landis_map(run, plot = FALSE), landis_map(run$simulation, plot = FALSE))
  expect_equal(map_test_vector(run, "TotalBiomass"), c(100, NA, 0, 200, NA, 0))
  expect_equal(map_test_vector(run, "AGE_MAX"), c(30, NA, 0, 50, NA, 0))
  expect_equal(map_test_vector(run, "TotalBiomass", species = "PINE", age = c(20,40)),
               c(100, NA, 0, 0, NA, 0))
  expect_error(landis_map(run, year = 10L, plot = FALSE), "current state")
  expect_error(landis_map(run, extension = "absent", plot = FALSE), "Unknown")
  expect_true(all(c("PINE", "FIR", "TotalBiomass", "AGE_MAX") %in% landis_map_variables(run)$variable))
})

test_that("Fire maps use event years and preserve the active mask", {
  run <- map_test_run()
  e1 <- list(burned = data.frame(cell_id = c(6L, 1L), severity = c(4L, 2L)))
  e2 <- list(burned = data.frame(cell_id = integer(), severity = integer()))
  ignition <- list(cell_id = c(1L, 3L, 4L, 6L), last_fire_year = c(10, -10, -5, 10))
  state <- list(prepared = structure(list(model = list(prepared = list(ignition = ignition))),
                                   class = "landisR_fire_basefire_prepared_profile"))
  run <- map_test_attach(run, "wildfire", "fire", state, list(`10` = e1, `20` = e2))
  expect_equal(map_test_vector(run, "severity", "wildfire", year = 10L), c(2, NA, 0, 0, NA, 4))
  expect_equal(map_test_vector(run, "burned", "wildfire", year = 10L), c(1, NA, 0, 0, NA, 1))
  expect_equal(map_test_vector(run, "severity", "wildfire"), c(0, NA, 0, 0, NA, 0))
  expect_equal(map_test_vector(run, "time_since_fire", "wildfire"), c(10, NA, 30, 25, NA, 10))
  expect_error(landis_map(run, extension = "wildfire", variable = "time_since_fire", year = 10L, plot = FALSE), "current state")
  expect_error(landis_map(run, extension = "wildfire", variable = "severity", year = 15L, plot = FALSE), "boundary")
  expect_error(landis_map(run, extension = "wildfire", variable = "severity", year = 0L, plot = FALSE), "year 0")
  expect_error(landis_map(run, extension = "wildfire", variable = "severity", cells = 2L, plot = FALSE), "inactive")
  d <- landis_map(run, extension = "wildfire", variable = "severity", cells = c(6L,1L), year = 10L,
                  output = "data.frame", plot = FALSE)
  expect_equal(d$cell_id, c(6L,1L)); expect_equal(d$value, c(4,2))
  expect_equal(c(attr(d,"landisR_grid_nrow"), attr(d,"landisR_grid_ncol")), c(2L,3L))
})

test_that("BDA distinguishes no mortality, absent trace and multiple agents", {
  run <- map_test_run()
  ev <- list(agent = "one", sites = data.frame(cell_id = 3L, severity = 2L,
    biomass_killed = 40, cohorts_killed = 2L, cfs_killed = 1L),
    trace = data.frame(cell_id = c(6L,1L), bdp = c(.8,.3), severity_code = c(1L,1L)))
  run <- map_test_attach(run, "insects", "bda", list(agents = list(one = list(), two = list())),
                         list(`10` = list(one = ev)))
  expect_error(landis_map(run, extension = "insects", variable = "severity", year = 10L, plot = FALSE), "Specify agent")
  expect_equal(map_test_vector(run, "severity", "insects", year = 10L, agent = "one"), c(0,NA,2,0,NA,0))
  expect_equal(map_test_vector(run, "biomass_killed", "insects", year = 10L, agent = "one"), c(0,NA,40,0,NA,0))
  expect_equal(map_test_vector(run, "BDP", "insects", year = 10L, agent = "one"), c(.3,NA,NA,NA,NA,.8))
  expect_equal(map_test_vector(run, "severity", "insects", year = 10L, agent = "two"), c(0,NA,0,0,NA,0))
  expect_true(all(is.na(map_test_vector(run, "bdp", "insects", agent = "one"))))
  expect_error(landis_map(run, extension = "insects", variable = "bdp", agent = "wrong", plot = FALSE), "Unknown BDA agent")
  run$events$insects[["10"]]$one$trace <- data.frame()
  expect_error(landis_map(run, extension = "insects", variable = "bdp", year = 10L, agent = "one", plot = FALSE), "trace not retained")
})

test_that("Harvest maps selection and repeat visits, not assumed removals", {
  run <- map_test_run()
  ev <- data.frame(Prescription = c("CUT", "THIN"), cells = I(list(c(4L,6L), c(4L,1L))))
  run <- map_test_attach(run, "logging", "harvest", list(), list(`10` = ev))
  expect_equal(map_test_vector(run,"visits","logging",year=10L), c(1,NA,0,2,NA,1))
  expect_equal(map_test_vector(run,"selected","logging",year=10L), c(1,NA,0,1,NA,1))
  expect_equal(map_test_vector(run,"selected","logging",year=10L,prescription="CUT"), c(0,NA,0,1,NA,1))
  expect_equal(map_test_vector(run,"visits","logging"), c(0,NA,0,0,NA,0))
  expect_error(landis_map(run,extension="logging",variable="biomass_removed",plot=FALSE),"not removal mass")
})

test_that("Custom event tables are spatial, sparse and strict", {
  run <- map_test_run()
  run <- map_test_attach(run, "custom", "custom", list(),
    list(`10` = list(map = data.frame(row=c(2L,1L),col=c(3L,1L),metric=c(7,3)))))
  before <- serialize(run,NULL)
  expect_equal(map_test_vector(run,"metric","custom",year=10L), c(3,NA,NA,NA,NA,7))
  expect_identical(serialize(run,NULL),before)
  run$events$custom[["10"]]$map <- data.frame(cell_id=c(1L,1L),metric=c(2,3))
  expect_error(landis_map(run,extension="custom",variable="metric",year=10L,plot=FALSE),"Multiple map values")
  run$events$custom[["10"]]$map <- data.frame(cell_id=2L,metric=2)
  expect_error(landis_map(run,extension="custom",variable="metric",year=10L,plot=FALSE),"inactive")
})

test_that("PnET maps checkpoint site values and filtered cohort sums, nested journals", {
  run <- map_test_run()
  fake <- landis_extension(function(simulation,state,year) list(simulation=simulation,state=state),type="succession")
  fake <- landis_succession_receiver(fake,"pnet401","physiology")
  fake <- landis_extension_lifecycle(fake,inspect=function(run,id) list(time=run$simulation$year,
    sites=data.frame(row=c(2L,1L,2L,1L),col=c(3L,1L,2L,2L),lai=c(6,1,4,3)),
    cohorts=data.frame(row=c(1L,1L,1L,2L),col=c(1L,1L,1L,2L),
      species=c("PINE","PINE","FIR","FIR"),age=c(10L,20L,20L,50L),nsc=c(2,3,5,9))))
  attr(fake,"landis_nested_producers") <- list(feu=NULL, logging=NULL, bugs=NULL)
  run$extensions$physiology <- fake
  run$extension_states$physiology <- list(disturbances=list(
    feu=list(prepared=structure(list(),class="landisR_fire_basefire_prepared_profile")),
    logging=list(topology=list(),history=NULL,seed=1L,rng_offset=0,timestep=10L),
    bugs=list(schedule=list(),topology=list())))
  run$events$physiology <- list(`10`=list(disturbances=list(
    feu=list(events=list(burned=data.frame(cell_id=4L,severity=5L))),
    logging=list(events=data.frame(Prescription="CUT",cells=I(list(6L)))),
    bugs=list(events=list(agent="a",sites=data.frame(cell_id=1L,severity=3L))))))
  expect_equal(map_test_vector(run,"lai","physiology"), c(1,NA,3,4,NA,6))
  expect_equal(map_test_vector(run,"nsc","physiology"), c(10,NA,0,9,NA,0))
  expect_equal(map_test_vector(run,"nsc","physiology",species="PINE",age=c(15,25)), c(3,NA,0,0,NA,0))
  expect_error(landis_map(run,extension="physiology",variable="lai",species="PINE",plot=FALSE),"cannot be filtered")
  expect_error(landis_map(run,extension="physiology",variable="lai",year=10L,plot=FALSE),"current state")
  expect_equal(map_test_vector(run,"severity","feu",year=10L), c(0,NA,0,5,NA,0))
  expect_equal(map_test_vector(run,"selected","logging",year=10L), c(0,NA,0,0,NA,1))
  expect_equal(map_test_vector(run,"severity","bugs",year=10L), c(3,NA,0,0,NA,0))
  expect_true(all(c("nsc","lai") %in% landis_map_variables(run,"physiology")$variable))
})
