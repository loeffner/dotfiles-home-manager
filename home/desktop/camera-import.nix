# Import birding photos from the Canon camera (PTP / gphoto2) — run by hand:
# `camera-import`, `camera-import --today`, see `camera-import --help`.
#
# The Canon body (USB 04a9:32f7) enumerates as a PTP device, NOT a mountable
# disk (it shows in `lsusb` but never in `lsblk`), so frames are pulled with
# gphoto2 rather than mount + rsync. Each frame is then filed into
# /nas/andreas/photography/<yymmdd> by its EXIF capture date, so a multi-day
# trip fans out into per-day folders.
#
# `--today` / `--since DATE` imports only the frames taken from that day on, and
# `--new-days` only those from days with no NAS folder yet — both for a card
# that still holds already-imported (and culled) shots. `--dry-run` lists what
# would be imported.
#
# Same-name frames: Canon's counter wraps at 9999, so two different frames can
# both be IMG_0001.CR3 (in 100CANON and 101CANON, possibly on the same day).
# Staging mirrors the camera's folders, so they never meet there; on the NAS a
# name that is taken by a *different* file gets a "-1", "-2", … suffix, while a
# byte-identical file counts as already imported. That keeps re-imports of a
# not-yet-wiped card idempotent: the same frame always lands on the same name.
#
# The SD card is NEVER touched — this only copies; the card is wiped by hand.
# That also makes the card the safety net: a partial or failed NAS write loses
# nothing, since the originals are still on the card until you clear it. So
# anything that leaves a frame behind ends in a red "keep the card" failure.
{ pkgs, ... }:
let
  dest = "/nas/andreas/photography";
  nasMount = "/nas";

  camera-import = pkgs.writeShellApplication {
    name = "camera-import";
    runtimeInputs = [
      pkgs.gphoto2 # pull files off the camera over PTP
      pkgs.exiftool # read the EXIF capture date
      pkgs.libnotify # notify-send — desktop notifications (errors)
      pkgs.quickshell # qs ipc call — drive the progress OSD in the bar
      pkgs.util-linux # mountpoint
      pkgs.coreutils # mktemp / seq / stdbuf / date / tee / sort / stat / cp
      pkgs.findutils
      pkgs.diffutils # cmp — is the file already on the NAS?
      pkgs.gnugrep
      pkgs.gawk # select frames from the camera listing (strftime for --dry-run)
    ];
    text = ''
      dest=${dest}
      nas_mount=${nasMount}

      usage() {
        cat <<'EOF'
      Usage: camera-import [--today | --since DATE] [--new-days] [--dry-run]

      Copy photos off the camera (PTP) and file them into ${dest}/<yymmdd>
      by EXIF capture date. Without options, everything on the card is imported;
      frames already on the NAS are skipped.

        -t, --today        only photos taken today (same as --since today)
        -s, --since DATE   only photos taken on or after DATE, in whole days —
                           anything `date -d` takes: 2026-12-01, yesterday,
                           "3 days ago"
        -N, --new-days     only photos from days that have no <yymmdd> folder
                           on the NAS yet (combines with --today / --since)
        -n, --dry-run      list what would be imported; copy nothing
        -h, --help         show this help
      EOF
      }

      since="" day="" cutoff=0 dry_run=0 new_days=0
      while [ $# -gt 0 ]; do
        case "$1" in
          -t | --today) since=today ;;
          -s | --since)
            [ $# -ge 2 ] || { usage >&2; exit 2; }
            since=$2
            shift
            ;;
          --since=*) since=''${1#--since=} ;;
          -N | --new-days) new_days=1 ;;
          -n | --dry-run) dry_run=1 ;;
          -h | --help) usage; exit 0 ;;
          *) echo "camera-import: unknown option '$1'" >&2; usage >&2; exit 2 ;;
        esac
        shift
      done

      # --since is day-granular: "today" means from local midnight, not from now.
      if [ -n "$since" ]; then
        day=$(date -d "$since" +%F 2>/dev/null) \
          || { echo "camera-import: can't parse date '$since'" >&2; exit 2; }
        cutoff=$(date -d "$day" +%s)
      fi

      # Push progress into the Quickshell OSD (CameraImport.qml). Best-effort: if
      # the bar isn't running the calls just fail and the import proceeds.
      qsipc() { qs ipc call cameraImport "$@" >/dev/null 2>&1 || true; }
      # notify-send must never abort the script (set -e): the user bus may not be
      # reachable, and a missing toast is not a failure.
      note() { notify-send -a camera-import "Camera import" "$1" || true; }
      fail() { qsipc fail "$1"; note "⚠ $1"; echo "camera-import: $1" >&2; exit 1; }

      # Guard: never write into an unmounted mountpoint, or we would silently
      # fill the local root disk under /nas instead of the NAS share. (A dry
      # run writes nothing, but --new-days still has to read the NAS.)
      if [ "$dry_run" = 0 ] || [ "$new_days" = 1 ]; then
        mountpoint -q "$nas_mount" || fail "$nas_mount is not mounted — aborting."
      fi

      # --new-days: the day folders already on the NAS, snapshotted NOW — filing
      # creates folders, and the first frame of a new day must not turn the
      # rest of that day into "already imported".
      existing_days=""
      declare -A had_day=()
      if [ "$new_days" = 1 ]; then
        existing_days=$(find "$dest" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2>/dev/null \
          | grep -E '^[0-9]{6}$' | tr '\n' ' ' || true)
        for d in $existing_days; do had_day[$d]=1; done
      fi

      # A freshly plugged-in / switched-on camera can take a moment to answer
      # PTP; give it a few tries.
      for _ in $(seq 1 10); do
        gphoto2 --auto-detect 2>/dev/null | grep -qE 'usb:[0-9]' && break
        sleep 1
      done
      gphoto2 --auto-detect 2>/dev/null | grep -qE 'usb:[0-9]' \
        || fail "no camera detected over PTP."

      # One listing drives the progress total, the --since selection and the dry
      # run. Lines read "#<n> <name> rd <size> KB <w>x<h> <mime> <mtime>": <n> is
      # numbered depth-first across all camera folders — the same order
      # --get-file resolves numbers in — and <mtime> is the camera's file time.
      # Some bodies don't list recursively; then this is empty (see fallbacks).
      listing=$(gphoto2 --list-files 2>/dev/null | grep -E '^#[0-9]' || true)

      # pick MODE SINCE_SLACK DAY_SLACK — apply --since / --new-days to the
      # listing by camera time, allowing each frame's stamp to be off by up to
      # SINCE_SLACK seconds for the --since cut, and by up to DAY_SLACK seconds
      # for the --new-days check (kept if its day ±DAY_SLACK has no folder).
      #   range: print "COUNT RANGE" for the kept frames, e.g. "7 12-16,20-21"
      #          (RANGE is a --get-file range); exit 3 if the listing carries
      #          no timestamps to select by.
      #   list:  print the kept frames for --dry-run.
      pick() {
        printf '%s\n' "$listing" | awk -v mode="$1" -v sslack="$2" -v dslack="$3" \
          -v cutoff="$cutoff" -v newdays="$new_days" -v have="$existing_days" -v what="$what" '
          function keep(t) {
            if (t + sslack < cutoff) return 0
            if (!newdays) return 1
            return !(strftime("%y%m%d", t - dslack) in seen) ||
                   !(strftime("%y%m%d", t) in seen) ||
                   !(strftime("%y%m%d", t + dslack) in seen)
          }
          function flush() { if (run) out = out (out == "" ? "" : ",") (lo == hi ? lo : lo "-" hi) }
          BEGIN { split(have, a, " "); for (i in a) seen[a[i]] = 1 }
          {
            stamped = $NF ~ /^[0-9]+$/
            if (mode == "range" && !stamped) { nostamp = 1; exit }
            if (stamped && !keep($NF + 0)) next
            count++
            if (mode == "list") {
              printf "  %-16s %s\n", $2, stamped ? strftime("%F %T", $NF) : "(no camera time, EXIF date decides)"
              next
            }
            n = substr($1, 2) + 0
            if (run && n == hi + 1) { hi = n; next }
            flush(); lo = hi = n; run = 1
          }
          END {
            if (mode == "list") { printf "%d file(s) would be imported%s.\n", count, what; exit }
            if (nostamp) exit 3
            flush(); print count + 0, out
          }'
      }

      what=""
      [ -z "$since" ] || what+=" taken on/after $day"
      [ "$new_days" = 0 ] || what+=" from days with no NAS folder yet"
      if [ "$dry_run" = 1 ]; then
        [ -n "$listing" ] || fail "the camera returned no file listing."
        pick list 0 0
        exit 0
      fi

      # What to pull: everything, or — with --since / --new-days — only the
      # selected frames, so a card full of already-imported shots isn't dragged
      # over PTP again. The selection has slack on purpose: the camera's file
      # time and the EXIF capture time can disagree by a timezone offset, and
      # cutting too eagerly here would silently leave frames behind. The exact
      # cut is made at filing time, on the EXIF date the frame is filed by.
      # --since reaches back a whole day (costs one extra day of frames at
      # most); --new-days allows ±6 h — a whole day there would keep nearly
      # every frame, since the days around a shoot rarely have folders. 6 h is
      # well past the UTC+1/+2 offset a mixed-up clock could introduce.
      get=(--get-all-files)
      total=$(printf '%s' "$listing" | grep -c '^#' || true)
      if [ -n "$what" ]; then
        if [ -n "$listing" ] && sel=$(pick range 86400 21600); then
          read -r total range <<<"$sel"
          if [ "$total" -eq 0 ]; then
            note "Nothing to import — no photos$what."
            echo "camera-import: nothing to import — no photos$what." >&2
            exit 0
          fi
          get=(--get-file "$range")
        else
          echo "camera-import: no usable camera listing — pulling the whole card, filtering by EXIF date." >&2
        fi
      fi
      qsipc start "$total"

      work=$(mktemp -d)
      # shellcheck disable=SC2064
      trap "rm -rf '$work'" EXIT
      staging=$work/staging
      mkdir "$staging"

      # Pull the frames off the card into local staging first, mirroring the
      # camera's folders (%F = e.g. store_00020001/DCIM/100CANON) so two frames
      # with the same name in different camera folders can't clash. The card is
      # left completely untouched. --skip-existing keeps gphoto2
      # non-interactive should a clash still happen (it would prompt
      # "overwrite?" and hang); such a frame is reported below. We stream
      # gphoto2's output (line-buffered via stdbuf) and tick the OSD on each
      # saved file; the log keeps the rest (errors) for the report. pipefail
      # propagates a gphoto2 failure out of the pipe so the guard catches it.
      if ! ( cd "$staging" && stdbuf -oL gphoto2 "''${get[@]}" \
        --filename '%F/%f.%C' --skip-existing 2>&1 ) \
        | tee "$work/gphoto2.log" | while IFS= read -r line; do
            case "$line" in
              'Saving file as'*) count=$((''${count:-0} + 1)); qsipc progress "$count" "$total" ;;
            esac
          done; then
        grep -v '^Saving file as' "$work/gphoto2.log" >&2 || true
        fail "gphoto2 download failed."
      fi
      if grep '^Skip existing file' "$work/gphoto2.log" >&2; then
        fail "the camera listed a file twice — not all frames were downloaded; keep the card."
      fi

      # ── Filing phase ──────────────────────────────────────────────────────
      mapfile -t staged < <(find "$staging" -type f)

      # Capture date (YYYYMMDD) per staged file: DateTimeOriginal (most
      # reliable), else CreateDate, else the file mtime. -ext '*' reads every
      # file, not just known image types; a file exiftool can't read at all
      # falls back to its mtime below, so nothing is silently left out.
      declare -A taken=()
      while IFS=$'\t' read -r dir name dto cdate mdate; do
        for v in "$dto" "$cdate" "$mdate"; do
          if [[ $v =~ ^[0-9]{8}$ ]]; then taken["$dir/$name"]=$v; break; fi
        done
      done < <(exiftool -r -ext '*' -m -q -q -T -d %Y%m%d \
        -Directory -FileName -DateTimeOriginal -CreateDate -FileModifyDate \
        "$staging" 2>/dev/null || true)

      # Plan: one line per file — "<NAS day folder> TAB <frame key> TAB <file>".
      # The frame key (camera folder + name without extension) groups a RAW+JPEG
      # pair, so both halves always get the same suffix. --since drops frames
      # from before $day, --new-days frames from days that already had a folder,
      # both by the date they'd be filed under.
      older=0 old_days=0
      plan=$work/plan
      : >"$plan"
      for f in "''${staged[@]}"; do
        t=''${taken[$f]:-$(date -r "$f" +%Y%m%d)}
        if [ -n "$since" ] && [[ $t < ''${day//-/} ]]; then
          older=$((older + 1))
          continue
        fi
        if [ -n "''${had_day[''${t:2}]+x}" ]; then
          old_days=$((old_days + 1))
          continue
        fi
        name=''${f##*/}
        printf '%s\t%s\t%s\n' "$dest/''${t:2}" "''${f%/*}/''${name%.*}" "$f" >>"$plan"
      done
      filing_total=$(wc -l <"$plan")
      qsipc filing "$filing_total"

      # target DIR FILE SUFFIX → DIR/<name><suffix>.<ext>
      target() {
        local name=''${2##*/}
        if [[ $name == *.* ]]; then
          printf '%s/%s%s.%s\n' "$1" "''${name%.*}" "$3" "''${name##*.}"
        else
          printf '%s/%s%s\n' "$1" "$name" "$3"
        fi
      }
      same() { [ "$(stat -c %s "$1")" = "$(stat -c %s "$2")" ] && cmp -s "$1" "$2"; }

      # file_frame DIR FILE… — file one frame (all its files) into DIR, under the
      # first suffix ("", "-1", "-2", …) where every file's name is either free
      # or already holds that very file. Deterministic, so a re-import finds the
      # earlier copy again instead of filing a second one. Copies go to a .part
      # name first: an interrupted run never leaves a truncated photo that a
      # later run would mistake for a different frame.
      imported=0 dupes=0 failed=0 renamed=0 filed=0
      file_frame() {
        local dir=$1 i=0 sfx="" f t fits
        shift
        if ! mkdir -p "$dir"; then
          failed=$((failed + $#))
          return
        fi
        while :; do
          fits=1
          for f; do
            t=$(target "$dir" "$f" "$sfx")
            if [ -e "$t" ] && ! same "$f" "$t"; then fits=0; break; fi
          done
          [ "$fits" = 0 ] || break
          i=$((i + 1))
          sfx=-$i
        done
        for f; do
          t=$(target "$dir" "$f" "$sfx")
          if [ -e "$t" ]; then
            dupes=$((dupes + 1))
          elif cp -- "$f" "$t.part" && { touch -r "$f" "$t.part" 2>/dev/null || true; } \
            && mv -- "$t.part" "$t"; then
            imported=$((imported + 1))
            if [ -n "$sfx" ]; then
              renamed=$((renamed + 1))
              echo "camera-import: ''${f#"$staging"/} → ''${t#"$dest"/} (name taken by another frame)"
            fi
          else
            rm -f -- "$t.part"
            failed=$((failed + 1))
            echo "camera-import: failed to copy ''${f#"$staging"/} → $t" >&2
          fi
          filed=$((filed + 1))
          qsipc progress "$filed" "$filing_total"
        done
      }

      key="" frame_dir="" frame=()
      while IFS=$'\t' read -r dir k f; do
        if [ "$dir/$k" != "$key" ] && [ ''${#frame[@]} -gt 0 ]; then
          file_frame "$frame_dir" "''${frame[@]}"
          frame=()
        fi
        key=$dir/$k frame_dir=$dir
        frame+=("$f")
      done < <(sort "$plan")
      [ ''${#frame[@]} -eq 0 ] || file_frame "$frame_dir" "''${frame[@]}"

      summary="$imported filed to $dest"
      [ "$renamed" -eq 0 ] || summary+=" ($renamed renamed to avoid a name clash)"
      [ "$dupes" -eq 0 ] || summary+=", $dupes already there"
      [ "$older" -eq 0 ] || summary+=", $older from before $day left out"
      [ "$old_days" -eq 0 ] || summary+=", $old_days from days already on the NAS left out"
      echo "camera-import: $summary."

      # Anything that should have been filed but wasn't means the card must NOT
      # be wiped — say so loudly instead of finishing green.
      [ "$failed" -eq 0 ] || fail "$failed file(s) failed to copy ($summary) — keep the card."

      qsipc finish "$imported"
    '';
  };

  # zsh completion. Lands in ~/.nix-profile/share/zsh/site-functions, which is
  # already on $fpath. --since suggests the past week, but takes anything
  # `date -d` does.
  completion = pkgs.writeTextDir "share/zsh/site-functions/_camera-import" ''
    #compdef camera-import

    _camera_import_dates() {
      zmodload -F zsh/datetime b:strftime p:EPOCHSECONDS
      local -a dates
      local i d wd
      dates=('today:from today on' 'yesterday:from yesterday on')
      for i in {2..7}; do
        strftime -s d %F $(( EPOCHSECONDS - i * 86400 ))
        strftime -s wd %A $(( EPOCHSECONDS - i * 86400 ))
        dates+=("$d:$wd")
      done
      _describe -t dates 'date (anything date -d takes)' dates
    }

    _arguments -s \
      '(-t --today -s --since)'{-t,--today}'[only photos taken today]' \
      '(-t --today -s --since)'{-s,--since=}'[only photos taken on or after DATE]:date:_camera_import_dates' \
      '(-N --new-days)'{-N,--new-days}'[only photos from days with no NAS folder yet]' \
      '(-n --dry-run)'{-n,--dry-run}'[list what would be imported, copy nothing]' \
      '(- *)'{-h,--help}'[show help]'
  '';
in
{
  home.packages = [
    camera-import
    completion
  ];
}
