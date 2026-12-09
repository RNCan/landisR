\name{landis_recruitment_policy}
\alias{landis_set_establishment}
\alias{landis_recruitment_policy}
\alias{landis_recruitment_allowed}
\alias{landis_recruitment_prepare}
\alias{landis_recruitment_filter_mask}
\title{Schedule recruitment restrictions}
\description{Store sparse, serializable recruitment directives without removing existing cohorts or modifying the active landscape.}
\usage{
landis_set_establishment(x, cells, species = NULL, allow = FALSE,
                         from = NULL, until = Inf)
landis_recruitment_policy(x, year = NULL)
landis_recruitment_allowed(policy, cells, species)
landis_recruitment_prepare(simulation, year,
  policy = landis_recruitment_policy(simulation, year))
landis_recruitment_filter_mask(mask, policy, ids, species)
}
\arguments{
\item{x,simulation}{Simulation, or for the public scheduling and inspection functions, a coupled run.}
\item{cells,ids}{Active cell identifiers.}
\item{species}{Species codes; NULL for all species when scheduling an exclusion.}
\item{allow}{Logical, whether to permit recruitment.}
\item{from,until,year}{Succession end-boundary years. The first and last years are inclusive. NULL selects the next boundary. Inf makes the rule permanent.}
\item{policy}{Resolved policy at the boundary.}
\item{mask}{Integer recruitment bit masks (up to 30 species).}
}
\details{A cell-wide block takes precedence over a species-specific permission. For a matching cell/species scope, the latest active rule wins. Blocks take precedence over existing Harvest planting directives and do not alter existing cohorts. These directives do not remove historical exclusions stored separately by Harvest. This API does not schedule planting. Harvest retains its planting directives; model-specific establishment and cohort creation rules still apply.}
\value{A modified simulation or coupled run, a resolved policy list, a logical vector, or a filtered integer mask, depending on the function.}
