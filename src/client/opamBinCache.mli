(**************************************************************************)
(*                                                                        *)
(*    Copyright 2026 OCamlPro                                             *)
(*                                                                        *)
(*  All rights reserved. This file is distributed under the terms of the  *)
(*  GNU Lesser General Public License version 2.1, with the special       *)
(*  exception on linking described in the file LICENSE.                   *)
(*                                                                        *)
(**************************************************************************)

open OpamTypes
open OpamStateTypes

type t

val of_dir : dirname -> t

val mem : t -> package -> OpamBuildId.t -> bool

(** [install_to t nv build_id sw changes config] adds a cache entry
    in [t] for [nv]. Returns [Ok b] with [b] describing whether the package
    could be cached. Packages with impure installs (modify or remove files
    instead of simply adding) cannot be cached. Returns [Error exn]
    on unexpected failure. *)
val add_entry : t -> package -> OpamBuildId.t -> rw switch_state ->
  OpamDirTrack.t -> OpamFile.Dot_config.t option ->
  (bool, exn) result

(** [install_from t nv build_id sw] returns a job that installs
    the package identified by [build_id] from the binary cache [t]
    into the switch [sw].
    On success, the job returns an optional <pkg>.config file to be installed
    in the switch.
    This will merely copy all files over to the switch, no commands are run. *)
val install_from : t -> package -> OpamBuildId.t -> rw switch_state ->
  (OpamFile.Dot_config.t option, exn) result OpamProcess.job
