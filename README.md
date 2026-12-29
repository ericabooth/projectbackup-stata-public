# projectbackup

`projectbackup` saves a project folder and everything under it as one `.zip` file, from inside Stata.

```stata
projectbackup "~/Documents/MyProject", timestamp toc
```

It uses Stata's own [`zipfile`](https://www.stata.com/help.cgi?zipfile) command and Mata. It calls no outside program, so the same command works on macOS, Windows, and Linux, and on computers where you may not run other programs.

The zip goes into an `_archive` subfolder, with a date and time in its name if you ask for one, and `projectbackup` can keep a Markdown log of your backups. Before it writes anything, it checks the size of the folder, the number of files, and the length of the paths, and warns you about anything that could make the zip hard to write or to extract.

## Install

From SSC:

```stata
ssc install projectbackup
```

The latest version, from GitHub:

```stata
net install projectbackup, from("https://raw.githubusercontent.com/ericabooth/projectbackup-stata-public/main/") replace
help projectbackup
```

It needs Stata 14 or newer and no other package.

## Quick start

```stata
projectbackup                                  // back up the current folder
projectbackup "~/MyProject", dryrun            // measure it first, write nothing
projectbackup "~/MyProject", timestamp toc     // dated snapshot + a logged entry
```

A plain run writes `<folder>/_archive/backup_<foldername>.zip`. Paths inside the zip are stored relative to the source folder, so unzipping into an empty directory rebuilds your project's layout. Empty folders are not stored. A second plain run stops with r(602), because that zip exists: add `replace` or `timestamp`.

## What each option does

| option | what it does |
|--------|--------------|
| `archive(dir)`   | where the zip goes (default `<folder>/_archive`, created if missing) |
| `prefix(str)`    | leading part of the zip name (default `backup_<foldername>`) |
| `timestamp`      | append `_YYYYMMDD_HHMMSS`, so that names are unique and sort by date |
| `label(str)`     | insert your own tag, e.g. `backup_myproj_pre-refactor.zip` |
| `replace`        | overwrite an existing zip of the same name |
| `exclude(pats)`  | space-separated top-level names to skip; `*` and `?` wildcards ok |
| `nodotfiles`     | skip top-level dot-entries (`.git`, `.DS_Store`, `.Rhistory`, …) |
| `toc`            | create/append `_backup_log.md` in the archive folder |
| `note(str)`      | note recorded in the log row (turns on `toc`) |
| `manifest`       | write `<zipname>_manifest.txt` listing every archived file |
| `keep(#)`        | after backing up, keep only the newest `#` **timestamped** backups of this prefix and label; the new zip is never pruned |
| `removeall`      | delete this prefix's backups (`<prefix>.zip`, `<prefix>_*.zip`, and `.zippy` twins) and make no new one; add `dryrun` to list them without deleting |
| `zippy`          | also save a `.zippy` copy for Stata Journal submissions |
| `dryrun`         | scan and report size / counts / path lengths only; write and delete nothing |
| `force`          | override the size / file-count safety stops |

`projectbackup` is `rclass`. A normal run returns `r(zipfile)`, `r(folder)`, `r(archive)`, `r(size)`, `r(nfiles)`, `r(ndirs)`, `r(bytes)`, `r(zipbytes)`, `r(maxdepth)`, `r(maxplen)`, and `r(seconds)`, plus `r(zippy)` with `zippy`. `dryrun` returns the same except `r(zipfile)`, `r(zippy)`, `r(zipbytes)`, and `r(seconds)`, and writes nothing (no zip, log, or manifest). `removeall` returns `r(archive)` and `r(nremoved)`; with `dryrun` it lists the files and deletes none. See `help projectbackup`.

A leading `~` in the folder or `archive()` is expanded by `projectbackup` itself, from `HOME` (from `USERPROFILE` on Windows), so the `~` examples below work on every platform. Give one folder only (two quoted folders stop with error 198). An empty folder, or one whose entries are all excluded, stops with error 459 ("nothing to back up").

## Details

### Measuring a folder with `dryrun`

`dryrun` reports what a backup would contain and writes nothing:

```stata
. projectbackup "~/BigStudy", dryrun

projectbackup dry run ----------------------------------------
  source folder:   /Users/you/BigStudy
  would write:     /Users/you/BigStudy/_archive/backup_BigStudy.zip
  files:           12,884
  subfolders:      206
  total size:      412.30 MB
  largest file:    190.20 MB  (data/raw/panel_full.dta)
  deepest nesting: 7 level(s)
  longest path:    173 character(s)
  no size or path concerns found.
--------------------------------------------------------------
```

### Size limits

Zipping several gigabytes with `zipfile` is slow, and some programs cannot open the result. `projectbackup` stops before it writes the zip, and prints advice, when it finds:

- total size over 2 GB
- any single file over 2 GB (in older versions of Stata, `zipfile` could not write a zip over 2 GB, and some older unzip tools cannot open one)
- more than 100,000 files

Add `force` to zip anyway, or follow the advice it prints, which is usually to leave out the large data folders and back up the code separately:

```stata
projectbackup, exclude(data output *.dta) nodotfiles timestamp
```

It warns, and continues, when the folder is over 500 MB, has more than 20,000 files, or has a path longer than 200 characters. A long path can pass Windows' 260-character `MAX_PATH` limit when the zip is extracted under a deep folder.

### The log: `toc` and `note()`

With `toc` or `note()`, each backup adds a row to a Markdown table in the archive folder. GitHub shows it as a table, and it is readable as plain text:

```markdown
# Backup log

Maintained by projectbackup (Stata).  Newest entries last.

| date | time | archive | files | size | note |
|------|------|---------|-------|------|------|
| 20 Jul 2026 | 21:37:53 | backup_myproj_20260720_213753.zip | 128 | 4.20 MB | pre-refactor |
```

### Deleting old backups with `keep(#)`

`keep(#)` deletes the older timestamped backups, so a do-file that makes a backup on every run does not fill your disk:

```stata
projectbackup, timestamp keep(5)     // always keep the 5 most recent
```

### The list of files, and files that cannot be read

`manifest` writes a sorted text file that lists every file in the zip, so you can see what a backup contains without opening it.

A file that is locked or that you may not open is left out of the zip. `projectbackup` names it and does not count it in `r(nfiles)`.

### A `.zippy` copy for the *Stata Journal*

The [journal's guidelines](https://www.stata-journal.com/submissions/) ask authors to rename `.zip` attachments, because mail servers often remove them. `zippy` writes the `.zip` file and an identical `.zippy` copy to send by email.

```stata
projectbackup "~/sj-package", zippy
```

## Examples

```stata
* 1. Back up the current project
projectbackup

* 2. Dated snapshot with a log entry
projectbackup ".", timestamp toc

* 3. Code only: skip data, output, and version control
projectbackup, exclude(data output *.dta) nodotfiles timestamp

* 4. A named milestone with a note in the log
projectbackup, label(before-reviewer-revisions) timestamp toc note(v1 submitted)

* 5. Keep only the five most recent backups
projectbackup, timestamp keep(5)

* 6. Send the archive outside the project (e.g. to a synced folder)
projectbackup "~/MyProject", archive("~/Dropbox/backups") timestamp

* 7. Package a folder for a Stata Journal submission
projectbackup "~/sj-package", zippy

* 8. A record of exactly what was archived
projectbackup, manifest timestamp

* 9. Measure a folder first (writes nothing)
projectbackup "~/BigStudy", dryrun

* 10. List every backup of this project, then delete them
projectbackup, removeall dryrun
projectbackup, removeall
```

[`example_projectbackup.do`](example_projectbackup.do) runs through the options, and [`projectbackup_test.do`](projectbackup_test.do) has the tests.

## How it works and its limits

Mata reads the folder tree once for the number of files, their sizes, and the path lengths, and one `zipfile` call writes the zip with paths relative to the source folder. The archive folder is left out of its own backup when it sits at the top level of the source folder (the default), so do not use a folder of your own files as `archive()`. A link to a folder is not followed, and a warning is printed when the zip contains fewer files than the scan found. With `archive()` set deeper inside the source, or to the source folder itself, the zip also includes earlier backups, and `projectbackup` prints a note. Windows' 260-character path limit applies when a zip is extracted, so `projectbackup` prints the long-path warning in advance, when it scans the folder. For folders of several gigabytes, a program such as 7-Zip or `tar` is faster.

## Changelog

- **1.0.5** (2026-12-27): the path of the folder or of `archive()` may contain `$`, and so may a note. A top-level name with `*` or `?` that also fits another name in the folder stops the backup, and `projectbackup` names it.
- **1.0.4** (2026-12-27): `projectbackup` prints a note when `archive()` names a folder inside the source folder, and `r(maxplen)` counts characters in names with accents.
- **1.0.3** (2026-12-27): `removeall dryrun` lists the backups that would be deleted. `projectbackup` names any file that it cannot read, and accepts top-level names that contain `$`, a backtick, or a double quote. `replace` keeps the old zip until the new one is complete.
- **1.0.2** (2026-11-09): sizes always use a period as the decimal mark. The help file covers the error codes, `~` expansion, and an empty folder.
- **1.0.1** (2026-11-09): `keep()` and `removeall` act only on this project's own series in a shared archive folder. The default `_archive` folder is left out of each backup on Windows, macOS, and Linux. A leading `~` works in the folder and in `archive()`.
- **1.0.0** (2026-07-20): first release.

## Author and license

Eric A. Booth, Sr Researcher, Texas 2036 (eric.a.booth@gmail.com).

MIT © 2026 Eric A. Booth. See [LICENSE](LICENSE).
