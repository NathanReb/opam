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

(** Helpers for package dependencies *)

(** Variables that are pre-defined in the dependency filtered-formula scope, and
    which resolution is delayed to after the universe is computed (these are the
    only ones allowed in the universe, and resolved by
    {!OpamFilter.filter_deps}) *)
val predefined_depends_variables: full_variable list

(** Filters the given formula according to the given boolean filters and
    env.
    The defaults are [true] for [build], false for [dev] and [post], and
    defined by OpamStateConfig for [test], [doc] and [dev_setup]. *)
val filter_depends_formula :
  ?build: bool ->
  ?post: bool ->
  ?test: bool ->
  ?doc: bool ->
  ?dev_setup: bool ->
  ?dev: bool ->
  ?default: bool ->
  env: OpamFilter.env ->
  filtered_formula ->
  formula

(** Returns the deps formula of the given opam, filtered accorging to the given
    boolean filters and env.
    Assumes [filter_default=false] by default, i.e. dependencies with undefined
    filters are discarded. *)
val all_depends:
  ?build:bool -> ?post:bool -> ?test:bool -> ?doc:bool -> ?dev_setup:bool ->
  ?dev:bool -> ?filter_default:bool -> ?depopts:bool ->
  env: OpamFilter.env ->
  OpamFile.OPAM.t ->
  formula
