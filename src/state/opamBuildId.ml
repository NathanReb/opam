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

type t = string

type node =
  { package : package
  ; deps : node list
  ; id : t
  }

type cone =
  { head : node
  ; map : node OpamPackage.Map.t
  }

let equal = String.equal

let to_string t = t

let head {head = {id; _}; _} = id

let pkg_build_id {map; _} nv = (OpamPackage.Map.find nv map).id

let hash ~opams package deps =
  failwith "TODO"

let deps ~deps_cone ~opams package =
  let opam = OpamPackage.Map.find package opams in
  failwith "TODO"

let rec node_from_opams ~deps_cone ~opams map package =
  match OpamPackage.Map.find_opt package map with
  | Some node -> (map, node)
  | None ->
    let deps = deps ~deps_cone ~opams package in
    match deps with
    | [] ->
      let id = hash ~opams package [] in
      let node = {package; deps = []; id} in
      let map = OpamPackage.Map.add package node map in
      (map, node)
    | deps ->
      let map, deps =
        List.fold_left_map (node_from_opams ~deps_cone ~opams) map deps
      in
      let id = hash ~opams package deps in
      let node = {package; deps; id} in
      let map = OpamPackage.Map.add package node map in
      (map, node)

let cone_from_opams ~deps_cone ~opams nv =
  let map = OpamPackage.Map.empty in
  let map, head = node_from_opams ~deps_cone ~opams map nv in
  {head; map}
