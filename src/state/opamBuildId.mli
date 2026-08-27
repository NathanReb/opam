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

    By default, packages that are not flagged as relocatable or whose
    sources cannot be identified by a hash (e.g. source pins) won't be
    assigned a build id. Any package that has a dependency that cannot
    be assigned a build id will not be assigned a build id itself.
*)

(** The type of build id *)
type t

(** Returns the package identified by the given build id *)
val package : t -> package

(** Returns the effective part of the opam file used to compute the given
    build id. *)
val effective_opam : t -> OpamFile.OPAM.t

(** Returns the list of direct deps's build ids used to compute
    the given build id.*)
val deps : t -> t list

val equal : t -> t -> bool

(** Returns the build id as a SHA256 hash *)
val hash : t -> string

(** Type describing CLI flags that have an impact on the build id and
    aren't covered by [OpamFilter.env] *)
type flags = {test: bool; doc: bool; dev_setup: bool}

(** [compute_cone ~env ~deps_cone ~opams build_id_map nv] computes
    all possible build ids of [nv] dependency cone, including [nv] itself,
    and returns the updated [build_id_map].
    Dependencies are resolved using [env], [opams] and the uniset [pkg_uset]. *)
val compute_cone :
  env: OpamFilter.env ->
  flags: (package -> flags) ->
  pkg_uset: package_set ->
  opams: OpamFile.OPAM.t OpamPackage.Map.t ->
  t OpamPackage.Map.t ->
  package ->
  (t OpamPackage.Map.t * t option)

(** Same as [compute_cone] but only returns the given pkg build id and stops
    early instead of computing all dependencies build_id first. *)
val compute_one :
  env: OpamFilter.env ->
  flags: (package -> flags) ->
  pkg_uset: package_set ->
  opams: OpamFile.OPAM.t OpamPackage.Map.t ->
  package ->
  t option
