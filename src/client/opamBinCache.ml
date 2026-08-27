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

let of_dir dir = dir

let files_dir_name = "files"
let meta_dir_name = "meta"

let log ?level fmt = OpamConsole.log "BINARY CACHE" ?level fmt
let slog = OpamConsole.slog

let entry_path t nv build_id =
let open OpamFilename.Op in
  t / (OpamPackage.to_string nv) / (OpamBuildId.hash build_id)

let mem t nv build_id =
  log "Searching for cache entry %a/%s"
    (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
  OpamFilename.exists_dir (entry_path t nv build_id)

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
  log "Adding entry %a/%s to the cache"
    (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
  match preprocess_changes changes with
  | Error () ->
    log ~level:2
      "Aborting caching of %a/%s: installation modifies pre-existing files"
      (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
    Ok false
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
         log ~level:3 "Saving config file to %a/%s"
           (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
         OpamFile.Dot_config.write (OpamFile.make config_file) config);
      let opam_root = sw.switch_global.root in
      let sw_install_f = OpamPath.Switch.install opam_root sw.switch nv.name in
      let sw_install_path = OpamFile.filename sw_install_f in
      let install_file = install_file entry_dir nv in
      if OpamFilename.exists sw_install_path then
        (log ~level:3 "Copying %a to %a/%s"
           (slog OpamFilename.to_string) sw_install_path
           (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
         OpamFilename.copy ~src:sw_install_path ~dst:install_file);
      (* Copy tracked files in [files/] *)
      let switch_prefix = OpamPath.Switch.root opam_root sw.switch in
      log ~level:3 "Copying installed files to %a/%s/files"
        (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
      copy_added_files ~src:switch_prefix ~dst:files_dir pp_changes;
      Ok true
    with exn ->
      (* Deletes the whole entry directory on failure to leave the cache in a
         clean state *)
      log "Failed to add %a/%s to the cache, cleaning up"
        (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
      OpamFilename.rmdir entry_dir;
      Error exn

let install_from t nv build_id sw =
  log "Installing %a from cache entry %a/%s"
    (slog OpamPackage.to_string) nv
    (slog OpamPackage.to_string) nv (OpamBuildId.hash build_id);
  let entry_dir = entry_path t nv build_id in
  let opam_root = sw.switch_global.root in
  let changes_file = changes_file entry_dir nv in
  log ~level:3 "Reading %a" (slog OpamFilename.to_string) changes_file;
  let changes = OpamFile.Changes.read (OpamFile.make changes_file) in
  (* Copy .install and .config to the switch *)
  let config_file = config_file entry_dir nv in
  let config = OpamFile.Dot_config.read_opt (OpamFile.make config_file) in
  (match config with
   | None -> ()
   | Some _ ->
     let sw_config_f = OpamPath.Switch.config opam_root sw.switch nv.name in
     let sw_config_path = OpamFile.filename sw_config_f in
     log ~level:3 "Copying %a to %a"
        (slog OpamFilename.to_string) config_file
        (slog OpamFilename.to_string) sw_config_path;
     OpamFilename.copy ~src:config_file ~dst:sw_config_path);
  let install_file = install_file entry_dir nv in
  if OpamFilename.exists install_file then
    (let sw_install_f = OpamPath.Switch.install opam_root sw.switch nv.name in
     let sw_install_path = OpamFile.filename sw_install_f in
     log ~level:3 "Copying %a to %a"
        (slog OpamFilename.to_string) install_file
        (slog OpamFilename.to_string) sw_install_path;
     OpamFilename.copy ~src:install_file ~dst:sw_install_path);
  (* Copy files/ to the switch *)
  let files = files_dir entry_dir in
  let switch_prefix = OpamPath.Switch.root opam_root sw.switch in
  let track_paths = OpamStd.String.Map.keys changes in
  let open OpamProcess.Job.Op in
  let copy_job () =
    try
      log ~level:3 "Copying %a to %a"
        (slog OpamFilename.Dir.to_string) files
        (slog OpamFilename.Dir.to_string) switch_prefix;
      OpamFilename.copy_dir ~src:files ~dst:switch_prefix;
      Done (Ok ())
    with exn ->
      Done (Error exn)
  in
  OpamDirTrack.track_files ~prefix:switch_prefix track_paths copy_job
  @@| fun (res, changes) ->
  match res with
  | Error exn ->
    (* Install failed somehow, revert the recorded changes before returning. *)
    log "Failed to install %a from cache, cleaning up"
      (slog OpamPackage.to_string) nv;
    OpamDirTrack.revert ~title:"Failed install from cache" switch_prefix changes;
    Error exn
  | Ok () ->
    (* Install succeeded, write the changes file and return. *)
    let sw_changes_f = OpamPath.Switch.changes opam_root sw.switch nv.name in 
    log ~level:3 "Succesful install, writing %a"
      (slog OpamFile.to_string) sw_changes_f;
    OpamFile.Changes.write sw_changes_f changes;
    Ok config
