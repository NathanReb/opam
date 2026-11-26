(**************************************************************************)
(*                                                                        *)
(*    Copyright 2026 OCamlPro                                             *)
(*                                                                        *)
(*  All rights reserved. This file is distributed under the terms of the  *)
(*  GNU Lesser General Public License version 2.1, with the special       *)
(*  exception on linking described in the file LICENSE.                   *)
(*                                                                        *)
(**************************************************************************)

open OpamStateTypes

type t = OpamFilename.Dir.t

let files_dir_name = "files"
let meta_dir_name = "meta"

let entry_path t nv build_id =
let open OpamFilename.Op in
  t / (OpamPackage.to_string nv) / (OpamBuildId.hash build_id)

let mem t nv build_id = OpamFilename.exists_dir (entry_path t nv build_id)

let install_from _ = failwith "TODO"

let copy_added_files ~src ~dst changes =

let add_entry t nv build_id sw changes config =
  let open OpamFilename.Op in
  let entry_dir = entry_path t nv build_id in
  let files_dir = entry_dir / files_dir_name in
  let meta_dir = entry_dir / meta_dir_name in
  OpamFilename.mkdir files_dir;
  OpamFilename.mkdir meta_dir;
  let name_str = OpamPackage.Name.to_string nv.name in
  let changes_file = entry_dir // Printf.sprintf "%s.changes" name_str in
  OpamFile.Changes.write (OpamFile.make changes_file) changes;
  (match config with 
   | None -> ()
   | Some config ->
     let config_file = entry_dir // Printf.sprintf "%s.config" name_str in
     OpamFile.Dot_config.write (OpamFile.make config_file) config);
  let opam_root = sw.switch_global.root in
  let sw_install_f = OpamPath.Switch.install opam_root sw.switch nv.name in
  let install_path = OpamFile.filename sw_install_f in
  if OpamFilename.exists install_path then
    OpamFilename.copy_in install_path entry_dir;
