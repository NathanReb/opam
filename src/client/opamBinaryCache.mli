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

val is_relocatable : OpamFile.OPAM.t -> bool

module Build_id : sig
  (** Hash of everything that identifies a package build, including
      version, sources, build instructions, extra files etc... for the
      package itself and all of its dependencies.

      Used to identify cache entries.
  *)

  type tree

  type t

  val equal : t -> t -> bool

  val head : tree -> t

  val pkg_build_id : tree -> package -> t

  (** [tree_from_opams ~deps_cone ~opams pkg] computes the build id of [pkg],
      given it's full dependency cone (as a set) and their respective opam
      files. *)
  val tree_from_opams :
    deps_cone: OpamPackage.Set.t ->
    opams: OpamFile.OPAM.t OpamPackage.Map.t ->
    package ->
    t

  val from_switch : ro switch_state -> OpamFile.OPAM.t -> t option
end
