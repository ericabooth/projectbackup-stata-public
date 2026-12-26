*! version 1.0.5  27dec2026  Eric A. Booth, Sr Researcher, Texas 2036  (eric.a.booth@gmail.com)
*! projectbackup : zip up a project folder, subfolders included, in native Stata
*! (no external programs -- zipfile + Mata only)

program define projectbackup, rclass
	version 14

	syntax [anything(name=folder id="folder")] [, ///
		ARCHive(string)      /// where zips go; default <folder>/_archive
		PREfix(string)       /// zip name prefix; default backup_<foldername>
		TIMEstamp            /// append _YYYYMMDD_HHMMSS to the zip name
		LABel(string)        /// custom tag appended to the zip name
		replace              /// overwrite an existing zip of the same name
		TOC                  /// create/update _backup_log.md in the archive dir
		NOTE(string)         /// note recorded in the log entry (implies toc)
		EXclude(string asis) /// top-level entries to skip; * and ? wildcards ok
		NODOTfiles           /// skip top-level dotfiles/dirs (.git .DS_Store ...)
		KEEP(numlist max=1 integer >0) /// prune archive to the newest # backups
		REMOVEall            /// delete all matching backups; make no new one
		ZIPPY                /// also save a .zippy copy (Stata Journal email-safe)
		MANifest             /// write <zipname>_manifest.txt listing every file
		DRYrun               /// scan and report only; nothing written
		FORCE                /// override the size/count safety stops
		]

	local t0 = clock("`c(current_date)' `c(current_time)'", "DMY hms")
	if `"`macval(note)'"' != "" local toc toc

	*--- resolve and validate the source folder ------------------------------
	mata: st_local("folder", _projbk_unquote(st_local("folder")))   // strip any outer quotes
	* two quoted folders leave an embedded quote behind; one folder only
	if strpos(`"`macval(folder)'"', `"""') {
		di as err "projectbackup: specify one folder (quote it if it contains spaces)"
		exit 198
	}
	if `"`macval(folder)'"' == "" mata: st_local("folder", st_global("c(pwd)"))
	* a leading ~ is expanded here from HOME (USERPROFILE on Windows) rather
	* than left to each command's own handling of it
	local home : environment HOME
	if "`c(os)'" == "Windows" {
		local up : environment USERPROFILE
		local hd : environment HOMEDRIVE
		local hp : environment HOMEPATH
		if `"`up'"' != ""                  local home `"`up'"'
		else if `"`hd'`hp'"' != ""         local home `"`hd'`hp'"'
	}
	mata: st_local("folder", _projbk_tilde(st_local("folder"), st_local("home")))
	mata: st_local("pwd0", st_global("c(pwd)"))
	capture quietly cd `"`macval(folder)'"'
	if _rc {
		di as err `"projectbackup: folder not found: `macval(folder)'"'
		exit 601
	}
	mata: st_local("folder", st_global("c(pwd)"))   // now absolute + normalized
	quietly cd `"`macval(pwd0)'"'
	mata: st_local("base", pathbasename(st_local("folder")))
	if `"`macval(base)'"' == "" {
		local base "project"
	}

	*--- destinations and names ----------------------------------------------
	if `"`macval(prefix)'"' == "" {
		local prefix = "backup_" + subinstr(`"`macval(base)'"', " ", "_", .)
	}
	else {
		local prefix = subinstr(`"`macval(prefix)'"', " ", "_", .)
	}

	* some of the commands below read a backslash as a folder separator
	mata: st_local("bs", strofreal(strpos(st_local("prefix") + st_local("label"), char(92)) > 0))
	if `bs' {
		di as err "projectbackup: prefix() and label() may not contain a backslash"
		exit 198
	}

	local ownarch = `"`macval(archive)'"' != ""
	if `"`macval(archive)'"' == "" {
		local archive `"`macval(folder)'/_archive"'
	}
	mata: st_local("archive", _projbk_tilde(st_local("archive"), st_local("home")))
	mata: st_local("adexists", strofreal(direxists(st_local("archive"))))
	if !`adexists' & "`dryrun'" == "" & "`removeall'" == "" {
		mata: (void) _mkdir(st_local("archive"))
		mata: st_local("adexists", strofreal(direxists(st_local("archive"))))
		if !`adexists' {
			di as err `"projectbackup: cannot create archive folder: `macval(archive)'"'
			di as err "(its parent folder must already exist)"
			exit 693
		}
	}
	if `adexists' {                              // absolutize + normalize
		quietly cd `"`macval(archive)'"'
		mata: st_local("archive", st_global("c(pwd)"))
		quietly cd `"`macval(pwd0)'"'
	}

	*--- removeall: sweep the archive and stop -------------------------------
	* with dryrun, the files are listed and nothing is deleted
	if "`removeall'" != "" {
		local ndel 0
		local nwould 0
		if `adexists' {
		foreach ext in zip zippy {
			* List everything, then keep only this prefix's own names: the
			* prefix exactly, then "." or "_".  A bare `prefix'* glob also
			* matched other projects sharing the archive whose prefix merely
			* starts the same way (backup_wave1 vs backup_wave10).
			local todel : dir `"`macval(archive)'"' files "*.`ext'", respectcase nofail
			foreach f of local todel {
				mata: st_local("own", strofreal(_projbk_owned(st_local("f"), ///
					st_local("prefix"), "`ext'")))
				if !`own' continue
				if "`dryrun'" != "" {
					di as txt `"  would remove  `macval(f)'"'
					local ++nwould
					continue
				}
				capture rm `"`macval(archive)'/`macval(f)'"'
				if !_rc {
					di as txt `"  removed  `macval(f)'"'
					local ++ndel
				}
				else {
					di as err `"  could not remove  `macval(f)'"'
				}
			}
		}
		}
		if "`dryrun'" != "" {
			di as txt "projectbackup dry run: " as res `nwould' as txt " backup file(s) would be removed from " ///
				as res `"`macval(archive)'"'
			return local archive `"`macval(archive)'"'
			return scalar nremoved = 0
			exit
		}
		if "`toc'" != "" & `ndel' > 0 {
			_projbk_logline `"`macval(archive)'"' "(removed `ndel' backups)" "" "" `"`macval(note)'"'
		}
		di as txt "projectbackup: removed " as res `ndel' as txt " backup file(s) from " ///
			`"{browse `"`macval(archive)'"'}"'
		return local archive `"`macval(archive)'"'
		return scalar nremoved = `ndel'
		exit
	}

	*--- exclusion patterns (whitespace-separated; wildcards ok) ----------------
	* strip any quotes so exclude("a b*") and exclude(a b*) behave identically;
	* use a wildcard (e.g. exclude(raw*)) to match a name that contains spaces.
	local exlist : subinstr local exclude `"""' "", all
	if "`nodotfiles'" != "" local exlist `exlist' .*
	* always exclude the archive folder itself when it sits at the top level.
	* Compare forward-slash forms: c(pwd) returns backslashes on Windows, so
	* looking for `folder'/ in the raw path never matched there, and every
	* backup swept in all the earlier ones.  Windows paths ignore case.
	local F = subinstr(`"`macval(folder)'"', "\", "/", .)
	local A = subinstr(`"`macval(archive)'"', "\", "/", .)
	if "`c(os)'" == "Windows" {
		local F = lower(`"`macval(F)'"')
		local A = lower(`"`macval(A)'"')
	}
	if substr(`"`macval(F)'"', -1, 1) == "/" {
		local F = substr(`"`macval(F)'"', 1, strlen(`"`macval(F)'"') - 1)
	}
	if substr(`"`macval(A)'"', -1, 1) == "/" {
		local A = substr(`"`macval(A)'"', 1, strlen(`"`macval(A)'"') - 1)
	}
	if strpos(`"`macval(A)'"', `"`macval(F)'/"') == 1 {
		* take the name from the original path so its case survives
		local relarch = substr(`"`macval(archive)'"', strlen(`"`macval(F)'"') + 2, .)
		if !strpos(`"`macval(relarch)'"', "/") & !strpos(`"`macval(relarch)'"', "\") {
			local relex `"`macval(relarch)'"'
			if `ownarch' {
				di as txt `"note: the archive folder "`macval(relarch)'" is inside the source folder; nothing in it is backed up."'
			}
		}
		else {
			di as txt "note: archive() is nested below the top level of the source folder,"
			di as txt "      so earlier backups will be swept into every new backup."
			di as txt "      Consider a top-level folder (the default) or one outside the project."
		}
	}
	else if `"`macval(A)'"' == `"`macval(F)'"' {
		di as txt "note: archive() is the source folder itself; earlier backups at the top"
		di as txt "      level will be swept into every new backup."
	}
	* tab-join the patterns so Mata can split them safely
	local exjoined
	foreach pat of local exlist {
		local exjoined `"`exjoined'`=char(9)'`pat'"'
	}
	if `"`macval(relex)'"' != "" {
		local exjoined `"`exjoined'`=char(9)'`macval(relex)'"'
	}

	*--- zip name ---------------------------------------------------------------
	local stamp
	if "`timestamp'" != "" {
		local d : di %tdCCYYNNDD daily("`c(current_date)'", "DMY")
		local stamp = "_`d'_" + subinstr("`c(current_time)'", ":", "", .)
	}
	local lab
	if `"`label'"' != "" local lab = "_" + subinstr(`"`label'"', " ", "_", .)
	local zipbase `macval(prefix)'`macval(lab)'`stamp'
	local zipname `macval(zipbase)'.zip
	local zipfull `"`macval(archive)'/`macval(zipname)'"'

	capture confirm file `"`macval(zipfull)'"'
	if !_rc & "`replace'" == "" & "`dryrun'" == "" {
		if "`timestamp'" != "" {
			* a timestamped name is meant to be unique; a same-second collision
			* just gets a counter so rapid/scripted backups never fail.
			local k 1
			while !_rc {
				local zipbase `macval(prefix)'`macval(lab)'`stamp'_`k'
				local zipname `macval(zipbase)'.zip
				local zipfull `"`macval(archive)'/`macval(zipname)'"'
				local ++k
				capture confirm file `"`macval(zipfull)'"'
			}
		}
		else {
			di as err `"projectbackup: `macval(zipname)' already exists in the archive folder"'
			di as err "specify {bf:replace} to overwrite it, or {bf:timestamp} for unique names"
			exit 602
		}
	}

	if "`zippy'" != "" & "`replace'" == "" & "`dryrun'" == "" {
		capture confirm file `"`macval(archive)'/`macval(zipbase)'.zippy"'
		if !_rc {
			di as err `"projectbackup: `macval(zipbase)'.zippy already exists in the archive folder"'
			di as err "specify {bf:replace} to overwrite it, or {bf:timestamp} for unique names"
			exit 602
		}
	}

	* an earlier manifest is replaced; a file that is not a manifest is not
	if "`manifest'" != "" & "`dryrun'" == "" {
		mata: st_local("notours", strofreal(_projbk_notours(st_local("archive") + "/" + st_local("zipbase") + "_manifest.txt")))
		if `notours' {
			di as err `"projectbackup: `macval(zipbase)'_manifest.txt already exists in the archive folder"'
			di as err "and was not written by projectbackup; rename it, or choose another prefix()"
			exit 602
		}
	}

	*--- scan the tree (native Mata walk: counts, bytes, path lengths) ---------
	* the manifest goes to a temporary file until the zip has been written
	local manifile
	if "`manifest'" != "" & "`dryrun'" == "" tempfile manifile
	mata: _projbk_scan(st_local("folder"), st_local("exjoined"), st_local("manifile"))
	* sets: pb_nfiles pb_ndirs pb_bytes pb_maxdepth pb_maxplen pb_maxpfile
	*       pb_bigbytes pb_bigfile pb_nskip pb_nbad (files that cannot be read)

	if `pb_nbad' > 0 {
		di as err "projectbackup: " `pb_nbad' " file(s) cannot be read and are left out of the backup:"
		mata: _projbk_showbad(st_local("pb_badlist"))
	}
	if `pb_nfiles' == 0 {
		di as err `"projectbackup: nothing to back up in `macval(folder)'"'
		di as err "(no files found after exclusions)"
		exit 459
	}

	_projbk_sizestr `pb_bytes'
	local sizestr `r(s)'
	_projbk_sizestr `pb_bigbytes'
	local bigstr `r(s)'
	local nfc : di %20.0fc `pb_nfiles'
	local nfc = strtrim("`nfc'")

	*--- safety checks -----------------------------------------------------------
	* hard stops (override with force); soft warnings otherwise
	local stop 0
	local warn 0
	if `pb_bytes' > 2147483648 {
		di as `= cond("`force'" == "", "err", "txt")' ///
			"projectbackup: total size is `sizestr' -- over the 2 GB safety limit."
		local stop 1
	}
	if `pb_bigbytes' > 2147483648 {
		di as `= cond("`force'" == "", "err", "txt")' ///
			"projectbackup: a single file is over 2 GB (`bigstr'):"
		di as `= cond("`force'" == "", "err", "txt")' ///
			`"  `macval(pb_bigfile)'"'
		local stop 1
	}
	if `pb_nfiles' > 100000 {
		di as `= cond("`force'" == "", "err", "txt")' ///
			"projectbackup: `nfc' files -- over the 100,000-file safety limit."
		local stop 1
	}
	if `stop' & "`force'" == "" & "`dryrun'" == "" {
		_projbk_advice
		di as err "add {bf:force} to zip anyway, {bf:dryrun} to just measure, or see the advice above"
		exit 498
	}
	if `pb_bytes' > 524288000 & `pb_bytes' <= 2147483648 {
		di as txt "note: total size is `sizestr'; zipping may take a while."
		local warn 1
	}
	if `pb_nfiles' > 20000 & `pb_nfiles' <= 100000 {
		di as txt "note: `nfc' files; zipping may take a while."
		local warn 1
	}
	if `pb_maxplen' > 200 {
		di as txt "note: longest relative path is " as res `pb_maxplen' as txt " characters:"
		di as txt `"        `macval(pb_maxpfile)'"'
		di as txt "      Windows callers may hit the 260-character MAX_PATH limit when"
		di as txt "      this zip is extracted under a deep folder.  Consider shortening"
		di as txt "      nested folder/file names or extracting near the drive root."
		local warn 1
	}

	*--- dryrun: report and stop ---------------------------------------------------
	if "`dryrun'" != "" {
		di as txt ""
		di as txt "projectbackup dry run " as txt "{hline 40}"
		di as txt "  source folder:   " as res `"`macval(folder)'"'
		di as txt "  would write:     " as res `"`macval(zipfull)'"'
		di as txt "  files:           " as res "`nfc'"
		di as txt "  subfolders:      " as res `pb_ndirs'
		di as txt "  total size:      " as res "`sizestr'"
		di as txt "  largest file:    " as res "`bigstr'" as txt `"  (`macval(pb_bigfile)')"'
		di as txt "  deepest nesting: " as res `pb_maxdepth' as txt " level(s)"
		di as txt "  longest path:    " as res `pb_maxplen' as txt " character(s)"
		if `pb_nskip' > 0 ///
			di as txt "  excluded:        " as res `pb_nskip' as txt " top-level entr(ies)"
		if `stop' {
			di as txt ""
			_projbk_advice
		}
		else if !`warn' di as txt "  no size or path concerns found."
		di as txt "{hline 62}"
	}
	else {
		*--- zip it (paths stored relative to the source folder) ---------------
		mata: _projbk_ziplist(st_local("folder"), st_local("exjoined"))
		if `pb_nclash' > 0 {
			di as err "projectbackup: cannot add this file or folder to the zip, because of the"
			di as err "special character in its name; rename it and run projectbackup again:"
			mata: _projbk_showbad(st_local("pb_clash"))
			exit 198
		}
		* an existing zip is replaced only after the new one is complete; zipfile
		* would also expand a $ or a backtick in the path, and copy does not
		local zipout `"`macval(zipfull)'"'
		mata: st_local("odd", strofreal(strpos(st_local("zipfull"), char(36)) + strpos(st_local("zipfull"), char(96)) > 0))
		capture confirm file `"`macval(zipfull)'"'
		if !_rc | `odd' {
			tempfile zipnew
			local zipout `"`zipnew'"'
		}
		quietly cd `"`macval(folder)'"'
		capture quietly zipfile `ziplist', saving(`"`macval(zipout)'"', replace)
		local rc = _rc
		if !`rc' & `"`macval(zipout)'"' != `"`macval(zipfull)'"' {
			capture copy `"`macval(zipout)'"' `"`macval(zipfull)'"', replace
			local rc = _rc
		}
		quietly cd `"`macval(pwd0)'"'
		if `rc' {
			di as err "projectbackup: zipfile failed (r(`rc'))"
			exit `rc'
		}

		mata: st_local("zipbytes", strtrim(sprintf("%20.0f", _projbk_fsize(st_local("zipfull")))))
		_projbk_sizestr `zipbytes'
		local zsizestr `r(s)'

		if "`manifest'" != "" {
			capture copy `"`manifile'"' `"`macval(archive)'/`macval(zipbase)'_manifest.txt"', replace
			if _rc di as txt "note: could not write the manifest (r(`=_rc'))"
		}

		* compare the number of entries in the zip with the number of files found
		mata: st_local("nzip", strofreal(_projbk_nentries(st_local("zipfull")), "%20.0f"))
		if `nzip' >= 0 & `nzip' < `pb_nfiles' {
			di as err "projectbackup: warning: the zip contains `nzip' of the `nfc' files found"
			di as err "(zipfile does not follow links to folders, so files in a linked folder are left out)"
			local pb_nfiles `nzip'
			local nfc : di %20.0fc `pb_nfiles'
			local nfc = strtrim("`nfc'")
		}

		*--- optional .zippy copy (Stata Journal submissions) --------------------
		if "`zippy'" != "" {
			capture copy `"`macval(zipfull)'"' `"`macval(archive)'/`macval(zipbase)'.zippy"', replace
			if _rc di as txt "note: could not write the .zippy copy (r(`=_rc'))"
		}

		*--- optional backup log ---------------------------------------------------
		if "`toc'" != "" {
			_projbk_logline `"`macval(archive)'"' `"`macval(zipname)'"' "`nfc'" "`zsizestr'" `"`macval(note)'"'
		}

		*--- optional rotation -------------------------------------------------------
		* Rotate one timestamped series: this prefix, this call's label (none by
		* default), then exactly _YYYYMMDD_HHMMSS with an optional _n collision
		* counter.  Other labels, untimestamped backups, and other projects that
		* share the archive are never touched, and the zip just written is
		* never pruned.  Sorting is on the stamp and counter, not the file name.
		if "`keep'" != "" {
			mata: st_local("ndel", strofreal(_projbk_rotate(st_local("archive"), ///
				st_local("prefix") + st_local("lab"), st_local("zipname"), `keep')))
			if `ndel' < 0 {
				di as txt "note: keep() rotates only timestamped backups; none found, nothing pruned."
				di as txt "      add {bf:timestamp} so each backup gets a unique, sortable name."
			}
			else if `ndel' > 0 {
				di as txt "  (kept the newest `keep' timestamped backups of " ///
					as res `"`macval(prefix)'`macval(lab)'"' as txt ")"
			}
		}

		*--- summary --------------------------------------------------------------------
		local t1 = clock("`c(current_date)' `c(current_time)'", "DMY hms")
		local secs = (`t1' - `t0') / 1000
		di as txt ""
		di as txt "projectbackup " as txt "{hline 48}"
		di as txt "  source:   " as res `"`macval(folder)'"'
		di as txt "            " as res "`nfc'" as txt " files, " as res `pb_ndirs' ///
			as txt " subfolders, " as res "`sizestr'"
		di as txt "  archive:  " as res `"`macval(zipname)'"' as txt "  (" as res "`zsizestr'" as txt ")"
		if "`zippy'"    != "" {
			di as txt "  zippy:    " as res `"`macval(zipbase)'.zippy"'
		}
		if "`manifest'" != "" {
			di as txt "  manifest: " as res `"`macval(zipbase)'_manifest.txt"'
		}
		if "`toc'"      != "" di as txt "  log:      " as res "_backup_log.md" as txt "  (updated)"
		di as smcl `"  folder:   {browse `"`macval(archive)'"'}"'
		di as txt "{hline 62}"

		return local  zipfile `"`macval(zipfull)'"'
		if "`zippy'" != "" {
			return local zippy `"`macval(archive)'/`macval(zipbase)'.zippy"'
		}
		return scalar zipbytes = `zipbytes'
		return scalar seconds  = `secs'
	}

	*--- returns common to dryrun and real runs --------------------------------------
	return local  folder  `"`macval(folder)'"'
	return local  archive `"`macval(archive)'"'
	return local  size    "`sizestr'"
	return scalar nfiles   = `pb_nfiles'
	return scalar ndirs    = `pb_ndirs'
	return scalar bytes    = `pb_bytes'
	return scalar maxdepth = `pb_maxdepth'
	return scalar maxplen  = `pb_maxplen'
end


*--- append one row to _backup_log.md, creating it with a header if needed ------
program define _projbk_logline
	args archive zipname nfiles size note
	local tocfile `"`macval(archive)'/_backup_log.md"'
	local note = subinstr(`"`macval(note)'"', "|", "/", .)
	tempname fh
	capture confirm file `"`macval(tocfile)'"'
	if _rc {
		file open `fh' using `"`macval(tocfile)'"', write text
		file write `fh' "# Backup log" _n _n
		file write `fh' "Maintained by projectbackup (Stata).  Newest entries last." _n _n
		file write `fh' "| date | time | archive | files | size | note |" _n
		file write `fh' "|------|------|---------|-------|------|------|" _n
	}
	else {
		file open `fh' using `"`macval(tocfile)'"', write text append
	}
	file write `fh' `"| `c(current_date)' | `c(current_time)' | `macval(zipname)' | `nfiles' | `size' | `macval(note)' |"' _n
	file close `fh'
end


*--- human-readable byte counts -----------------------------------------------
program define _projbk_sizestr, rclass
	args b
	if `b' < 0 {
		return local s "unknown"
		exit
	}
	if `b' >= 1073741824      local s : di %9.2f (`b'/1073741824)
	else if `b' >= 1048576    local s : di %9.2f (`b'/1048576)
	else if `b' >= 1024       local s : di %9.1f (`b'/1024)
	else                      local s "`b'"
	local s = strtrim("`s'")
	* always a period as the decimal mark, even under -set dp comma-
	local s = subinstr("`s'", ",", ".", .)
	if `b' >= 1073741824      return local s "`s' GB"
	else if `b' >= 1048576    return local s "`s' MB"
	else if `b' >= 1024       return local s "`s' KB"
	else                      return local s "`s' bytes"
end


*--- advice for oversized projects ----------------------------------------------
program define _projbk_advice
	di as txt "advice for large projects:"
	di as txt "  - {bf:exclude()} the heavy subfolders (raw data, output, .git) and back"
	di as txt "    up code separately from data:"
	di as txt `"      projectbackup, exclude("data output .git") timestamp"'
	di as txt "  - back up big subfolders one at a time, each to its own zip:"
	di as txt `"      projectbackup "data/wave1", archive(../_archive) timestamp"'
	di as txt "  - Stata's {help zipfile} reads the whole tree through one process; for"
	di as txt "    multi-GB folders a dedicated archiver (7-Zip, tar) or a sync service"
	di as txt "    is faster and safer, and zips over 2 GB can fail to open in older"
	di as txt "    unzip tools."
end


version 14
mata:

// split a tab-joined pattern list into a rowvector
string rowvector _projbk_splittab(string scalar s)
{
	string rowvector r
	string scalar    rest, tok
	real scalar      p

	r    = J(1, 0, "")
	rest = s
	while (rest != "") {
		p = strpos(rest, char(9))
		if (p == 0) {
			tok  = rest
			rest = ""
		}
		else {
			tok  = substr(rest, 1, p - 1)
			rest = substr(rest, p + 1, .)
		}
		if (tok != "") r = r, tok
	}
	return(r)
}

// drop one pair of outer quotes, simple or compound
string scalar _projbk_unquote(string scalar s)
{
	s = strtrim(s)
	if (substr(s, 1, 2) == char(96) + char(34) & substr(s, -2, 2) == char(34) + char(39)) {
		return(substr(s, 3, strlen(s) - 4))
	}
	if (strlen(s) > 1 & substr(s, 1, 1) == char(34) & substr(s, -1, 1) == char(34)) {
		return(substr(s, 2, strlen(s) - 2))
	}
	return(s)
}

// file size in bytes without reading the file; -1 if unreadable
real scalar _projbk_fsize(string scalar fn)
{
	real scalar fh, sz

	fh = _fopen(fn, "r")
	if (fh < 0) return(-1)
	fseek(fh, 0, 1)
	sz = ftell(fh)
	fclose(fh)
	return(sz)
}

real scalar _projbk_match(string scalar name, string rowvector ex)
{
	real scalar j

	for (j = 1; j <= cols(ex); j++) {
		if (strmatch(strlower(name), strlower(ex[j]))) return(1)
	}
	return(0)
}

struct _projbk_S {
	real scalar     nfiles, ndirs, bytes, maxdepth, maxplen, bigbytes, nskip, np, nbad
	string scalar   bigfile, maxpfile, badlist
	string colvector paths
}

void _projbk_walk(string scalar root, string scalar rel, real scalar depth,
	string rowvector ex, struct _projbk_S scalar S)
{
	string colvector fls, drs
	string scalar    rpath, here
	real scalar      i, sz

	here = (rel == "" ? root : root + "/" + rel)
	fls  = dir(here, "files", "*", 0)
	drs  = dir(here, "dirs",  "*", 0)

	for (i = 1; i <= rows(fls); i++) {
		if (rel == "" & cols(ex) > 0 & _projbk_match(fls[i], ex)) {
			S.nskip = S.nskip + 1
			continue
		}
		rpath    = (rel == "" ? fls[i] : rel + "/" + fls[i])
		sz = _projbk_fsize(root + "/" + rpath)
		if (sz < 0) {
			S.nbad    = S.nbad + 1
			S.badlist = S.badlist + char(9) + rpath
			continue
		}
		S.nfiles = S.nfiles + 1
		if (sz > 0)             S.bytes = S.bytes + sz
		if (sz > S.bigbytes) {
			S.bigbytes = sz
			S.bigfile  = rpath
		}
		if (ustrlen(rpath) > S.maxplen) {
			S.maxplen  = ustrlen(rpath)
			S.maxpfile = rpath
		}
		if (depth > S.maxdepth) S.maxdepth = depth
		if (S.np >= rows(S.paths)) S.paths = S.paths \ J(rows(S.paths), 1, "")
		S.np          = S.np + 1
		S.paths[S.np] = rpath
	}
	for (i = 1; i <= rows(drs); i++) {
		if (rel == "" & cols(ex) > 0 & _projbk_match(drs[i], ex)) {
			S.nskip = S.nskip + 1
			continue
		}
		S.ndirs = S.ndirs + 1
		_projbk_walk(root, (rel == "" ? drs[i] : rel + "/" + drs[i]), depth + 1, ex, S)
	}
}

// 1 when the file exists and does not begin as a manifest does
real scalar _projbk_notours(string scalar f)
{
	real scalar fh
	string matrix l

	if (!fileexists(f)) return(0)
	fh = _fopen(f, "r")
	if (fh < 0) return(1)
	l = fget(fh)
	fclose(fh)
	if (l == J(0, 0, "")) return(1)
	return(substr(l, 1, 14) != "manifest for: ")
}

void _projbk_scan(string scalar root, string scalar exjoined, string scalar manifile)
{
	struct _projbk_S scalar S
	string rowvector ex
	string colvector p
	real scalar      fh, i

	S.nfiles   = 0
	S.ndirs    = 0
	S.bytes    = 0
	S.maxdepth = 0
	S.maxplen  = 0
	S.bigbytes = 0
	S.nskip    = 0
	S.np       = 0
	S.nbad     = 0
	S.badlist  = ""
	S.bigfile  = ""
	S.maxpfile = ""
	S.paths    = J(1024, 1, "")

	ex = _projbk_splittab(exjoined)
	_projbk_walk(root, "", 1, ex, S)

	if (manifile != "" & S.np > 0) {
		p = sort(S.paths[|1 \ S.np|], 1)
		unlink(manifile)
		fh = fopen(manifile, "w")
		fput(fh, "manifest for: " + root)
		fput(fh, sprintf("files: %g", S.nfiles))
		fput(fh, "")
		for (i = 1; i <= rows(p); i++) fput(fh, p[i])
		fclose(fh)
	}

	st_local("pb_nfiles",   strtrim(sprintf("%20.0f", S.nfiles)))
	st_local("pb_ndirs",    strtrim(sprintf("%20.0f", S.ndirs)))
	st_local("pb_bytes",    strtrim(sprintf("%20.0f", S.bytes)))
	st_local("pb_maxdepth", strtrim(sprintf("%20.0f", S.maxdepth)))
	st_local("pb_maxplen",  strtrim(sprintf("%20.0f", S.maxplen)))
	st_local("pb_bigbytes", strtrim(sprintf("%20.0f", S.bigbytes)))
	st_local("pb_nskip",    strtrim(sprintf("%20.0f", S.nskip)))
	st_local("pb_bigfile",  S.bigfile)
	st_local("pb_maxpfile", S.maxpfile)
	st_local("pb_nbad",     strtrim(sprintf("%20.0f", S.nbad)))
	st_local("pb_badlist",  S.badlist)
}

// list a tab-joined set of file names, whatever characters they contain
void _projbk_showbad(string scalar s)
{
	string rowvector r
	real scalar      i

	r = _projbk_splittab(s)
	for (i = 1; i <= cols(r); i++) printf("{txt}  %s\n", r[i])
}

// the top-level entries to zip, quoted, in local ziplist.  A name that Stata
// would expand or misread as a macro or a quote is passed as a pattern with ?
// for that character; if a pattern (or a name that contains * or ?) fits
// another entry too, the name goes into local pb_clash and nothing is zipped.
void _projbk_ziplist(string scalar root, string scalar exjoined)
{
	string rowvector ex, odd
	string colvector nm
	string scalar    p, list, clash
	real scalar      i, j

	ex  = _projbk_splittab(exjoined)
	nm  = dir(root, "dirs", "*", 0) \ dir(root, "files", "*", 0)
	odd = (char(96), char(36), char(34))
	if (st_global("c(os)") != "Windows") odd = odd, char(92)
	list = clash = ""
	for (i = 1; i <= rows(nm); i++) {
		if (cols(ex) > 0 & _projbk_match(nm[i], ex)) continue
		p = nm[i]
		for (j = 1; j <= cols(odd); j++) p = subinstr(p, odd[j], "?")
		if ((strpos(p, "*") | strpos(p, "?")) & sum(strmatch(nm, p)) > 1) clash = clash + char(9) + nm[i]
		list = list + " " + char(96) + char(34) + p + char(34) + char(39)
	}
	st_local("ziplist", list)
	st_local("pb_clash", clash)
	st_local("pb_nclash", strofreal(cols(_projbk_splittab(clash))))
}

// number of entries recorded at the end of a zip; -1 if it cannot be read
real scalar _projbk_nentries(string scalar fn)
{
	real scalar    fh, sz, n
	string scalar  b

	sz = _projbk_fsize(fn)
	if (sz < 22) return(-1)
	fh = _fopen(fn, "r")
	if (fh < 0) return(-1)
	fseek(fh, sz - 22, -1)
	b = fread(fh, 22)
	fclose(fh)
	if (bsubstr(b, 1, 4) != "PK" + char(5) + char(6)) return(-1)
	n = ascii(bsubstr(b, 11, 1)) + 256 * ascii(bsubstr(b, 12, 1))
	return(n == 65535 ? -1 : n)
}


// expand a leading ~ (alone, ~/ or ~\) to the home folder h
string scalar _projbk_tilde(string scalar p, string scalar h)
{
	if (substr(p, 1, 1) != "~" | h == "") return(p)
	if (strlen(p) > 1 & !anyof(("/", "\"), substr(p, 2, 1))) return(p)  // ~user: leave
	if (anyof(("/", "\"), substr(h, -1, 1)) & strlen(p) > 1) h = substr(h, 1, strlen(h) - 1)
	return(h + substr(p, 2, .))
}

// is fn one of prefix's backups with extension ext?  The prefix must be
// followed directly by "." or "_", so backup_wave1 does not own
// backup_wave10_*.zip in a shared archive folder.
real scalar _projbk_owned(string scalar fn, string scalar prefix, string scalar ext)
{
	real scalar L

	L = strlen(prefix)
	if (substr(fn, 1, L) != prefix) return(0)
	if (substr(fn, L + 1, 1) == "_") return(substr(fn, -strlen(ext) - 1, .) == "." + ext)
	return(substr(fn, L + 1, .) == "." + ext)
}

// prune the series stem_YYYYMMDD_HHMMSS[_n].zip in archive to the newest
// keep files, never deleting current (the zip just written).  Returns the
// number pruned, or -1 when no file of the series exists.
real scalar _projbk_rotate(string scalar archive, string scalar stem,
	string scalar current, real scalar keep)
{
	string colvector fl, nm, ky
	string scalar    rest, f, zp
	real scalar      i, L, n, ncur, ndel

	fl   = dir(archive, "files", "*.zip", 0)
	L    = strlen(stem)
	nm   = J(0, 1, "")
	ky   = J(0, 1, "")
	ncur = 0
	for (i = 1; i <= rows(fl); i++) {
		if (substr(fl[i], 1, L) != stem) continue
		rest = substr(fl[i], L + 1, .)
		if (!regexm(rest, "^_([0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9])_([0-9][0-9][0-9][0-9][0-9][0-9])(_([0-9]+))?\.zip$")) continue
		if (fl[i] == current) {
			ncur = 1
			continue
		}
		n  = (regexs(4) == "" ? 0 : strtoreal(regexs(4)))
		nm = nm \ fl[i]
		ky = ky \ (regexs(1) + regexs(2) + sprintf("%012.0f", n))
	}
	if (rows(nm) + ncur == 0) return(-1)
	ndel = rows(nm) - (keep - ncur)
	if (ndel <= 0) return(0)
	nm = nm[order(ky, 1)]
	for (i = 1; i <= ndel; i++) {
		f  = nm[i]
		zp = substr(f, 1, strlen(f) - 4) + ".zippy"
		unlink(archive + "/" + f)
		if (fileexists(archive + "/" + zp)) unlink(archive + "/" + zp)
		printf("{txt}  pruned   %s\n", f)
	}
	return(ndel)
}

end
