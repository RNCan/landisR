\name{landis_map_variables}
\alias{landis_map_variables}
\title{List standard map variables of a coupled run}
\usage{landis_map_variables(run, extension = NULL)}
\arguments{
\item{run}{A complete run returned by \code{landis_sim()}.}
\item{extension}{Exact extension name, including a nested PnET producer name, or NULL for the shared forest.}
}
\value{A data.frame with variable, source, and availability columns.}
\description{Lists standard supported map variables without restoring the native engine or expanding cohorts. Availability describes the data required, not a guarantee that a particular journal or trace was retained. Custom extension variables are defined by their event tables, not by this standard catalog.}
\seealso{\code{\link{landis_map}}}
\examples{
\dontrun{
landis_map_variables(run)
landis_map_variables(run_pnet, "pnet")
landis_map_variables(run, "fire")
}
}
