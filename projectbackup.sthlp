{smcl}
{* *! version 1.0.5  2026-12-27}{...}
{viewerjumpto "Syntax" "projectbackup##syntax"}{...}
{viewerjumpto "Description" "projectbackup##description"}{...}
{viewerjumpto "Getting started" "projectbackup##quickstart"}{...}
{viewerjumpto "Options" "projectbackup##options"}{...}
{viewerjumpto "Safety checks" "projectbackup##safety"}{...}
{viewerjumpto "The backup log" "projectbackup##log"}{...}
{viewerjumpto "Stata Journal submissions (.zippy)" "projectbackup##zippy"}{...}
{viewerjumpto "Stored results" "projectbackup##results"}{...}
{viewerjumpto "Examples" "projectbackup##examples"}{...}
{viewerjumpto "Remarks" "projectbackup##remarks"}{...}

{title:Title}

{p2colset 5 20 22 2}{...}
{p2col :{cmd:projectbackup} {hline 2}}Save a project folder and its subfolders as one zip file{p_end}
{p2colreset}{...}


{marker syntax}{...}
{title:Syntax}

{p 8 18 2}
{cmd:projectbackup} [{it:folder}] [{cmd:,} {it:options}]

{p 4 4 2}
{it:folder} is the directory to back up.  If omitted, the current working
directory ({cmd:c(pwd)}) is used.  Quote it if it contains spaces.  Give one
folder only; two quoted folders stop with error 198.  A leading {cmd:~} in
{it:folder} or {cmd:archive()} is expanded by {cmd:projectbackup} itself, from
{cmd:HOME} (from {cmd:USERPROFILE} on Windows), so the {cmd:~} examples below work
on every platform; a full path works everywhere too.

{synoptset 26 tabbed}{...}
{synopthdr}
{synoptline}
{syntab :Where it goes}
{synopt :{cmdab:arch:ive(}{it:dir}{cmd:)}}folder to hold the zip; default {it:folder}{cmd:/_archive}{p_end}
{synopt :{cmdab:pre:fix(}{it:str}{cmd:)}}zip-name prefix; default {cmd:backup_}{it:foldername}{p_end}
{synopt :{cmd:replace}}overwrite an existing zip of the same name{p_end}

{syntab :Naming}
{synopt :{cmdab:time:stamp}}append {cmd:_YYYYMMDD_HHMMSS}, so every backup is unique and sorts by date{p_end}
{synopt :{cmdab:lab:el(}{it:str}{cmd:)}}insert a tag into the name, e.g. {cmd:label(pre-refactor)}{p_end}

{syntab :What goes in}
{synopt :{cmdab:ex:clude(}{it:patterns}{cmd:)}}top-level files/folders to skip; {cmd:*} and {cmd:?} wildcards ok{p_end}
{synopt :{cmdab:nodot:files}}skip top-level dot-entries ({cmd:.git}, {cmd:.DS_Store}, ...){p_end}

{syntab :Log and manifest}
{synopt :{cmd:toc}}create/append {cmd:_backup_log.md} in the archive folder{p_end}
{synopt :{cmdab:note:(}{it:str}{cmd:)}}note recorded in the log row (turns on {cmd:toc}){p_end}
{synopt :{cmdab:man:ifest}}write {it:zipname}{cmd:_manifest.txt} listing every archived file{p_end}

{syntab :Housekeeping}
{synopt :{cmd:keep(}{it:#}{cmd:)}}after backing up, keep only the newest {it:#} timestamped backups{p_end}
{synopt :{cmdab:removeall}}delete all matching backups and make no new one; add {cmd:dryrun} to list them first{p_end}

{syntab :Stata Journal}
{synopt :{cmdab:zippy}}also save a {cmd:.zippy} copy (an email-safe {cmd:.zip} for SJ submissions){p_end}

{syntab :Dry run and overrides}
{synopt :{cmdab:dry:run}}scan and report size/counts/path lengths only; write and delete nothing{p_end}
{synopt :{cmd:force}}override the size / file-count safety stops{p_end}
{synoptline}


{marker description}{...}
{title:Description}

{pstd}
{cmd:projectbackup} saves a folder and everything under it as one {cmd:.zip}
file.  It uses Stata's own {helpb zipfile} command and Mata.  It calls no outside
program such as {cmd:tar}, {cmd:7z}, or PowerShell, so the same command works on
macOS, Windows, and Linux, and on computers where you cannot run external
programs.

{pstd}
The zip goes into an {cmd:_archive} subfolder of the project folder, with a date
and time in its name if you add {cmd:timestamp}.  With {cmd:toc},
{cmd:projectbackup} also keeps a Markdown log of your backups.  Before it writes
anything, it scans the folder and warns you if the folder is too big, has too many
files, or has paths so deeply nested that Windows will refuse to extract them.

{pstd}
{cmd:projectbackup} requires Stata 14 or newer.


{marker quickstart}{...}
{title:Getting started}

{pstd}
Back up the current project to {cmd:./_archive/backup_}{it:foldername}{cmd:.zip}:

{p 8 12 2}{cmd:. projectbackup}{p_end}

{pstd}
Back up a specific folder, with a unique dated name and a log entry:

{p 8 12 2}{cmd:. projectbackup "~/Documents/MyProject", timestamp toc}{p_end}

{pstd}
Measure the folder first and write nothing:

{p 8 12 2}{cmd:. projectbackup "~/Documents/MyProject", dryrun}{p_end}


{marker options}{...}
{title:Options}

{dlgtab:Where it goes}

{phang}
{cmd:archive(}{it:dir}{cmd:)} is the folder the zip is written to.  The default
is an {cmd:_archive} subfolder of the source folder, which is created if it does
not exist (its parent must already exist).  {cmd:projectbackup} never packs its
own archive folder into the backup when that folder sits at the top level of the
source, so your old backups are not nested inside each new one.  Nothing else in
that folder is backed up either, so do not choose a folder that contains your own
files; {cmd:projectbackup} prints a note when {cmd:archive()} names such a folder.

{phang}
{cmd:prefix(}{it:str}{cmd:)} sets the leading part of the zip name.  The default
is {cmd:backup_} followed by the source folder's name.  Spaces become
underscores.

{phang}
{cmd:replace} overwrites an existing zip of the same name.  Without it, a name
clash with an existing {cmd:.zip} (or, with {cmd:zippy}, {cmd:.zippy}) is an error.
The old zip is replaced only after the new one is complete.  With {cmd:timestamp}
you rarely need {cmd:replace}, because each name is unique.

{dlgtab:Naming}

{phang}
{cmd:timestamp} appends {cmd:_YYYYMMDD_HHMMSS} to the name.  This makes every
backup unique and makes the names sort by date, which is what {cmd:keep()} relies on.

{phang}
{cmd:label(}{it:str}{cmd:)} inserts your own tag, e.g.
{cmd:backup_myproj_pre-refactor.zip}.  Combine with {cmd:timestamp} to get both a
label and a date.

{dlgtab:What goes in}

{phang}
{cmd:exclude(}{it:patterns}{cmd:)} lists top-level files or folders to leave out,
separated by spaces; {cmd:*} and {cmd:?} wildcards are allowed and matching is
case-insensitive.  Quoting the whole list or each pattern makes no difference:
{cmd:exclude("data output .git")} and {cmd:exclude(data output .git)} do the
same thing.  To match a name that contains a space, use a wildcard, e.g.
{cmd:exclude(raw*)} for a folder named {cmd:raw data}.  Exclusions apply at the
top level only, so a subfolder named {cmd:output} nested three levels down is
kept.

{phang}
{cmd:nodotfiles} skips every top-level entry whose name starts with a dot
({cmd:.git}, {cmd:.Rhistory}, {cmd:.DS_Store}, ...).  Use it to leave out version-control and
operating-system files without naming each one.

{dlgtab:Log and manifest}

{phang}
{cmd:toc} creates {cmd:_backup_log.md} in the archive folder if it does not
exist, then appends one row per backup (date, time, archive name, file count,
size, note).  The log is a plain Markdown table, written with Stata's
{helpb file} command.  GitHub shows it as a table, and you can read it in any
editor.  See
{help projectbackup##log:The backup log}.

{phang}
{cmd:note(}{it:str}{cmd:)} records a free-text note in the log row and turns on
{cmd:toc} automatically.  A pipe ({cmd:|}) in the note is replaced by a slash so
it cannot break the Markdown table.

{phang}
{cmd:manifest} writes {it:zipname}{cmd:_manifest.txt} beside the zip: a sorted,
plain-text list of every file that went in (paths relative to the source
folder).  You can use it to see what a backup contains without unzipping it.
With {cmd:dryrun} no manifest is written, because nothing is written.  A manifest
of the same name is replaced, but a file of that name that {cmd:projectbackup} did
not write is not: the command stops with an error.  {cmd:keep()} and
{cmd:removeall} do not delete manifests.

{dlgtab:Housekeeping}

{phang}
{cmd:keep(}{it:#}{cmd:)} keeps only the newest {it:#} timestamped backups
in one series, deleting older ones (and their {cmd:.zippy} twins) right after a
successful backup.  The series is this prefix plus this run's {cmd:label()} (no
label by default) followed by exactly {cmd:_YYYYMMDD_HHMMSS}, with an optional
{cmd:_}{it:n} counter for same-second runs; it is ordered by stamp and counter.
The zip just written always counts as one of the {it:#} and is never pruned.
Untimestamped backups, other labels' series, and other projects' backups in a
shared archive folder are never touched.  Use {cmd:keep()} together with
{cmd:timestamp}.

{phang}
{cmd:removeall} deletes every backup ({cmd:.zip} and {cmd:.zippy}) of the
current prefix in the archive folder and does not create a new one.  A file
belongs to the prefix when its name is the prefix followed directly by {cmd:.}
or {cmd:_}, so in a shared archive the prefix {cmd:backup_wave1} does not
match the files of {cmd:backup_wave10}.  A prefix that extends this one with an underscore
(e.g. a folder named {cmd:wave1_old}) cannot be told apart from a label; give
such projects their own {cmd:prefix()} or archive folder.
{cmd:projectbackup} looks only at the name, so a zip of your own that you named
{cmd:backup_wave1_draft.zip} is deleted too.  Type {cmd:removeall dryrun} first: it
lists the files that would be deleted and deletes nothing.

{dlgtab:Stata Journal}

{phang}
{cmd:zippy} additionally saves the archive with a {cmd:.zippy} extension.  The
{browse "https://www.stata-journal.com/submissions/":Stata Journal} asks authors
to rename {cmd:.zip} attachments (mail servers often strip {cmd:.zip}); a
{cmd:.zippy} file is a byte-for-byte copy that you can send by email, and the
recipient renames it back to {cmd:.zip}.  See {help projectbackup##zippy:Stata Journal}.

{dlgtab:Dry run and overrides}

{phang}
{cmd:dryrun} does the full scan and prints a report (file count, total size,
largest file, deepest nesting, longest path) without writing anything.  Use it
first on a folder that you do not know.  With {cmd:removeall}, it
lists the backups that would be deleted and deletes none.

{phang}
If nothing is left to back up (an empty folder, or one whose only entries are
excluded by {cmd:exclude()} or {cmd:nodotfiles}), {cmd:projectbackup} stops with
error 459 ("nothing to back up") and writes no zip.

{phang}
{cmd:force} overrides the hard safety stops (see below).  It has no effect on the
soft warnings, which never block a backup.


{marker safety}{...}
{title:Safety checks}

{pstd}
Before writing, {cmd:projectbackup} scans the whole folder in Mata and checks for
the conditions that make zipping fail, hang, or produce an archive that will not
open elsewhere.

{pstd}
{bf:Hard stops} (backup refused unless you add {cmd:force}):

{p2colset 8 22 24 2}{...}
{p2col :{space 2}total size > 2 GB}Stata's {help zipfile} is single-threaded; multi-GB zips are slow and can fail to open in older unzip tools.{p_end}
{p2col :{space 2}any file > 2 GB}in older versions of Stata, {cmd:zipfile} could not write a zip over 2 GB, and some older
unzip tools cannot open one; large individual files are the usual cause.{p_end}
{p2col :{space 2}> 100,000 files}the file count at which the scan and the zip both become impractically slow.{p_end}
{p2colreset}{...}

{pstd}
{bf:Soft warnings} (printed, but the backup proceeds):

{p2colset 8 22 24 2}{...}
{p2col :{space 2}size > 500 MB}"zipping may take a while."{p_end}
{p2col :{space 2}> 20,000 files}"zipping may take a while."{p_end}
{p2col :{space 2}path > 200 chars}Windows extraction may hit the 260-character {cmd:MAX_PATH} limit; the offending path is shown.{p_end}
{p2colreset}{...}

{pstd}
A file that cannot be read (because of its permissions, for example, or because
another program has locked it) is left out of the zip.  {cmd:projectbackup} names
each such file and does not count it in {cmd:r(nfiles)}.  A folder that
cannot be opened stops the backup with an error.

{pstd}
A link (symbolic link) to a folder is not followed by {cmd:zipfile}, so the files in the linked
folder are not in the zip.  {cmd:projectbackup} counts them in the scan and in the
manifest, and prints a warning when the zip contains fewer files than it found.
Back up the linked folder by itself.

{pstd}
When a hard stop occurs, {cmd:projectbackup} prints advice: exclude the large
subfolders and back up code separately from data, split big subfolders into their
own zips, or use a dedicated archiver for a multi-GB folder.  With {cmd:dryrun},
you see the same checks and advice, and nothing is written.


{marker log}{...}
{title:The backup log}

{pstd}
With {cmd:toc} (or {cmd:note()}), each backup adds a row to a Markdown table in
{cmd:_backup_log.md} in the archive folder, e.g.:

{p 8 8 2}{c |} date {c |} time {c |} archive {c |} files {c |} size {c |} note {c |}{p_end}
{p 8 8 2}{c |}------{c |}------{c |}---------{c |}-------{c |}------{c |}------{c |}{p_end}
{p 8 8 2}{c |} 20 Jul 2026 {c |} 21:37:53 {c |} backup_myproj_20260720_213753.zip {c |} 128 {c |} 4.20 MB {c |} pre-refactor {c |}{p_end}

{pstd}
The newest row is at the bottom.  GitHub shows the file as a table, and it is
readable as plain text elsewhere.


{marker zippy}{...}
{title:Stata Journal submissions (.zippy)}

{pstd}
{cmd:zippy} is for authors submitting to the
{it:Stata Journal}.  Their submission guidelines ask that {cmd:.zip} files be
renamed before emailing, because many mail systems block or quarantine
{cmd:.zip} attachments.  {cmd:projectbackup, ... zippy} writes both the normal
{cmd:.zip} and an identical copy ending in {cmd:.zippy}; you attach the
{cmd:.zippy}, and the editor renames it back to {cmd:.zip} on receipt.


{marker results}{...}
{title:Stored results}

{pstd}
{cmd:projectbackup} is {cmd:rclass}.  A normal run stores:

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Scalars}{p_end}
{synopt :{cmd:r(nfiles)}}number of files archived{p_end}
{synopt :{cmd:r(ndirs)}}number of subfolders{p_end}
{synopt :{cmd:r(bytes)}}total uncompressed size, in bytes{p_end}
{synopt :{cmd:r(zipbytes)}}size of the written zip, in bytes{p_end}
{synopt :{cmd:r(maxdepth)}}deepest nesting level{p_end}
{synopt :{cmd:r(maxplen)}}longest relative path, in characters{p_end}
{synopt :{cmd:r(seconds)}}wall-clock time taken{p_end}

{synoptset 20 tabbed}{...}
{p2col 5 20 24 2: Macros}{p_end}
{synopt :{cmd:r(zipfile)}}full path of the zip written{p_end}
{synopt :{cmd:r(zippy)}}full path of the {cmd:.zippy} copy (with {cmd:zippy}){p_end}
{synopt :{cmd:r(folder)}}source folder (absolute){p_end}
{synopt :{cmd:r(archive)}}archive folder (absolute){p_end}
{synopt :{cmd:r(size)}}human-readable total size{p_end}

{pstd}
{cmd:dryrun} stores everything except {cmd:r(zipfile)}, {cmd:r(zippy)},
{cmd:r(zipbytes)}, and {cmd:r(seconds)}.  {cmd:removeall} stores
{cmd:r(archive)} and {cmd:r(nremoved)} (count of files deleted; 0 with {cmd:dryrun}).


{pstd}
Sizes in {cmd:r(size)}, the summary, and the log always use a period as the
decimal mark, whatever {cmd:set dp} is.

{pstd}
Errors: 198, more than one folder given, or a top-level name with a special
character ({cmd:$}, a backtick, a double quote, {cmd:*}, or {cmd:?}) that cannot be
told apart from another name in the folder; 459, nothing to back up; 498, a hard safety stop (see {help projectbackup##safety:Safety checks}); 601, folder
not found; 602, zip (or {cmd:.zippy} copy) exists and neither {cmd:replace} nor {cmd:timestamp} was
given; 693, the archive folder cannot be created.


{marker examples}{...}
{title:Examples}

{pstd}1. Back up the current project{p_end}
{p 8 12 2}{cmd:. projectbackup}{p_end}

{pstd}2. Dated snapshot with a log entry{p_end}
{p 8 12 2}{cmd:. projectbackup ".", timestamp toc}{p_end}

{pstd}3. Measure a folder before you back it up{p_end}
{p 8 12 2}{cmd:. projectbackup "~/BigStudy", dryrun}{p_end}

{pstd}4. Back up code only (skip data, output, and version control){p_end}
{p 8 12 2}{cmd:. projectbackup, exclude(data output *.dta) nodotfiles timestamp}{p_end}

{pstd}5. Dated snapshot with a label and a note{p_end}
{p 8 12 2}{cmd:. projectbackup, label(before-reviewer-revisions) timestamp toc note(v1 submitted)}{p_end}

{pstd}6. Dated snapshot, keeping only the five most recent{p_end}
{p 8 12 2}{cmd:. projectbackup, timestamp keep(5)}{p_end}

{pstd}7. Write the zip to a folder outside the project{p_end}
{p 8 12 2}{cmd:. projectbackup "~/Documents/MyProject", archive("~/Dropbox/backups") timestamp}{p_end}

{pstd}8. Write a list of the archived files{p_end}
{p 8 12 2}{cmd:. projectbackup, manifest timestamp}{p_end}

{pstd}9. Package a folder for a Stata Journal submission{p_end}
{p 8 12 2}{cmd:. projectbackup "~/sj-package", zippy}{p_end}

{pstd}10. List every backup of this project, then delete them{p_end}
{p 8 12 2}{cmd:. projectbackup, removeall dryrun}{p_end}
{p 8 12 2}{cmd:. projectbackup, removeall}{p_end}


{marker remarks}{...}
{title:Remarks}

{pstd}
Paths inside the zip are stored relative to the source folder, so unzipping in an
empty directory reproduces the project's layout (no absolute-path folders).
Empty folders are not stored.  One {help zipfile} call writes the zip after the
folder has been scanned.  The file count and total size (before compression)
that the scan reports match what goes into the zip, except for files in linked
folders, which are counted but not zipped.  Files that cannot be read are left
out of both the count and the zip.  See
{help projectbackup##safety:Safety checks}.

{pstd}
The same {cmd:projectbackup} command runs on any platform that Stata supports.
Windows has a 260-character path limit on extraction, and the long-path warning
is printed in advance, when the folder is scanned.


{title:Author}

{pstd}Eric A. Booth, Sr Researcher, Texas 2036.  Feedback to {browse "mailto:eric.a.booth@gmail.com":eric.a.booth@gmail.com}.{p_end}


{title:Also see}

{psee}
Online:  {helpb zipfile}, {helpb unzipfile}, {helpb file}, {helpb mkdir}
{p_end}
