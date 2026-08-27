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

module Build_id = sig
  (** Hash of everything that identifies a package build, including
      version, sources, build instructions, extra files etc... for the
      package itself and all of its dependencies.

      Used to identify cache entries.
  *)

  type t

  val equal : t -> t -> bool

  (** [from_opams pkg deps_cone] computes the build id of [pkg] *)
  val from_opams :
    packages: OpamPackage.Set.t ->
    opams: OpamFile.OPAM.t OpamPackage.Map.t ->
    package ->
    t option

  val from_switch : ro switch_state -> OpamFile.OPAM.t -> t option
end

val install_cached : t -> package -> Build_id.t -> rw switch_state

val is_cacheable : package -> 
