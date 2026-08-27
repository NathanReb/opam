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

type t =
  { package : package
  ; effective_opam : OpamFile.OPAM.t
  ; deps : t list
  ; hash : string
  }

let equal t t' = String.equal t.hash t'.hash

(* Returns the build id of the given package, opam and direct dependencies.
   Assumes [deps] is sorted properly and opam only contains effective
   fields. *)
let hash package effective_opam deps =
  let kind = `SHA256 in
  let opam_string =
    (OpamPackage.to_string package)
    ^ " " ^ (OpamFile.OPAM.write_to_string effective_opam)
  in
  let opam_hash =
    OpamHash.compute_from_string ~kind opam_string
    |> OpamHash.contents
  in
  let deps_hash = List.rev_map (fun t -> t.hash) deps in
  OpamHash.compute_from_string ~kind
    (String.concat " " (opam_hash::deps_hash))
  |> OpamHash.contents

(* Determines whether we can compute a reliable build id for the package
   represented by the given opam metadata.
   E.g. packages that are not relocatable or packages that do not have
   clearly identified sources are excluded. *)
let can_compute opam =
  match OpamFile.OPAM.url opam with
  | None -> true (* Virtual package, no need to check relocatability *)
  | Some url ->
    match OpamFile.URL.checksum url with
    | [] -> false (* No checksum to id sources, cannot reliably compute *)
    | _::_ ->
      OpamFile.OPAM.has_flag Pkgflag_Relocatable opam

let compute ~package ~opam ~deps =
  let effective_opam = OpamFile.OPAM.effective_part ~modulo_state:true opam in
  let hash = hash package effective_opam deps in
  let t = {package; effective_opam; deps; hash} in
  t

let env_with_package ~env nv full_var =
  match OpamVariable.Full.scope full_var with
  | Package n when n <> nv.name -> env full_var
  | _ ->
    match OpamVariable.(to_string (Full.variable full_var)) with
    | "name" -> Some (S (OpamPackage.Name.to_string nv.name))
    | "version" -> Some (S (OpamPackage.Version.to_string nv.version))
    | _ -> env full_var

type flags = {test: bool; doc: bool; dev_setup: bool}

(* Return the direct dependencies of the given [opam] file, including optional
   dependencies, that are in the [pkg_uset] set. *)
let direct_deps ~env ~flags ~pkg_uset package opam =
  let env = env_with_package ~env package in
  let {test; doc; dev_setup} = flags package in
  let all_deps_formula =
    (* [dev] is [false] here because we cannot compute build ids for dev
       packages anyway.
       [build] is true because build deps are always there at build time
       and therefore impact the result of the build.
       [post] is false because post deps don't have impact on the build
       and are therefore irrelevant to the build id. *)
    OpamPackageDeps.all_depends ~build:true ~post:false ~filter_default:false
      ~test ~doc ~dev_setup ~depopts:true ~dev:false ~env opam
  in
  let deps = OpamFormula.atoms all_deps_formula in
  let set =
    List.fold_left
      (fun deps (n,cstr) ->
         try
           let nv = OpamPackage.package_of_name pkg_uset n in
           let version = nv.version in
           match cstr with
           | None -> OpamPackage.Set.add nv deps
           | Some (op,v) when OpamFormula.eval_relop op version v ->
             OpamPackage.Set.add nv deps
           | Some _ -> deps
         with Not_found -> deps)
      OpamPackage.Set.empty deps
  in
  OpamPackage.Set.elements set

let list_all_some l =
  let exception Break in 
  try
    Some (List.map (function None -> raise Break | Some x -> x) l)
  with Break ->
    None

let rec compute_cone ~env ~flags ~pkg_uset ~opams map package =
  match OpamPackage.Map.find_opt package map with
  | Some _ as t_opt -> (map, t_opt)
  | None ->
    let opam = OpamPackage.Map.find package opams in
    let deps = direct_deps ~env ~flags ~pkg_uset package opam in
    let map, deps =
      List.fold_left_map (compute_cone ~env ~flags ~pkg_uset ~opams) map deps
    in
    let t_opt =
      match list_all_some deps with
      | None -> None
      | Some deps ->
        if can_compute opam then Some (compute ~package ~opam ~deps)
        else None
    in
    let map =
      Option.fold ~none:map
        ~some:(fun t -> OpamPackage.Map.add package t map)
        t_opt
    in
    (map, t_opt)

let compute_one ~env ~flags ~pkg_uset ~opams package =
  let exception Break in
  let rec aux map package =
    match OpamPackage.Map.find_opt package map with
    | Some t -> (map, t)
    | None ->
      let opam = OpamPackage.Map.find package opams in
      if not (can_compute opam) then raise Break else
        let deps = direct_deps ~env ~flags ~pkg_uset package opam in
        let map, deps = List.fold_left_map aux map deps in
        let t = compute ~package ~opam ~deps in
        (OpamPackage.Map.add package t map, t)
  in
  match aux OpamPackage.Map.empty package with
  | (_map, t) -> Some t
  | exception Break -> None

let hash t = t.hash
let package t = t.package
let effective_opam t = t.effective_opam
let deps t = t.deps
