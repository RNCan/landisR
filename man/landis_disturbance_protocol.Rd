\name{landis_disturbance_producer}
\alias{landis_disturbance_producer}
\alias{landis_disturbance_transaction}
\alias{landis_prepare_disturbances}
\alias{landis_disturbance_requests}
\title{Ordered disturbance producer protocol (candidate)}
\description{Low-level developer services for ordered disturbance requests and segmented commits. The receiver owns the scientific application and state synchronization.}
\usage{
landis_disturbance_producer(extension, kind, segmented = FALSE, update_state = NULL)
landis_disturbance_transaction(extension, before, extension_state, year,
  apply_segment, segmented = FALSE, require_segments = FALSE)
landis_prepare_disturbances(extensions, simulation, prepare_ids, verify_rng)
landis_disturbance_requests(requests, active_cells)
}
\arguments{
\item{extension, extensions}{A disturbance extension or named list of extensions.}
\item{kind}{Producer kind identifier. Use custom for an explicit integer biomass journal not representing fire, harvest or BDA.}
\item{update_state}{Optional pure function of persistent producer state, simulation and model-specific arguments, returning a replacement state without draws or changes to the simulation.}
\item{segmented, require_segments}{Whether the producer supports or requires intermediate commits.}
\item{before, simulation}{Current shared simulation.}
\item{extension_state}{Persistent state of the producer.}
\item{year}{End year of the current simulation step.}
\item{apply_segment}{Receiver callback of before, after, result and year, returning simulation, report and callbacks.}
\item{prepare_ids}{Names of extensions for which preparation hooks are enabled.}
\item{verify_rng}{Receiver function checking RNG continuation from before to after.}
\item{requests}{Ordered data frame with visit, cell_id, species, age, above, requested, prescription.}
\item{active_cells}{Valid active cell IDs.}
}
\details{Version 1 retains the historical integer biomass request format (g per square metre), visit order, transient wire fields and legacy PnET event structure. A producer computes a proposed CSR state and a journal; the receiver synchronizes its own authoritative state, never applying the same damage a second time to the CSR. No RNG draws are introduced by these services. These are developer contracts, not new ecological options. Fractional damage, arbitrary cohort identities and defoliation are not part of this candidate protocol.}
\value{A registered extension, transaction result, preparation result, or validated request data frame, respectively.}
