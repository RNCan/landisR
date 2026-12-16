\name{landis_map}
\alias{landis_map}
\title{Display or return a spatial map from landisR}
\usage{
landis_map(
  x,
  year = NULL,
  variable = "TotalBiomass",
  species = NULL,
  age = NULL,
  cells = NULL,
  output = c("matrix", "data.frame", "SpatRaster"),
  plot = TRUE,
  engine = c("auto", "terra", "base"),
  grid_nrow = NULL,
  grid_ncol = NULL,
  cell_length = NULL,
  fill = NA_real_,
  main = NULL,
  col = NULL,
  axes = FALSE,
  ...,
  extension = NULL,
  agent = NULL,
  prescription = NULL
)
}
\arguments{
\item{x}{A coupled \code{landis_sim()} run, a \code{landisR_run}, \code{landisR_simulation}, \code{landisR_project}, or spatial data.frame.}
\item{year}{Simulation boundary year. \code{NULL} uses the current year of a coupled run or simulation, or the latest compatible saved state of a legacy run. Historic extension journals are available where documented.}
\item{variable}{Cell-level numeric output, commonly \code{"TotalBiomass"}, \code{"AGE_MAX"}, or a species identifier.}
\item{species}{Optional species identifier. With \code{age}, filters cohort biomass.}
\item{age}{Optional exact age or inclusive \code{c(min, max)} interval.}
\item{cells}{Optional active cell IDs.}
\item{output}{Return type: matrix, data.frame, or SpatRaster.}
\item{plot}{Display the map immediately.}
\item{engine}{Plot backend. Auto uses terra when available and base graphics otherwise.}
\item{grid_nrow,grid_ncol}{Optional complete grid dimensions for standalone data.frames.}
\item{cell_length}{Optional cell length for relative SpatRaster coordinates.}
\item{fill}{Value for unmapped cells, normally \code{NA_real_}.}
\item{main}{Plot title.}
\item{col}{Color vector.}
\item{axes}{Whether to draw axes.}
\item{...}{Additional plotting arguments.}
\item{extension}{Exact name of a succession, disturbance or output extension in the coupled run. May be nested under PnET. Default NULL maps the shared forest.}
\item{agent}{Name of a BDA agent. Required when the extension contains multiple agents.}
\item{prescription}{Optional exact Harvest prescription name for selection and visit maps.}
}
\value{
A matrix, data.frame, or terra SpatRaster. When \code{plot=TRUE}, the object is returned invisibly.
}
\description{
Maps saved or interactive landisR cell state without manual reshaping. Biomass and AGE_MAX use compact state. Age-filtered cohort biomass uses checkpoint/cohort state.
}
\details{
With \code{extension}, the following standard variables are supported (see
\code{\link{landis_map_variables}}). Named extension arguments must follow
\code{...}; existing positional plotting arguments are unchanged.
\describe{
\item{Core and Biomass}{TotalBiomass (g/m2), AGE_MAX (years), and species
biomass. With age, filter cohorts as in earlier versions.}
\item{PnET}{Current checkpoint only: n_cohorts, water, snow, lai, par,
surface_water, frozen_depth, frozen_water, litter, woody, litter_decay,
woody_decay, heterotrophic_respiration; plus biomass_internal, foliage and
nsc summed over cohorts per cell. Only cohort sums accept species and age
filters. Values use the native PnET state units and meaning; internal biomass
is not an additional pool to add to projected living aboveground biomass.
No root-biomass column or historical monthly state is synthesized.}
\item{Fire}{burned (0/1) and severity from the journal for a completed step;
last_fire_year and time_since_fire (years) from current Fire memory only.
Initial fire history may contain model-inferred dates.}
\item{BDA}{disturbed (0/1), severity (0 to 3), cohorts_killed, cfs_killed,
biomass_killed (living density, g/m2) per agent and completed step. The raw
srd, modified_srd, nrd, bdp and their available encoded trace columns
require trace_cells in bda_extension(). Use trace_cells = 'all' for complete
coverage during outbreaks. severity_code follows native 1 + severity coding.
No outbreak gives zero damage and NA resource/potential values. Partial
traces leave unobserved cells NA. BDP, SRD and NRD aliases are accepted.}
\item{Harvest}{selected (0/1) and visits (number of selections) by step,
optionally by prescription. Selection is not proof of positive removal;
planting-only or no-effect visits can be selected. The standard journal does
not retain removal density per cell.}
\item{Custom or output extension}{Return an event data.frame or events$map
with cell_id or row and col, and one numeric/logical value per cell. Missing
cells are NA and duplicate cell rows are rejected.}
}
All extension maps use the complete Core grid; nonactive and unselected
cells are NA by default. No stochastic draws or advancement of the simulation
are performed. BDA/Fire/Harvest step maps are not cumulative. Physiological
maps restore the current PnET checkpoint and may be expensive for large grids.
For historical forest or PnET maps, load the corresponding saved checkpoint.
When no finite values exist, use plot=FALSE to retrieve the missing-value map.

The current canonical beta format retains row/column geometry and cell length but not the original raster CRS or origin. SpatRaster output therefore uses relative grid coordinates unless georeferencing metadata are added in a future input format.
}
\examples{
\dontrun{
landis_map(sim, year = 100, variable = "TotalBiomass")
landis_map(sim, year = 100, species = "PICE.MAR")
landis_map(sim, year = 100, variable = "AGE_MAX")
landis_map(sim, year = 100, species = "PICE.MAR", age = c(80, 120))
landis_map(run_pnet, extension = "pnet", variable = "lai")
landis_map(run_pnet, extension = "pnet", variable = "nsc", species = "abiebals")
landis_map(run, extension = "fire", variable = "severity", year = 10L)
landis_map(run, extension = "bda", variable = "BDP", agent = "Agent1",
           plot = FALSE)
landis_map(run, extension = "harvest", variable = "visits", plot = FALSE)
}
}
