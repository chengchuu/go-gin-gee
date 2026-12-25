#!/usr/bin/env bash
# Apply each folder's own icon.ico to Finder. Compatible with macOS Bash 3.2.
set -u

usage() {
  printf '%s\n' \
    'Usage: batch-set-folder-icons.sh --path DIRECTORY [options]' \
    'Preview the selected folder and its descendants by default.' \
    '  --apply                  Set Finder icons instead of previewing' \
    '  --overwrite              Refresh existing custom icons (still needs --apply)' \
    '  --exclude-name NAME      Prune an exact directory name (repeatable)' \
    '  --no-default-exclusions  Disable built-in directory exclusions' \
    '  -h, --help               Show this help'
}

usage_error() {
  printf 'Error: %s\n' "$1" >&2
  usage >&2
  exit 2
}

root=''
apply=0
overwrite=0
defaults=1
excluded=()
while (( $# )); do
  case $1 in
    --path|--path=*|--exclude-name|--exclude-name=*)
      option=${1%%=*}
      if [[ $1 == *=* ]]; then
        value=${1#*=}
      else
        [[ $# -ge 2 && $2 != -* ]] || usage_error "Missing value for $1."
        shift
        value=$1
      fi
      [[ -n $value ]] || usage_error "Empty value for $option."
      if [[ $option == --path ]]; then
        root=$value
      else
        [[ $value != */* && $value != . && $value != .. ]] || usage_error 'Expected a directory name, not a path.'
        excluded+=("$value")
      fi
      ;;
    --apply) apply=1 ;;
    --overwrite) overwrite=1 ;;
    --no-default-exclusions) defaults=0 ;;
    -h|--help) usage; exit 0 ;;
    *) usage_error "Unknown option: $1" ;;
  esac
  shift
done

while [[ $root != / && $root == */ ]]; do root=${root%/}; done
[[ -d $root ]] || usage_error 'Specify a real directory with --path.'
[[ $root == /* ]] || root=$PWD/$root
component=$root
while [[ -n $component ]]; do
  [[ ! -L $component ]] || usage_error "Symbolic link in target path: $component"
  component=${component%/*}
done
[[ $(uname -s) == Darwin ]] || { echo 'Requires macOS.' >&2; exit 1; }
for tool in osascript xattr find; do
  command -v "$tool" >/dev/null || { echo "Requires $tool." >&2; exit 1; }
done
# Keep relative PATH entries anchored to the caller, not the scanned tree.
# The final slash protects trailing newlines from command substitution.
root=$(CDPATH='' cd -P -- "$root" && printf '%s/' "$PWD") || exit 1
root=${root%/}

# Mirror the PowerShell directory defaults, but deliberately select icon.ico.
if (( defaults )); then
  excluded+=(.git .svn .hg .bzr .jj .sl .vscode .idea .vs node_modules .photo-dates)
fi
shopt -s nocasematch nullglob
scan=(-P "$root" -type d)
if (( ${#excluded[@]} )); then
  for name in "${excluded[@]}"; do
    ancestor=$root
    while [[ $ancestor != / ]]; do
      [[ ${ancestor##*/} != "$name" ]] || usage_error "Excluded directory: $ancestor"
      ancestor=${ancestor%/*}
      [[ -n $ancestor ]] || break
    done
    # find -iname takes a pattern. Escape user-supplied metacharacters.
    pattern=${name//\\/\\\\}
    pattern=${pattern//\*/\\*}
    pattern=${pattern//\?/\\?}
    pattern=${pattern//\[/\\[}
    scan+=('!' '(' -iname "$pattern" -prune ')')
  done
fi

# NSURLCustomIconKey can be nil even after AppKit sets a folder icon.
# Check kHasCustomIcon (0x0400, big endian) and the actual resource fork.
has_finder_icon() {
  local info bytes
  [[ -f $2 && ! -L $2 && ! -s $2 && -s $2/..namedfork/rsrc ]] || return 1
  info=$(xattr -px com.apple.FinderInfo "$1") || return 1
  read -r -a bytes <<< "$info"
  [[ ${bytes[8]:-} == [[:xdigit:]][4567c-fC-F] ]]
}

# Pass paths as arguments, never as JavaScript source. The custom icon key
# differs from the effective icon, which exists even for an ordinary folder.
folder_icon() {
  osascript -l JavaScript -e '
    ObjC.import("AppKit");
    ObjC.import("ImageIO");
    function customIcon(path) {
      var url = $.NSURL.fileURLWithPath(path), icon = Ref(), error = Ref();
      if (!url.getResourceValueForKeyError(icon, $.NSURLCustomIconKey, error))
        throw Error("Cannot read custom icon: " + ObjC.unwrap(error[0].localizedDescription));
      return !icon[0].isNil();
    }
    function run(args) {
      var dir = args[0], source = args[1];
      var existing = customIcon(dir) || args[4] === "1";
      if (existing && args[3] !== "1") return "EXISTING";
      var image = $.NSImage.alloc.initWithContentsOfFile(source);
      if (image.isNil() || !image.isValid) throw Error("Cannot decode icon.ico");
      var data = $.CGImageSourceCreateWithURL($.NSURL.fileURLWithPath(source), null);
      var type = ObjC.unwrap(ObjC.castRefToObject($.CGImageSourceGetType(data)));
      if (type !== "com.microsoft.ico") throw Error("Expected ICO, got " + type);
      if (args[2] !== "1") return "PREVIEW";
      if (!$.NSWorkspace.sharedWorkspace.setIconForFileOptions(image, dir, 0))
        throw Error("Finder icon assignment failed");
      return "UPDATED";
    }
  ' "$1" "$2" "$apply" "$overwrite" "$3"
}

process_folder() {
  local dir=$1 icon=$2 resource=$1/$'Icon\r' present=0 reason result
  if has_finder_icon "$dir" "$resource"; then present=1; fi
  if (( $# > 2 )); then
    reason='Ambiguous icon.ico names'
  elif [[ -L $dir || ! -d $dir || -L $icon || ! -f $icon ]]; then
    reason='Not a real directory or regular icon file'
  elif [[ -L $resource || ( -e $resource && $present == 0 ) ]]; then
    reason='Unsafe Finder icon resource'
  elif ! result=$(folder_icon "$dir" "$icon" "$present" </dev/null); then
    printf '[FAILED] %q (Icon processing failed)\n' "$dir" >&2
    ((failed+=1))
    return
  else
    case $result in
      PREVIEW|UPDATED)
        if [[ $result == UPDATED ]] && ! has_finder_icon "$dir" "$resource"; then
          printf '[FAILED] %q (Cannot verify assigned icon)\n' "$dir" >&2
          ((failed+=1))
          return
        fi
        printf '[%s] %q\n' "$result" "$dir"
        ((changed+=1))
        return ;;
      EXISTING) reason='Existing custom icon' ;;
      *) printf '[FAILED] %q (Unexpected icon result)\n' "$dir" >&2; ((failed+=1)); return ;;
    esac
  fi
  printf '[SKIPPED] %q (%s)\n' "$dir" "$reason"
  ((skipped+=1))
}

SECONDS=0
changed=0
skipped=0
failed=0
complete=0
# A final empty record distinguishes success from an incomplete traversal.
while IFS= read -r -d '' dir; do
  if [[ -z $dir ]]; then complete=1; break; fi
  icons=("$dir"/[Ii][Cc][Oo][Nn].[Ii][Cc][Oo])
  (( ${#icons[@]} )) || continue
  process_folder "$dir" "${icons[@]}"
done < <(find "${scan[@]}" -print0 && printf '\0')

if (( ! complete )); then echo 'Incomplete directory scan.' >&2; fi
if (( apply )); then
  printf 'Updated %d folder(s).' "$changed"
else
  printf 'Would update %d folder(s).' "$changed"
fi
printf ' Skipped: %d. Failed: %d.\nElapsed: %d s\n' "$skipped" "$failed" "$SECONDS"
(( complete && failed == 0 ))
