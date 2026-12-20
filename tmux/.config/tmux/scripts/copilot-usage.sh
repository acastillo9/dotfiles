#!/usr/bin/env bash
#
# copilot-usage.sh — fetch https://github.com/settings/copilot/features and
# extract the current monthly Copilot quota usage (used / total + percentage).
#
# The GitHub session cookie is NOT hardcoded. It is read from, in order:
#   1. $COPILOT_COOKIE
#   2. the file given with --cookie-file
#   3. $COPILOT_COOKIE_FILE
#   4. ~/.config/copilot-usage/cookie   (default)
#
# The cookie file must contain the raw Cookie header value, e.g.
#   user_session=...; __Host-user_session_same_site=...; dotcom_user=...; _gh_sess=...
#
# Usage:
#   ./copilot-usage.sh                 # human readable
#   ./copilot-usage.sh -o json         # JSON
#   ./copilot-usage.sh -o percent      # just the number, e.g. 61.87
#   ./copilot-usage.sh -o bar          # percent + progress bar
#   ./copilot-usage.sh -o tmux         # styled one-liner for the tmux status bar
#   ./copilot-usage.sh --cache 300     # serve a cached result for up to 5 min
#   ./copilot-usage.sh --refresh       # ignore the cache and re-fetch
#   ./copilot-usage.sh --save-html /tmp/page.html   # dump raw HTML for debugging

set -uo pipefail

URL="https://github.com/settings/copilot/features"
DEFAULT_COOKIE_FILE="${HOME}/.config/copilot-usage/cookie"
FORMAT="text"
SAVE_HTML=""
COOKIE_FILE="${COPILOT_COOKIE_FILE:-$DEFAULT_COOKIE_FILE}"
HTML_FILE=""

CACHE_TTL=0
CACHE_FILE=""
REFRESH=0
BAR_WIDTH=""
WARN=60
CRIT=85
LOCK_STALE=90

die() { printf '%s: %s\n' "${0##*/}" "$*" >&2; exit 1; }

need_arg() { [ "$#" -ge 2 ] || die "option $1 requires an argument"; }

usage() {
  sed -n '2,25p' "$0" | sed 's/^#\{1,2\} \{0,1\}//'
  exit 0
}

while [ $# -gt 0 ]; do
  case "$1" in
    -o|--output)      need_arg "$@"; FORMAT="$2"; shift 2 ;;
    --cookie-file)    need_arg "$@"; COOKIE_FILE="$2"; shift 2 ;;
    --save-html)      need_arg "$@"; SAVE_HTML="$2"; shift 2 ;;
    --html)           need_arg "$@"; HTML_FILE="$2"; shift 2 ;;   # parse a local file, skip fetch
    -u|--url)         need_arg "$@"; URL="$2"; shift 2 ;;
    --cache)          need_arg "$@"; CACHE_TTL="$2"; shift 2 ;;
    --cache-file)     need_arg "$@"; CACHE_FILE="$2"; shift 2 ;;
    --refresh)        REFRESH=1; shift ;;
    --bar-width)      need_arg "$@"; BAR_WIDTH="$2"; shift 2 ;;
    --warn)           need_arg "$@"; WARN="$2"; shift 2 ;;
    --crit)           need_arg "$@"; CRIT="$2"; shift 2 ;;
    -h|--help)        usage ;;
    *)                die "unknown option: $1 (try --help)" ;;
  esac
done

case "$FORMAT" in
  text|json|percent|bar|tmux|raw) ;;
  *) die "invalid --output '$FORMAT' (text|json|percent|bar|tmux|raw)" ;;
esac

case "$CACHE_TTL" in
  ''|*[!0-9]*) die "--cache expects a whole number of seconds" ;;
esac

[ -n "$CACHE_FILE" ] || CACHE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/copilot-usage/usage.tsv"
CACHE_DIR="$(dirname "$CACHE_FILE")"
LOCK_DIR="${CACHE_DIR}/.lock"

if [ -z "$BAR_WIDTH" ]; then
  if [ "$FORMAT" = "tmux" ]; then BAR_WIDTH=10; else BAR_WIDTH=30; fi
fi

# --save-html and raw output always need a live document, never the cache.
if [ -n "$SAVE_HTML" ] || [ "$FORMAT" = "raw" ]; then CACHE_TTL=0; fi

command -v curl >/dev/null 2>&1 || die "curl not found"
command -v perl >/dev/null 2>&1 || die "perl not found"

# ---------------------------------------------------------------- fetch -----
fetch_html() {
  if [ -n "$HTML_FILE" ]; then
    [ -r "$HTML_FILE" ] || die "cannot read $HTML_FILE"
    cat "$HTML_FILE"
    return 0
  fi

  local cookie escaped_cookie tmp http_code
  cookie="${COPILOT_COOKIE:-}"
  if [ -z "$cookie" ]; then
    [ -r "$COOKIE_FILE" ] || die "no cookie: set \$COPILOT_COOKIE or create $COOKIE_FILE"
    cookie="$(tr -d '\r\n' < "$COOKIE_FILE")"
  fi
  [ -n "$cookie" ] || die "cookie is empty"

  tmp="$(mktemp -t copilot-usage.XXXXXX)" || die "mktemp failed"
  trap 'rm -f "$tmp"' EXIT INT TERM

  # Pass the session cookie via stdin (-K -) so it is never exposed in `ps`.
  escaped_cookie="${cookie//\\/\\\\}"
  escaped_cookie="${escaped_cookie//\"/\\\"}"

  http_code="$(printf 'header = "Cookie: %s"\n' "$escaped_cookie" | \
    curl -sS --compressed --max-time 30 \
      -K - \
      -o "$tmp" -w '%{http_code}' \
      --url "$URL" \
      -H 'accept: text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8' \
      -H 'accept-language: en-US,en;q=0.9' \
      -H 'cache-control: no-cache' \
      -H 'pragma: no-cache' \
      -H 'sec-ch-ua: "Chromium";v="152", "Not?A_Brand";v="24", "Google Chrome";v="152"' \
      -H 'sec-ch-ua-mobile: ?0' \
      -H 'sec-ch-ua-platform: "macOS"' \
      -H 'sec-fetch-dest: document' \
      -H 'sec-fetch-mode: navigate' \
      -H 'sec-fetch-site: same-origin' \
      -H 'sec-fetch-user: ?1' \
      -H 'upgrade-insecure-requests: 1' \
      -H 'user-agent: Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/152.0.0.0 Safari/537.36')" \
    || die "curl request failed"

  if [ "$http_code" != "200" ]; then
    die "HTTP $http_code from $URL (session cookie expired?)"
  fi

  cat "$tmp"
}

# ---------------------------------------------------------------- parse -----
# Emits: used<TAB>total<TAB>unit<TAB>percent<TAB>resets
parse_html() {
  printf '%s' "$1" | perl -0777 -ne '
    my ($used, $total, $unit, $pct) = ("", "", "", "");

    # "92,802 / 150,000 AI credits" followed (within the same widget) by
    # <span style="width: 61.86%;" ... class="Progress-item ...">
    if (m{([\d,]+(?:\.\d+)?)\s*/\s*([\d,]+(?:\.\d+)?)\s+(AI\s+credits|premium\s+requests)(.{0,3000}?)width:\s*([\d.]+)%}si) {
      ($used, $total, $unit, $pct) = ($1, $2, $3, $5);
    } elsif (m{([\d,]+(?:\.\d+)?)\s*/\s*([\d,]+(?:\.\d+)?)\s+(AI\s+credits|premium\s+requests)}si) {
      ($used, $total, $unit) = ($1, $2, $3);
    }
    exit 1 unless $total ne "";

    (my $u = $used)  =~ s/,//g;
    (my $t = $total) =~ s/,//g;
    $pct = ($t + 0) > 0 ? ($u / $t) * 100 : 0 if $pct eq "";

    my $resets = "";
    $resets = $1 if m{[Rr]esets?\s+(?:on\s+)?([A-Z][a-z]{2,8}\s+\d{1,2},?\s*\d{0,4})}s;

    $unit =~ s/\s+/ /g;
    print join("\t", $u, $t, $unit, sprintf("%.2f", $pct), $resets), "\n";
  '
}

fetch_and_parse() {
  local html parsed
  html="$(fetch_html)" || return 1

  if [ -n "$SAVE_HTML" ]; then printf '%s' "$html" > "$SAVE_HTML"; fi

  case "$html" in
    *"Sign in to GitHub"*) die "got the login page — session cookie is invalid/expired" ;;
  esac

  parsed="$(parse_html "$html")"
  [ -n "$parsed" ] || die "could not find a usage widget in the page (layout changed? try --save-html)"
  printf '%s\n' "$parsed"
}

# ---------------------------------------------------------------- cache -----
file_mtime() { stat -f %m "$1" 2>/dev/null || stat -c %Y "$1" 2>/dev/null; }

cache_is_fresh() {
  local mtime now
  [ -s "$CACHE_FILE" ] || return 1
  mtime="$(file_mtime "$CACHE_FILE")"
  [ -n "$mtime" ] || return 1
  now="$(date +%s)"
  [ "$((now - mtime))" -lt "$CACHE_TTL" ]
}

cache_write() {
  local tmp="${CACHE_FILE}.$$"
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 1
  printf '%s\n' "$1" > "$tmp" 2>/dev/null || return 1
  mv -f "$tmp" "$CACHE_FILE" 2>/dev/null || { rm -f "$tmp"; return 1; }
}

lock_acquire() {
  local mtime now
  mkdir -p "$CACHE_DIR" 2>/dev/null || return 1
  mkdir "$LOCK_DIR" 2>/dev/null && return 0
  # Reap a lock left behind by a process that died mid-fetch.
  mtime="$(file_mtime "$LOCK_DIR")"
  if [ -n "$mtime" ]; then
    now="$(date +%s)"
    if [ "$((now - mtime))" -ge "$LOCK_STALE" ]; then
      rmdir "$LOCK_DIR" 2>/dev/null
      mkdir "$LOCK_DIR" 2>/dev/null && return 0
    fi
  fi
  return 1
}

# get_data emits a leading "stale" flag followed by the 5 parsed fields, so the
# caller can tell whether the numbers came from a failed refresh. It runs inside
# a command substitution, so state must travel out via stdout, not a variable.
#
# The flag goes first on purpose: TAB counts as IFS whitespace, so `read`
# collapses runs of tabs and drops trailing ones. A trailing flag would be
# swallowed whenever `resets` is empty.
get_data() {
  local parsed err_tmp

  # Local HTML, or caching switched off: original behaviour.
  # --refresh still populates the cache even without --cache, otherwise a forced
  # refresh would fetch and then throw the result away, leaving the status bar
  # on its old value until the TTL lapsed on its own.
  if [ -n "$HTML_FILE" ] || { [ "$CACHE_TTL" -eq 0 ] && [ "$REFRESH" -eq 0 ]; }; then
    parsed="$(fetch_and_parse)" || return 1
    printf '0\t%s\n' "$parsed"
    return 0
  fi

  if [ "$REFRESH" -eq 0 ] && cache_is_fresh; then
    printf '0\t%s\n' "$(cat "$CACHE_FILE")"
    return 0
  fi

  if lock_acquire; then
    err_tmp="$(mktemp -t copilot-usage-err.XXXXXX)" || err_tmp=""
    trap 'rmdir "$LOCK_DIR" 2>/dev/null || true; [ -n "$err_tmp" ] && rm -f "$err_tmp"' EXIT INT TERM

    if parsed="$(fetch_and_parse 2>"${err_tmp:-/dev/null}")" && [ -n "$parsed" ]; then
      cache_write "$parsed"
      printf '0\t%s\n' "$parsed"
      return 0
    fi
    # Refresh failed: fall back to whatever we last knew.
    if [ -s "$CACHE_FILE" ]; then
      printf '1\t%s\n' "$(cat "$CACHE_FILE")"
      return 0
    fi
    # Nothing cached at all — replay the captured error without re-fetching.
    [ -n "$err_tmp" ] && [ -s "$err_tmp" ] && cat "$err_tmp" >&2
    return 1
  fi

  # Another process holds the lock and is fetching right now.
  if [ -s "$CACHE_FILE" ]; then
    printf '1\t%s\n' "$(cat "$CACHE_FILE")"
    return 0
  fi
  return 1
}

# --------------------------------------------------------------- colors -----
# Read the live catppuccin palette from tmux; fall back to mocha literals.
thm() {
  local v=""
  if command -v tmux >/dev/null 2>&1; then
    v="$(tmux show -gqv "$1" 2>/dev/null)"
  fi
  [ -n "$v" ] || v="$2"
  printf '%s' "$v"
}

# --------------------------------------------------------------- output -----
fmt_num() {
  LC_NUMERIC=C perl -e '
    my $n = shift;
    my ($int, $frac) = split(/\./, $n, 2);
    $int =~ s/(?<=\d)(?=(\d{3})+\z)/,/g;
    print defined($frac) ? "$int.$frac" : $int;
  ' "$1"
}

calc_remaining() {
  LC_NUMERIC=C perl -e '
    my $r = $ARGV[0] - $ARGV[1];
    $r = 0 if $r < 0;
    if ($ARGV[0] =~ /\./ || $ARGV[1] =~ /\./) {
      my $s = sprintf("%.2f", $r);
      $s =~ s/\.?0+$//;
      print $s;
    } else {
      printf "%.0f", $r;
    }
  ' "$1" "$2"
}

json_escape() {
  perl -e '
    my $s = shift;
    $s =~ s/\\/\\\\/g;
    $s =~ s/"/\\"/g;
    $s =~ s/\n/\\n/g;
    $s =~ s/\r/\\r/g;
    $s =~ s/\t/\\t/g;
    print $s;
  ' "$1"
}

# 999 -> 999 | 9500 -> 9.5k | 92988 -> 93k | 150000 -> 150k
fmt_compact() {
  LC_NUMERIC=C perl -e '
    my $n = shift;
    if    ($n < 1000)  { printf "%d",   $n }
    elsif ($n < 10000) { printf "%.1fk", $n/1000 }
    else               { printf "%.0fk", $n/1000 }
  ' "$1"
}

repeat_char() {
  local n="$1" c="$2" out="" i=0
  while [ "$i" -lt "$n" ]; do out="${out}${c}"; i=$((i+1)); done
  printf '%s' "$out"
}

filled_cells() {
  local pct="$1" width="$2" n
  n="$(LC_NUMERIC=C perl -e 'printf "%.0f", $ARGV[0] * $ARGV[1] / 100' "$pct" "$width")"
  [ "$n" -gt "$width" ] && n="$width"
  [ "$n" -lt 0 ] && n=0
  printf '%s' "$n"
}

# -------------------------------------------------------------- dispatch ----
# raw dumps the page and stops; it never touches the cache or the parser.
if [ "$FORMAT" = "raw" ]; then
  fetch_html
  exit 0
fi

if [ "$FORMAT" = "tmux" ]; then
  PARSED="$(get_data 2>/dev/null)"
  if [ -z "$PARSED" ]; then
    printf '#[fg=%s]n/a\n' "$(thm @thm_red '#f38ba8')"
    exit 0
  fi
else
  PARSED="$(get_data)" || exit 1
  [ -n "$PARSED" ] || die "no usage data available"
fi

IFS=$'\t' read -r STALE USED TOTAL UNIT PCT RESETS <<< "$PARSED"
: "${RESETS:=}"
REMAINING="$(calc_remaining "$TOTAL" "$USED")"

case "$FORMAT" in
  percent)
    printf '%s\n' "$PCT"
    ;;
  json)
    printf '{"used":%s,"total":%s,"remaining":%s,"unit":"%s","percent":%s,"resets":"%s","stale":%s}\n' \
      "$USED" "$TOTAL" "$REMAINING" "$(json_escape "$UNIT")" "$PCT" "$(json_escape "$RESETS")" \
      "$([ "$STALE" = "1" ] && printf 'true' || printf 'false')"
    ;;
  bar)
    FILLED="$(filled_cells "$PCT" "$BAR_WIDTH")"
    BAR="$(repeat_char "$FILLED" '#')$(repeat_char "$((BAR_WIDTH - FILLED))" '-')"
    printf '[%s] %s%%  (%s / %s %s)\n' "$BAR" "$PCT" "$(fmt_num "$USED")" "$(fmt_num "$TOTAL")" "$UNIT"
    ;;
  tmux)
    # Colour by how much of the quota is gone: green -> yellow -> red.
    PCT_R="$(LC_NUMERIC=C printf '%.0f' "$PCT")"
    if   [ "$PCT_R" -ge "$CRIT" ]; then LVL="$(thm @thm_red    '#f38ba8')"
    elif [ "$PCT_R" -ge "$WARN" ]; then LVL="$(thm @thm_yellow '#f9e2af')"
    else                                LVL="$(thm @thm_green  '#a6e3a1')"
    fi

    FILLED="$(filled_cells "$PCT" "$BAR_WIDTH")"
    OUT="#[fg=${LVL}]$(repeat_char "$FILLED" '█')"
    OUT="${OUT}#[fg=$(thm @thm_surface_2 '#585b70')]$(repeat_char "$((BAR_WIDTH - FILLED))" '░')"
    OUT="${OUT}#[fg=$(thm @thm_fg '#cdd6f4')] ${PCT_R}% $(fmt_compact "$USED")/$(fmt_compact "$TOTAL")"
    [ "$STALE" = "1" ] && OUT="${OUT}#[fg=$(thm @thm_overlay_1 '#7f849c')]!"
    printf '%s\n' "$OUT"
    ;;
  text)
    printf 'Copilot %s this month\n' "$UNIT"
    printf '  used:      %s\n' "$(fmt_num "$USED")"
    printf '  total:     %s\n' "$(fmt_num "$TOTAL")"
    printf '  remaining: %s\n' "$(fmt_num "$REMAINING")"
    printf '  percent:   %s%%\n' "$PCT"
    if [ -n "$RESETS" ]; then printf '  resets:    %s\n' "$RESETS"; fi
    if [ "$STALE" = "1" ]; then printf '  (stale cache — refresh failed)\n'; fi
    ;;
esac

exit 0
