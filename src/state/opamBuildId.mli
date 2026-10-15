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

(** Hash of everything that identifies a package build, including
      version, sources, build instructions, extra files etc... for the
      package itself and all of its dependencies.

      Used to identify cache entries.
*)

(** The type of a build id cone, i.e. the build ids of a package and all of
    its dependency cone. *)
type cone

(** The type of build id *)
type t

val equal : t -> t -> bool

(** Returns the build id as a SHA256 hash *)
val to_string : t -> string

val head : cone -> t

val pkg_build_id : cone -> package -> t

(** [tree_from_opams ~deps_cone ~opams pkg] computes the build id of [pkg],
    given it's full dependency cone (as a set) and their respective opam
    files. *)
val cone_from_opams :
  deps_cone: package_set ->
  opams: OpamFile.OPAM.t OpamPackage.Map.t ->
  package ->
  t
