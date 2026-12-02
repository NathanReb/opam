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

(* Do a pass over the changes map to make it easy to process, only keeping
   the type of files that were added.
   Return [Error ()] if it contains changes that cannot be cached, i.e. if
   the changes contain anything but additions or additions of special files
   kind (non dir/file/link). *)
let preprocess_changes changes =
  let exception Cannot_cache in
  try
    Ok
      (OpamStd.String.Map.map
         (fun change ->
            match (change : OpamDirTrack.change) with
            | Added d ->
              (match OpamDirTrack.item_value_of_digest d with
               | Special _ -> raise Cannot_cache
               | iv -> iv)
            | _ -> raise Cannot_cache)
         changes)
  with Cannot_cache -> Error ()

let copy_added_files ~src ~dst pp_changes =
  let open OpamFilename.Op in
  OpamStd.String.Map.iter
    (fun path change ->
       match (change : OpamDirTrack.item_value) with
       | Dir -> OpamFilename.mkdir (dst / path)
       | Link _
       | File _ -> OpamFilename.copy ~src:(src // path) ~dst:(dst // path)
       | Special _ -> assert false)
    pp_changes

let pkg_file entry_dir nv ext =
  let open OpamFilename.Op in
  entry_dir // Printf.sprintf "%s.%s" (OpamPackage.name_to_string nv) ext

let files_dir entry_dir = OpamFilename.Op.(entry_dir / files_dir_name)

let changes_file entry_dir nv = pkg_file entry_dir nv "changes"
let install_file entry_dir nv = pkg_file entry_dir nv "install"
let config_file entry_dir nv = pkg_file entry_dir nv "config"

let add_entry t nv build_id sw changes config =
  let open OpamFilename.Op in
  match preprocess_changes changes with
  | Error () -> Ok false
  | Ok pp_changes ->
    let entry_dir = entry_path t nv build_id in
    try
      let files_dir = entry_dir / files_dir_name in
      let meta_dir = entry_dir / meta_dir_name in
      OpamFilename.mkdir files_dir;
      OpamFilename.mkdir meta_dir;
      (* Copy special files: .changes, .config and .install into entry root. *)
      let changes_file = changes_file entry_dir nv in
      OpamFile.Changes.write (OpamFile.make changes_file) changes;
      (match config with
       | None -> ()
       | Some config ->
         let config_file = config_file entry_dir nv in
         OpamFile.Dot_config.write (OpamFile.make config_file) config);
      let opam_root = sw.switch_global.root in
      let sw_install_f = OpamPath.Switch.install opam_root sw.switch nv.name in
      let sw_install_path = OpamFile.filename sw_install_f in
      let install_file = install_file entry_dir nv in
      if OpamFilename.exists sw_install_path then
        OpamFilename.copy ~src:sw_install_path ~dst:install_file;
      (* Copy tracked files in [files/] *)
      let switch_prefix = OpamPath.Switch.root opam_root sw.switch in
      copy_added_files ~src:switch_prefix ~dst:files_dir pp_changes;
      Ok true
    with e ->
      (* Deletes the all entry directory on failure to leave the cache in a
         clean state *)
      OpamFilename.rmdir entry_dir;
      Error e

let install_from t nv build_id sw =
  let entry_dir = entry_path t nv build_id in
  let opam_root = sw.switch_global.root in
  let changes_file = changes_file entry_dir nv in
  let changes = OpamFile.Changes.read (OpamFile.make changes_file) in
  (* Copy .install and .config to the switch *)
  let config_file = config_file entry_dir nv in
  let config = OpamFile.Dot_config.read_opt (OpamFile.make config_file) in
  (match config with
   | None -> ()
   | Some _ ->
     let sw_config_f = OpamPath.Switch.config opam_root sw.switch nv.name in
     let sw_config_path = OpamFile.filename sw_config_f in
     OpamFilename.copy ~src:config_file ~dst:sw_config_path);
  let install_file = install_file entry_dir nv in
  if OpamFilename.exists install_file then
    (let sw_install_f = OpamPath.Switch.install opam_root sw.switch nv.name in
     let sw_install_path = OpamFile.filename sw_install_f in
     OpamFilename.copy ~src:install_file ~dst:sw_install_path);
  (* Copy files/ to the switch *)
  let files = files_dir entry_dir in
  let switch_prefix = OpamPath.Switch.root opam_root sw.switch in
  let track_paths = OpamStd.String.Map.keys changes in
  let open OpamProcess.Job.Op in
  let copy_job () =
    try
      OpamFilename.copy_dir ~src:files ~dst:switch_prefix;
      Done (Ok ())
    with exn ->
      Done (Error exn)
  in
  OpamDirTrack.track_files ~prefix:switch_prefix track_paths copy_job
