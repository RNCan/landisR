\name{landis_damage_contract}
\alias{landis_damage_event}
\alias{landis_damage_request}
\alias{landis_damage_receipt}
\alias{landis_apply_damage}
\alias{landis_succession_receiver}
\alias{landis_extension_capabilities}
\alias{landis_run_receiver}
\alias{landis_dispatch_disturbances}
\title{Ordered disturbance contracts and receiver declarations (candidate v1)}
\usage{
landis_damage_event(event_id, year, type, cells)
landis_damage_request(event, journal)
landis_damage_receipt(request, applied, receiver, scope = "csr_projection")
landis_apply_damage(simulation, request, receiver = "csr")
landis_succession_receiver(extension, model, capabilities = character())
landis_extension_capabilities(extension)
landis_run_receiver(run)
landis_dispatch_disturbances(disturbances, simulation, states,
  receiver_state, year, receive)
}
\arguments{
\item{event_id}{Nonempty event identifier, unique within the caller's run.}
\item{year}{Event year, the end of the current time step.}
\item{type}{Nonempty event type.}
\item{cells}{Unique positive active cell IDs, in event order.}
\item{event}{An event constructed by \code{landis_damage_event}.}
\item{journal}{Ordered cohort request data frame: visit, cell_id, species, age, above, requested, prescription. See \code{landis_disturbance_requests}.}
\item{request}{A validated ordered request.}
\item{applied}{Actual reduction of the CSR projection for each request row.}
\item{receiver}{Receiver label.}
\item{scope}{Currently only \code{csr_projection}.}
\item{simulation}{Shared simulation state.}
\item{extension}{A \code{landis_extension} object; must be succession for a receiver declaration.}
\item{model}{Model identifier.}
\item{capabilities}{Unique character strings explicitly describing implemented services.}
\item{run}{A coupled run.}
\item{disturbances}{Named ordered list of producer specifications.}
\item{states}{Named list of corresponding extension states.}
\item{receiver_state}{Additional receiver-owned state (not the producer states).}
\item{receive}{Receiver function of specification, current simulation, extension state, receiver state, year and extension ID. Returns simulation, state, receiver_state and event.}
}
\description{Versioned contract for ordered disturbance requests and receipts. The Core dispatches sequentially and passes the committed simulation to the next receiver call. The receiver retains responsibility for biological effects.}
\details{Version 1 uses integer CSR stock and removal densities in g/m2 for real biomass models. A request of zero means a visited but unremoved cohort. A full removal is requested equal to above. Cell/species/age is only a transaction-local identity, not a permanent cohort ID. A receipt records the difference between applied and requested values. Negative applied values may occur from projection rounding and are not biological gains. The CSR edit helper is for explicit direct cohort edits only. It performs no fire regeneration, dead-pool transfers, physiological damage, or recruitment operations; never call it to edit a live PnET state without a PnET adapter. An age-only model may use technical biomass with no physical meaning. The new receiver declaration is descriptive; old \code{landis_capabilities} semantics are unchanged.}
\value{Event, request and receipt constructors return versioned lists. The CSR helper returns simulation and receipt. Receiver registration returns the extension; capability queries return lists (or NULL for an unregistered model). Dispatch returns simulation, states, receiver_state and events.}
