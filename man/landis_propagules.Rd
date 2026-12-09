\name{landis_propagules}
\alias{landis_seed_sources}
\alias{landis_normalize_serotiny_traits}
\alias{landis_regeneration_sources}
\alias{landis_serotiny_sources}
\alias{landis_serotiny_arrival}
\alias{landis_ward_neighborhood}
\alias{landis_ward2019_support_limit}
\alias{landis_ward_kernel}
\alias{landis_ward_probability}
\title{Common deterministic propagule and dispersal services}
\description{Inspect mature cohorts and calculate potential seed arrival, without consuming RNG or creating cohorts.}
\usage{
landis_seed_sources(simulation, cells = simulation$ctx$ids,
                    positive_biomass = TRUE, ordinary = FALSE)
landis_normalize_serotiny_traits(species)
landis_regeneration_sources(mortality, species, fire = FALSE)
landis_serotiny_sources(simulation, cells,
                        traits = simulation$ctx$config$species)
landis_serotiny_arrival(simulation, sources,
                        traits = simulation$ctx$config$species,
                        variant = "ward2019")
landis_ward_neighborhood(cell_length, max_seed_distance)
landis_ward2019_support_limit(maximum, cell_length)
landis_ward_kernel(distance, effective, maximum, cell_length)
landis_ward_probability(mature, active, targets, effective, maximum,
  cell_length, neighborhood, variant = c("ward2019", "ward2022"))
}
\arguments{
\item{simulation}{Current forest state, before fire for source capture.}
\item{cells}{Active cell identifiers.}
\item{positive_biomass}{Require positive projected biomass.}
\item{ordinary}{If TRUE, omit strict serotinous species from ordinary sexual sources.}
\item{species,traits}{Species table with required maturity, seed distance and reproductive traits.}
\item{mortality}{Table of killed cohorts, with cell_id, species and age.}
\item{fire}{Whether mortality arose from fire.}
\item{sources}{Table of captured cell_id and species.}
\item{variant}{Ward analytical probability variant.}
\item{cell_length,max_seed_distance,maximum,effective,distance}{Distances in metres.}
\item{mature,active}{Logical source and active matrices.}
\item{targets}{Two-column row and column matrix.}
\item{neighborhood}{Quarter-neighborhood from landis_ward_neighborhood.}
}
\details{Strict serotiny prevents ordinary sexual recruitment but not planting or eligible vegetative reproduction. The local mode releases propagules only within the source cell; kernel mode permits arrival at other active cells. Capture pre-fire sources before mortality. Arrival is not establishment, and the model-specific receiver owns biological constraints, cohort creation and stochastic decisions. In PnET, explicit traits activate a new scientific mode, and post-fire arrival currently requires the native ordered Fire adapter.}
\value{A source or probability table, a normalized species table, a neighborhood, or numeric probabilities or distances.}
\seealso{\code{\link{serotiny}}}
