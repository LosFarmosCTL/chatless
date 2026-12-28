#!/usr/bin/env bash
# Search installed Xcode iOS SDK .swiftinterface headers by symbol, regex, or @available version.
# Handles SDK symlink resolution, arm64/x86_64 architecture selection, Cryptex frameworks
# (WebKit, AuthenticationServices), SwiftUICore, and usr/lib/swift overlays.

set -euo pipefail

SDK_NAME="iphonesimulator"
MODULE_FILTER=""
EXACT_MODULE=""
AVAIL_VERSION=""
USE_REGEX=0
IGNORE_CASE=0
CONTEXT_LINES=""
FULL_PATH=0
LIST_MODULES=0
SHOW_INFO=0

usage() {
  cat <<'EOF'
Usage: sdk-search.sh [options] [query]

Search installed Xcode SDK .swiftinterface files for public APIs, signatures, or @available annotations.

Options:
  -m, --module <name>       Filter by module (case-insensitive; auto-includes <Name>Core and _<Name>_SwiftUI/_UIKit/_CoreData overlays).
                            Accepts comma-separated names (e.g. -m SwiftUI,Foundation).
      --exact-module <name> Filter to strictly one .swiftmodule name (case-insensitive).
  -a, --available <ver>     Search @available(iOS|anyAppleOS ...) for version(s), e.g. 26, 27, 26.4, or "26|27".
                            Can be used alone (lists available declarations) or with <query> (filters matched blocks).
  -r, --regex               Treat <query> as an extended regex (grep -E) instead of a literal string (grep -F).
  -i, --ignore-case         Case-insensitive search for <query>.
  -C, --context <n>         Lines of context around each match (default: 2 for symbol search, 1 for -a only).
      --sdk <name>          xcrun SDK name (default: iphonesimulator; e.g. iphoneos, macosx).
      --full-path           Print full .swiftinterface file paths instead of <Module>:<line>.
      --list-modules        List all discovered .swiftinterface modules in the SDK.
      --info                Show Xcode version, SDK version, path, architecture triple, and interface count.
  -h, --help                Show this help.

Examples:
  sdk-search.sh -m SwiftUI toolbarMinimizationBehavior
  sdk-search.sh -m WebKit WebPage
  sdk-search.sh -m SwiftData -a 27
  sdk-search.sh -m Foundation -a 26 MainActorMessage
  sdk-search.sh -r "public func (alert|confirmationDialog)\(" -m SwiftUI

Note: Objective-C/Clang-only frameworks without .swiftinterface files (e.g. BackgroundTasks,
UIGlassEffect, UIUpdateLink, ASWebAuthenticationSession.Callback) can be inspected with:
  xcrun swift-symbolgraph-extract -module-name <Module> -target arm64-apple-ios26.0-simulator \
    -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -output-dir "$(mktemp -d)"
EOF
}

QUERY=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -m|--module)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument" >&2; exit 2; }
      MODULE_FILTER="$2"; shift 2 ;;
    --exact-module)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument" >&2; exit 2; }
      EXACT_MODULE="$2"; shift 2 ;;
    -a|--available)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument" >&2; exit 2; }
      AVAIL_VERSION="$2"; shift 2 ;;
    -r|--regex)
      USE_REGEX=1; shift ;;
    -i|--ignore-case)
      IGNORE_CASE=1; shift ;;
    -C|--context)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument" >&2; exit 2; }
      CONTEXT_LINES="$2"; shift 2 ;;
    --sdk)
      [[ $# -ge 2 ]] || { echo "Error: $1 requires an argument" >&2; exit 2; }
      SDK_NAME="$2"; shift 2 ;;
    --full-path)
      FULL_PATH=1; shift ;;
    --list-modules)
      LIST_MODULES=1; shift ;;
    --info)
      SHOW_INFO=1; shift ;;
    -h|--help)
      usage; exit 0 ;;
    --)
      shift
      if [[ $# -gt 0 ]]; then QUERY="$1"; shift; fi
      break ;;
    -*)
      echo "Error: unknown option '$1' (use --help)" >&2; exit 2 ;;
    *)
      if [[ -z "$QUERY" ]]; then
        QUERY="$1"; shift
      else
        echo "Error: unexpected positional argument '$1'" >&2; exit 2
      fi ;;
  esac
done

SDK_PATH=$(xcrun --sdk "$SDK_NAME" --show-sdk-path 2>/dev/null) || {
  echo "Error: failed to resolve SDK '$SDK_NAME' via xcrun" >&2
  exit 2
}

# Pick one architecture triple to avoid duplicating every declaration across arm64 + x86_64.
pick_triple() {
  local candidates=()
  case "$SDK_NAME" in
    iphonesimulator*) candidates=("arm64-apple-ios-simulator" "x86_64-apple-ios-simulator") ;;
    iphoneos*)        candidates=("arm64-apple-ios" "arm64e-apple-ios") ;;
    macosx*)          candidates=("arm64-apple-macos" "x86_64-apple-macos") ;;
    *)                candidates=("arm64-apple-ios-simulator" "arm64-apple-ios" "arm64-apple-macos") ;;
  esac
  local t
  for t in "${candidates[@]}"; do
    if [[ -f "$SDK_PATH/usr/lib/swift/Swift.swiftmodule/$t.swiftinterface" ]]; then
      echo "$t"
      return 0
    fi
  done
  # Fallback: discover first .swiftinterface filename in the SDK.
  local first
  first=$(find "$SDK_PATH/" -type f -name '*.swiftinterface' -print -quit 2>/dev/null || true)
  if [[ -n "$first" ]]; then
    basename "$first" .swiftinterface
    return 0
  fi
  return 1
}

TRIPLE=$(pick_triple) || {
  echo "Error: no .swiftinterface files found under '$SDK_PATH/'" >&2
  exit 2
}

# Trailing slash on "$SDK_PATH/" is essential because versioned SDK paths are symlinks.
ALL_FILES=()
while IFS= read -r f; do
  ALL_FILES+=("$f")
done < <(find "$SDK_PATH/" -type f -name "$TRIPLE.swiftinterface" | sort)

if [[ ${#ALL_FILES[@]} -eq 0 ]]; then
  echo "Error: zero $TRIPLE.swiftinterface files discovered in '$SDK_PATH/'" >&2
  exit 2
fi

module_name_from_path() {
  local p="$1"
  local dir
  dir=$(basename "$(dirname "$p")")
  echo "${dir%.swiftmodule}"
}

if [[ $SHOW_INFO -eq 1 ]]; then
  xcodebuild -version 2>/dev/null || true
  echo "SDK: $SDK_NAME ($(xcrun --sdk "$SDK_NAME" --show-sdk-version 2>/dev/null || echo unknown))"
  echo "Path: $SDK_PATH"
  echo "Triple: $TRIPLE"
  echo "Interfaces: ${#ALL_FILES[@]}"
  exit 0
fi

if [[ $LIST_MODULES -eq 1 ]]; then
  for f in "${ALL_FILES[@]}"; do
    mod=$(module_name_from_path "$f")
    rel="${f#"$SDK_PATH"/}"
    printf '%-36s %s\n' "$mod" "$rel"
  done
  exit 0
fi

if [[ -z "$QUERY" && -z "$AVAIL_VERSION" ]]; then
  echo "Error: provide a <query> or -a <version> (use --help for usage)" >&2
  exit 2
fi

# Filter files by --module / --exact-module
SELECTED_FILES=()
if [[ -n "$EXACT_MODULE" ]]; then
  target_lc=$(printf '%s' "$EXACT_MODULE" | tr '[:upper:]' '[:lower:]')
  for f in "${ALL_FILES[@]}"; do
    mod=$(module_name_from_path "$f")
    mod_lc=$(printf '%s' "$mod" | tr '[:upper:]' '[:lower:]')
    if [[ "$mod_lc" == "$target_lc" ]]; then
      SELECTED_FILES+=("$f")
    fi
  done
elif [[ -n "$MODULE_FILTER" ]]; then
  IFS=',' read -r -a MOD_LIST <<< "$MODULE_FILTER"
  for f in "${ALL_FILES[@]}"; do
    mod=$(module_name_from_path "$f")
    mod_lc=$(printf '%s' "$mod" | tr '[:upper:]' '[:lower:]')
    for want in "${MOD_LIST[@]}"; do
      want_lc=$(printf '%s' "$want" | tr '[:upper:]' '[:lower:]')
      if [[ "$mod_lc" == "$want_lc" || "$mod_lc" == "${want_lc}core" || "$mod_lc" == "_${want_lc}_swiftui" || "$mod_lc" == "_${want_lc}_uikit" || "$mod_lc" == "_${want_lc}_coredata" ]]; then
        SELECTED_FILES+=("$f")
        break
      fi
    done
  done
else
  SELECTED_FILES=("${ALL_FILES[@]}")
fi

if [[ ${#SELECTED_FILES[@]} -eq 0 ]]; then
  echo "Error: no .swiftinterface modules matched filter '${EXACT_MODULE:-$MODULE_FILTER}' (use --list-modules)" >&2
  exit 2
fi

# Escape dots in version patterns unless user supplied a regex alternation like 26|27
build_avail_regex() {
  local raw="$1"
  local escaped
  escaped=$(printf '%s' "$raw" | sed 's/\./\\./g')
  printf '@available\\([^)]*(iOS|anyAppleOS)([[:space:]]+|,[[:space:]]*introduced:[[:space:]]*)(%s)([.,)]|$)' "$escaped"
}

format_output() {
  if [[ $FULL_PATH -eq 1 ]]; then
    cat
  else
    awk -v sdk="$SDK_PATH/" '
      {
        line = $0
        if (line == "--") {
          print "--"
          next
        }
        if (index(line, sdk) == 1) {
          rest = substr(line, length(sdk) + 1)
          # Extract module name from *.swiftmodule/
          if (match(rest, /[^\/]+\.swiftmodule\//)) {
            mod = substr(rest, RSTART, RLENGTH - 13)
            # Strip up to .swiftinterface separator (: or -)
            if (match(rest, /\.swiftinterface[:-]/)) {
              sep = substr(rest, RSTART + RLENGTH - 1, 1)
              tail = substr(rest, RSTART + RLENGTH)
              print mod sep tail
              next
            }
          }
        }
        print line
      }
    '
  fi
}

GREP_COMMON=(-nH)
[[ $IGNORE_CASE -eq 1 ]] && GREP_COMMON+=(-i)

if [[ -n "$AVAIL_VERSION" && -z "$QUERY" ]]; then
  CTX="${CONTEXT_LINES:-1}"
  AVAIL_RE=$(build_avail_regex "$AVAIL_VERSION")
  set +e
  grep -E "${GREP_COMMON[@]}" -A "$CTX" -e "$AVAIL_RE" "${SELECTED_FILES[@]}" | format_output
  status=${PIPESTATUS[0]}
  set -e
  exit "$status"
elif [[ -n "$AVAIL_VERSION" && -n "$QUERY" ]]; then
  # Find declarations matching QUERY and filter to those with matching @available within preceding 8 lines.
  CTX="${CONTEXT_LINES:-3}"
  AVAIL_RE=$(build_avail_regex "$AVAIL_VERSION")
  GREP_MODE=(-F)
  [[ $USE_REGEX -eq 1 ]] && GREP_MODE=(-E)
  MATCHED=0
  for f in "${SELECTED_FILES[@]}"; do
    mod=$(module_name_from_path "$f")
    label="$mod"
    [[ $FULL_PATH -eq 1 ]] && label="$f"
    # Use grep to get candidate line numbers quickly, then inspect preceding availability lines.
    set +e
    lines=$(grep "${GREP_MODE[@]}" -n $([[ $IGNORE_CASE -eq 1 ]] && echo "-i") -e "$QUERY" "$f" | cut -d: -f1)
    gstatus=${PIPESTATUS[0]}
    set -e
    [[ $gstatus -ne 0 || -z "$lines" ]] && continue
    AVAIL_RE="$AVAIL_RE" LINE_LIST="$lines" awk -v ctx="$CTX" -v label="$label" '
      BEGIN {
        avail_re = ENVIRON["AVAIL_RE"]
        n = split(ENVIRON["LINE_LIST"], arr, "\n")
        for (i = 1; i <= n; i++) if (arr[i] != "") hits[arr[i] + 0] = 1
      }
      { buf[NR] = $0 }
      END {
        found = 0
        for (i = 1; i <= n; i++) {
          ln = arr[i] + 0
          if (ln == 0) continue
          start_scan = (ln - 8 > 1) ? ln - 8 : 1
          ok = 0
          for (j = start_scan; j <= ln; j++) {
            if (buf[j] ~ avail_re) { ok = 1; break }
          }
          if (ok) {
            if (found) print "--"
            found = 1
            s = (ln - ctx > 1) ? ln - ctx : 1
            e = (ln + ctx < NR) ? ln + ctx : NR
            for (k = s; k <= e; k++) {
              sep = (k == ln) ? ":" : "-"
              printf "%s%s%d%s%s\n", label, sep, k, sep, buf[k]
            }
          }
        }
        if (!found) exit 1
      }
    ' "$f" && MATCHED=1 || true
  done
  if [[ $MATCHED -eq 1 ]]; then
    exit 0
  else
    exit 1
  fi
else
  CTX="${CONTEXT_LINES:-2}"
  GREP_MODE=(-F)
  [[ $USE_REGEX -eq 1 ]] && GREP_MODE=(-E)
  set +e
  grep "${GREP_MODE[@]}" "${GREP_COMMON[@]}" -C "$CTX" -e "$QUERY" "${SELECTED_FILES[@]}" | format_output
  status=${PIPESTATUS[0]}
  set -e
  exit "$status"
fi
