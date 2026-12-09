\name{landis_save}
\alias{landis_save}\alias{landis_load}\alias{landis_extension_lifecycle}\alias{landis_extension_state}\alias{landis_extension_update}
\title{Coupled simulation lifecycle and portable bundles}
\description{Save or restore a complete coupled run at a completed boundary, or use extension-defined inspection and update hooks.}
\usage{
landis_save(run, path)
landis_load(path)
landis_extension_state(run, extension)
landis_extension_update(run, extension, ...)
landis_extension_lifecycle(extension, initialize_project = NULL,
  persistence = NULL, apply_update = NULL, inspect = NULL, update = NULL)
}
\arguments{
\item{run}{A coupled run returned by \code{landis_sim}.}
\item{path}{New save directory, or existing directory to restore.}
\item{extension}{Unique extension ID, including receiver-owned disturbance IDs, or extension object when registering lifecycle callbacks.}
\item{...}{Model-specific update arguments.}
\item{initialize_project}{Optional callback taking project, seed and initialization arguments.}
\item{persistence}{Optional named list package, save, load; exported provider function names.}
\item{apply_update}{Optional callback taking run, update and extension ID.}
\item{inspect}{Optional callback taking run and ID.}
\item{update}{Optional parameter update callback taking run, ID and arguments.}
}
\details{A new directory is committed after writing a manifest. Load checks file size, checksum and saved landisR package versions. Only trusted bundles should be loaded. Custom callbacks or externally referenced data are not automatically made portable. Version 1 supports one native persistence provider. No old native checkpoints are automatically deleted. Fire and BDA support replacement of pending schedules using \code{schedule=} after the first completed step, with future years only. Harvest supports persistent changes to existing area fractions via \code{changes=} (management_area, prescription, fraction). These updates do not reinitialize the disturbance or draw RNG values. A receiver with no applicable update hook may reject edits. Use the complete run, not only its projected CSR, for native cohort edits. PnET boundary edits support existing-cohort removal and biomass reduction only. Removed material enters dead pools under its existing aggregate reduction semantics; the resulting integer projection can differ from the request because of native rounding. No new cohorts or biomass increases are allowed.}
\value{\code{landis_save} invisibly returns the directory. \code{landis_load} and \code{landis_extension_update} return a run. Inspection returns provider-specific state. Registration returns an extension.}
