#!/usr/bin/env bash
# Phase 6.1.2 — READ-ONLY live audit: classify VPS resources as Shanilo, Carpet, shared, or unknown.
#
# Usage:
#   sudo bash scripts/vps/shanilo-audit.sh [--shanilo-user NAME] [--carpet-user NAME] [--no-du] [--print-report-path]
#
# This script does not change services, containers, databases, firewall, sysctl, THP, or application data.
# It creates one report file and one short-lived private temporary file. It may create the report directory.
# It never prints environment variables, process arguments, .env contents, cron/nginx contents, or Docker Config.Env.
# It does not connect to MongoDB. MongoDB classification uses only the host config, process table, and sockets.
#
# Ownership policy:
#   SHANILO_CONFIRMED = direct, explicit ownership evidence for Shanilo.
#   CARPET            = direct evidence for Carpet (never a container name prefix by itself).
#   SHARED            = system/package infrastructure used by multiple workloads.
#   UNKNOWN           = evidence is insufficient or conflicting; leave untouched.
#
# Docker evidence policy:
#   A container is CARPET only with at least TWO independent signals among:
#     (1) image repository ghcr.io/mohamadpersboy/*
#     (2) Compose project label storefront or storefront-mongo AND Compose working_dir /opt/storefront
#     (3) a bind mount whose source is /opt/storefront or below it
#   Only bind mounts count as mount evidence (named volumes do not). Paths containing '..' never count.
#   A container is SHANILO_CONFIRMED only with an explicit bind mount under the Shanilo home
#   OR Compose working_dir under the Shanilo home together with a Compose project label.
#   Carpet and Shanilo evidence on the same container is a conflict: the container stays UNKNOWN.
#   Names alone are never evidence. Config.Env, Config.Cmd and Config.Entrypoint are never inspected;
#   only two named Compose labels and the bind-mount sources are requested from `docker inspect`.
#   Consequence: an official-image MongoDB container with only a named volume is UNKNOWN.
#   TEST MODE (never for the VPS): AUDIT_ROOTFS=<absolute fixture dir> redirects every file lookup
#   (/etc, /home, /opt, /var, /proc, /srv) into that directory. It must be an existing absolute directory
#   (not /) that holds the marker file .audit-test-rootfs plus etc home opt proc var; otherwise the script
#   refuses (exit 2) and never falls back to the real host. The report states TEST MODE in its first line.
#   Live commands (docker, systemctl, ps, ss, dpkg, ...) are not redirected: tests control them with PATH shims.
#
# Report: /root/vps-audit/shanilo-audit-<UTC>.txt (non-root: ~/.local/state/vps-audit)
# AUDIT_DIR and AUDIT_OUT may override the destination. Existing reports are never overwritten.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SU="shanilo"; CU="carpetadmin"; DO_DU=1; PRINT_PATH=0
while (($#)); do
  case "$1" in
    --shanilo-user) (($# >= 2)) || { echo "missing value for --shanilo-user" >&2; exit 1; }; SU="$2"; shift ;;
    --carpet-user) (($# >= 2)) || { echo "missing value for --carpet-user" >&2; exit 1; }; CU="$2"; shift ;;
    --no-du) DO_DU=0 ;;
    --print-report-path) PRINT_PATH=1 ;;
    -h|--help) sed -n '2,/^set -uo/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
  shift
done
[[ "$SU" =~ ^[a-z_][a-z0-9_-]{0,31}$ && "$CU" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || {
  echo "invalid user name" >&2; exit 1;
}

die() { echo "REFUSED: $*" >&2; exit 2; }
R=""
if [[ -n "${AUDIT_ROOTFS+x}" ]]; then
  R="$AUDIT_ROOTFS"
  [[ -n "$R" && "$R" == /* && "$R" != / && "$R" != *"/../"* && "$R" != */.. && "$R" != */ ]] || die "AUDIT_ROOTFS must be an absolute directory path (not /, no trailing slash)"
  [[ -d "$R" && ! -L "$R" ]] || die "AUDIT_ROOTFS is not a real directory"
  [[ "$(cat "$R/.audit-test-rootfs" 2>/dev/null)" == shanilo-audit-test-fixture ]] || die "AUDIT_ROOTFS lacks the test fixture marker"
  for sub in etc home opt proc var; do [[ -d "$R/$sub" ]] || die "AUDIT_ROOTFS is incomplete (missing $sub)"; done
fi
is_under() {
  [[ -n "$1" && -n "$2" && "$2" != / && "$1" != *"/../"* && "$1" != */.. ]] || return 1
  [[ "$1" == "$2" || "$1" == "$2/"* ]]
}

if [[ "$(id -u)" == 0 ]]; then
  BASE="${AUDIT_DIR:-/root/vps-audit}"
else
  BASE="${AUDIT_DIR:-${XDG_STATE_HOME:-${HOME:-/nonexistent}/.local/state}/vps-audit}"
fi
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
if [[ -n "${AUDIT_OUT:-}" ]]; then
  [[ "$AUDIT_OUT" == /* ]] || die "AUDIT_OUT must be absolute"
  [[ ! -e "$AUDIT_OUT" && ! -L "$AUDIT_OUT" ]] || die "report already exists"
  OD="$(dirname "$AUDIT_OUT")"
  [[ -d "$OD" ]] || die "report directory must already exist for AUDIT_OUT"
  OUT="$OD/$(basename "$AUDIT_OUT")"
else
  [[ "$BASE" == /* ]] || die "AUDIT_DIR must be absolute"
  is_under "$BASE" "$HERE" && die "report directory is inside the repository"
  if [[ ! -d "$BASE" ]]; then
    [[ "$PRINT_PATH" == 1 ]] && { echo "$BASE/shanilo-audit-$STAMP.txt"; exit 0; }
    (umask 077; mkdir -p "$BASE") || die "cannot create report directory"
    chmod 700 "$BASE" || die "cannot secure report directory"
  fi
  OUT="$BASE/shanilo-audit-$STAMP.txt"
fi
[[ "$PRINT_PATH" == 1 ]] && { echo "$OUT"; exit 0; }
[[ ! -e "$OUT" && ! -L "$OUT" ]] || die "report already exists"
OD="$(dirname "$OUT")"
[[ -d "$OD" ]] || die "report directory missing"
[[ ! -L "$OD" ]] || die "report directory is a symlink"
OD_REAL="$(realpath -e "$OD" 2>/dev/null)" || die "cannot resolve report directory"
MODE="$(stat -c %a "$OD_REAL" 2>/dev/null)" || die "cannot stat report directory"
(( (8#$MODE & 8#022) == 0 )) || die "report directory is group/world writable"
OWNER="$(stat -c %u "$OD_REAL" 2>/dev/null)" || die "cannot read report directory owner"
[[ "$OWNER" == 0 || "$OWNER" == "$(id -u)" ]] || die "report directory not owned by root/current user"
git -C "$OD_REAL" rev-parse --is-inside-work-tree >/dev/null 2>&1 && die "report directory is inside a git repository"
is_under "$OD_REAL" "$HERE" && die "report directory is inside the repository"
(umask 077; set -C; : > "$OUT") 2>/dev/null || die "cannot create report"
chmod 600 "$OUT" || die "cannot secure report"

redact() {
  sed -E \
    -e 's#([A-Za-z][A-Za-z0-9+.-]*://)[^/@[:space:]]+@#\1***@#g' \
    -e 's#((--?)?(access[_-]?token|auth[_-]?token|token|api[_-]?key|apikey|secret|password|passwd|pwd|passphrase)[=: ]+)[^[:space:],;]+#\1***#Ig' \
    -e 's#(Bearer|Basic)[[:space:]]+[A-Za-z0-9._~+/=-]{8,}#\1 ***#Ig'
}
exec > >(redact | tee -a "$OUT") 2>&1
TEE_PID=$!
[[ -n "$R" ]] && echo "TEST MODE: file lookups are redirected into a fixture directory; this is NOT an audit of a real host."

section() { echo; echo "================ $* ================"; }
have() { command -v "$1" >/dev/null 2>&1; }
T() { timeout "${RUN_TIMEOUT:-25}" "$@" 2>/dev/null; }
safe() {
  if [[ "$1" =~ ^[A-Za-z0-9_./,:@+=-]{1,160}$ ]]; then printf '%s' "$1"; else printf '<not-printed>'; fi
}
mib() { awk -v n="${1:-0}" 'BEGIN { printf "%.1f MiB", n/1024 }'; }
dirsize() {
  [[ "$DO_DU" == 1 ]] || { echo skipped; return; }
  local n
  n="$(timeout 90 du -skx "$1" 2>/dev/null | awk 'NR==1 {print $1}')"
  [[ -n "$n" ]] && mib "$n" || echo n/a
}
pkg_of() {
  local p="$1" q r
  [[ -n "$p" ]] || return 1
  for q in "$p" "$([[ -z "$R" ]] && realpath -e "$p" 2>/dev/null)"; do
    [[ -n "$q" ]] || continue
    r="$(T dpkg -S "$q" 2>/dev/null | head -1 | cut -d: -f1)"
    [[ -n "$r" ]] && { echo "$r"; return 0; }
  done
  return 1
}
owner_of() { stat -c %U "$1" 2>/dev/null || echo unknown; }

declare -a L_S=() L_C=() L_H=() L_U=()
item() {
  local cls="$1" label evidence
  label="$(safe "$2")"; evidence="${3:-}"
  printf '  [%-17s] %s%s\n' "$cls" "$label" "${evidence:+ — $evidence}"
  case "$cls" in
    SHANILO_CONFIRMED) L_S+=("$label") ;;
    CARPET) L_C+=("$label") ;;
    SHARED) L_H+=("$label") ;;
    *) L_U+=("$label") ;;
  esac
}

SUID="$(id -u "$SU" 2>/dev/null || true)"
SHOME="$(getent passwd "$SU" 2>/dev/null | cut -d: -f6)"
SHOME="${SHOME:-/home/$SU}"
[[ "$SHOME" == / ]] && SHOME="/home/$SU"
CU_UID="$(id -u "$CU" 2>/dev/null || true)"
MONGOCONF="$R/etc/mongod.conf"
conf_val() {
  awk -v k="$1" '$1==k":" { $1=""; sub(/^ +/,""); gsub(/["\047]/,""); sub(/ +#.*/,""); print; exit }' "$MONGOCONF" 2>/dev/null
}
MONGO_RS="$(conf_val replSetName)"
MONGO_DBPATH="$(conf_val dbPath)"
mongo_class() {
  if [[ "$MONGO_RS" == shaniloTestRS && "$MONGO_DBPATH" == /var/lib/mongodb ]]; then
    CLS=SHANILO_CONFIRMED; EV="mongod.conf matches Shanilo replica set and dbPath"
  else
    CLS=UNKNOWN; EV="host mongod config does not prove Shanilo ownership"
  fi
}

# Docker metadata. Do not inspect Config, Env, command, or entrypoint.
declare -A CNAME=() CCLASS=() CEVIDENCE=()
DOCKER_OK=0
if have docker && T docker info >/dev/null; then
  DOCKER_OK=1
  while read -r cid name; do
    [[ -n "$cid" ]] && CNAME["${cid:0:12}"]="$name"
  done < <(T docker ps -a --no-trunc --format '{{.ID}} {{.Names}}')
  while IFS='|' read -r cid name image state; do
    [[ -n "$cid" ]] || continue
    inspect="$(T docker inspect --format '{{index .Config.Labels "com.docker.compose.project"}}|{{index .Config.Labels "com.docker.compose.project.working_dir"}}{{"\n"}}{{range .Mounts}}{{if eq .Type "bind"}}{{.Source}}{{"\n"}}{{end}}{{end}}' "$cid")"
    head_line="${inspect%%$'\n'*}"
    project="${head_line%%|*}"; workdir="${head_line#*|}"
    mounts=""; [[ "$inspect" == *$'\n'* ]] && mounts="${inspect#*$'\n'}"
    image_signal=0; compose_signal=0; mount_signal=0; shanilo_signal=0
    [[ "$image" == ghcr.io/mohamadpersboy/* ]] && image_signal=1
    [[ "$project" == storefront || "$project" == storefront-mongo ]] && is_under "$workdir" /opt/storefront && compose_signal=1
    [[ -n "$project" ]] && is_under "$workdir" "$SHOME" && shanilo_signal=1
    while IFS= read -r m; do
      [[ -n "$m" ]] || continue
      is_under "$m" /opt/storefront && mount_signal=1
      is_under "$m" "$SHOME" && shanilo_signal=1
    done <<<"$mounts"
    k="${cid:0:12}"
    if (( image_signal + compose_signal + mount_signal >= 2 )) && (( shanilo_signal == 1 )); then
      CCLASS["$k"]=UNKNOWN
      CEVIDENCE["$k"]="conflicting Carpet and Shanilo evidence"
    elif (( image_signal + compose_signal + mount_signal >= 2 )); then
      CCLASS["$k"]=CARPET
      CEVIDENCE["$k"]="independent image/Compose/mount evidence"
    elif (( shanilo_signal == 1 )); then
      CCLASS["$k"]=SHANILO_CONFIRMED
      CEVIDENCE["$k"]="explicit Shanilo home mount or Compose working_dir"
    else
      CCLASS["$k"]=UNKNOWN
      CEVIDENCE["$k"]="insufficient independent ownership evidence"
    fi
    item "${CCLASS[${cid:0:12}]}" "container:$name" "image=$(safe "$image"); ${CEVIDENCE[${cid:0:12}]} ($state)"
  done < <(T docker ps -a --format '{{.ID}}|{{.Names}}|{{.Image}}|{{.Status}}')
fi

# PID -> container name, using cgroup v1/v2 identifiers. Container classification is reused unchanged.
cont_id_of() {
  grep -oE 'docker[-/][0-9a-f]{12}' "$R/proc/$1/cgroup" 2>/dev/null | head -1 | grep -oE '[0-9a-f]{12}$'
}
cont_of() {
  local cid
  cid="$(cont_id_of "$1")"
  [[ -n "$cid" ]] && printf '%s' "${CNAME[$cid]:-container-$cid}"
}
proc_class() {
  local pid="$1" usr="$2" comm="$3" cn exe pk cid
  cn="$(cont_of "$pid")"; cid="$(cont_id_of "$pid")"
  if [[ -n "$cn" ]]; then
    CLS="${CCLASS[$cid]:-UNKNOWN}"; EV="inside container $cn; ${CEVIDENCE[$cid]:-container ownership unknown}"
  elif [[ "$usr" == "$SU" ]]; then CLS=SHANILO_CONFIRMED; EV="process owner is $SU"
  elif [[ "$comm" == mongod ]]; then mongo_class
  elif [[ -n "$CU_UID" && "$usr" == "$CU" ]]; then CLS=CARPET; EV="process owner is $CU"
  elif exe="$(readlink -f "$R/proc/$pid/exe" 2>/dev/null)" && exe="${exe#"$R"}" && pk="$(pkg_of "$exe")"; then CLS=SHARED; EV="binary belongs to package $pk"
  else CLS=UNKNOWN; EV="no ownership evidence"
  fi
}

echo "SHANILO VPS LIVE AUDIT (read-only) $(date -u +%FT%TZ) host=$(hostname)"
echo "shanilo-user=$SU carpet-user=$CU report=$OUT mode=$(stat -c %a "$OUT")"
[[ "$(id -u)" == 0 ]] || echo "NOTE: not root; process/socket/docker visibility may be incomplete."
[[ "$DOCKER_OK" == 1 ]] || echo "NOTE: Docker unavailable; Docker resources are not classified."

section "1. IDENTITY"
if [[ -n "$SUID" ]]; then
  echo "  Shanilo uid=$SUID home=$(safe "$SHOME") shell=$(safe "$(getent passwd "$SU" | cut -d: -f7)")"
  [[ -e "$R/var/lib/systemd/linger/$SU" ]] && echo "  linger: ON" || echo "  linger: off"
  ak="$R$SHOME/.ssh/authorized_keys"
  [[ -r "$ak" ]] && echo "  authorized_keys: $(grep -cvE '^[[:space:]]*(#|$)' "$ak") key(s), contents not printed" || echo "  authorized_keys: absent/unreadable"
else
  echo "  Shanilo user does not exist"
fi

section "2. SYSTEMD SERVICES"
mapfile -t UNITS < <({ T systemctl list-units --type=service --state=running --no-legend --plain | awk '{print $1}'; T systemctl list-unit-files --type=service --state=enabled --no-legend --plain | awk '{print $1}'; } | sort -u)
for u in "${UNITS[@]:-}"; do
  [[ -n "$u" ]] || continue
  show="$(T systemctl show "$u" -p User -p FragmentPath)"
  usr="$(sed -n 's/^User=//p' <<<"$show")"; frag="$(sed -n 's/^FragmentPath=//p' <<<"$show")"
  if [[ "$u" == mongod.service || "$u" == mongodb.service ]]; then mongo_class
  elif [[ -n "$SUID" && "$u" == "user@$SUID.service" ]]; then CLS=SHANILO_CONFIRMED; EV="user manager for Shanilo uid"
  elif [[ "$usr" == "$SU" ]]; then CLS=SHANILO_CONFIRMED; EV="systemd User=$SU"
  elif [[ -n "$frag" ]] && is_under "$frag" "$SHOME"; then CLS=SHANILO_CONFIRMED; EV="unit file under Shanilo home"
  elif [[ "$usr" == "$CU" ]]; then CLS=CARPET; EV="systemd User=$CU"
  elif pk="$(pkg_of "$frag")"; then CLS=SHARED; EV="unit file owned by package $pk"
  else CLS=UNKNOWN; EV="no ownership evidence"
  fi
  item "$CLS" "$u" "$EV; state=$(T systemctl is-active "$u")"
done
echo "  failed units: $(T systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\n' ' ')"

section "3. PROCESSES (no arguments or environment)"
echo "  -- aggregate by owner (RSS / %CPU):"
ps -eo user:20=,rss=,pcpu= 2>/dev/null | awk '{r[$1]+=$2;c[$1]+=$3;n[$1]++} END {for(u in r) printf "    %-20s %5d procs %9.1f MiB %5.1f %%CPU\n",u,n[u],r[u]/1024,c[u]}' | sort -k4 -nr
PSLIST="$(mktemp)" || die "cannot create private temporary file"
trap 'rm -f "$PSLIST"' EXIT
{ ps -eo pid=,user:20=,comm=,rss=,pcpu=,nlwp= --sort=-rss 2>/dev/null | head -25
  [[ -n "$SUID" ]] && ps -eo pid=,user:20=,comm=,rss=,pcpu=,nlwp= 2>/dev/null | awk -v u="$SU" '$2==u'
} | sort -u -k1,1n > "$PSLIST"
echo "  -- top 25 by RSS plus every process owned by $SU:"
while read -r pid usr comm rss cpu threads; do
  [[ -n "$pid" ]] || continue
  proc_class "$pid" "$usr" "$comm"
  item "$CLS" "pid=$pid:$(safe "$comm")" "owner=$(safe "$usr"); rss=$(mib "$rss"); cpu=${cpu}%; threads=$threads; $EV"
done < "$PSLIST"

section "4. CRON AND TIMERS (existence / yes-no only)"
for d in cron.d cron.hourly cron.daily cron.weekly cron.monthly; do
  for f in "$R/etc/$d"/*; do
    [[ -f "$f" ]] || continue
    b="$(basename "$f")"; lf="/etc/$d/$b"
    if [[ "$d" == cron.d ]] && grep -qE "(^|[^A-Za-z0-9_])$SU([^A-Za-z0-9_]|$)|$SHOME" "$f" 2>/dev/null; then
      item SHANILO_CONFIRMED "/etc/$d/$b" "references Shanilo user/home; content not printed"
    elif [[ "$d" == cron.d ]] && grep -q '/opt/storefront' "$f" 2>/dev/null; then
      item CARPET "/etc/$d/$b" "references /opt/storefront; content not printed"
    elif pk="$(pkg_of "$lf")"; then item SHARED "/etc/$d/$b" "package-owned: $pk"
    else item UNKNOWN "/etc/$d/$b" "no ownership evidence"
    fi
  done
done
for f in "$R"/var/spool/cron/crontabs/*; do
  [[ -f "$f" ]] || continue
  b="$(basename "$f")"; n="$(grep -cvE '^[[:space:]]*(#|$)' "$f" 2>/dev/null || true)"
  case "$b" in
    "$SU") item SHANILO_CONFIRMED "crontab:$b" "$n active line(s); content not printed" ;;
    "$CU") item CARPET "crontab:$b" "$n active line(s); content not printed" ;;
    *) item UNKNOWN "crontab:$b" "$n active line(s); content not printed" ;;
  esac
done
while read -r timer; do
  [[ -n "$timer" ]] || continue
  item UNKNOWN "timer:$timer" "timer unit listed; owning service requires separate evidence"
done < <(T systemctl list-timers --all --no-legend --plain | awk '{print $NF}' | sort -u)

docker_port_map() {
  [[ "$DOCKER_OK" == 1 ]] || return 0
  local port_re='([0-9]+)->([0-9]+)/tcp'
  while IFS='|' read -r cid name image state ports; do
    [[ -n "$cid" ]] || continue
    cls="${CCLASS[${cid:0:12}]:-UNKNOWN}"
    while [[ "$ports" =~ $port_re ]]; do
      echo "${BASH_REMATCH[1]}|$cls|$name"
      ports="${ports#*"${BASH_REMATCH[0]}"}"
    done
  done < <(T docker ps --format '{{.ID}}|{{.Names}}|{{.Image}}|{{.Status}}|{{.Ports}}')
}

section "5. LISTENING PORTS"
SPORTS=""
while read -r proto _ _ _ local_addr _ process; do
  [[ -n "$local_addr" ]] || continue
  port="${local_addr##*:}"; port="${port%]}"; addr="${local_addr%:*}"
  name=""; pid=""
  if [[ "$process" =~ \(\(\"([^\"]+)\",pid=([0-9]+) ]]; then name="${BASH_REMATCH[1]}"; pid="${BASH_REMATCH[2]}"; fi
  owner=""; [[ -n "$pid" ]] && owner="$(ps -o user= -p "$pid" 2>/dev/null | tr -d ' ')"
  cid=""; [[ -n "$pid" ]] && cid="$(cont_id_of "$pid")"
  if [[ -n "$cid" ]]; then
    cls="${CCLASS[$cid]:-UNKNOWN}"; ev="process inside container ${CNAME[$cid]:-container-$cid}"
  elif [[ "$owner" == "$SU" ]]; then cls=SHANILO_CONFIRMED; ev="process owner=$SU"
  elif [[ "$name" == mongod ]]; then mongo_class; cls="$CLS"; ev="$EV"
  elif [[ "$owner" == "$CU" ]]; then cls=CARPET; ev="process owner=$CU"
  elif [[ "$name" == docker-proxy ]]; then
    cls=UNKNOWN; ev="docker-proxy without proven container mapping"
    while IFS='|' read -r cport cclass cname; do
      [[ "$cport" == "$port" ]] || continue
      cls="$cclass"; ev="published by container $cname"
    done < <(docker_port_map)
  elif [[ -n "$pid" ]] && exe="$(readlink -f "$R/proc/$pid/exe" 2>/dev/null)" && exe="${exe#"$R"}" && pk="$(pkg_of "$exe")"; then cls=SHARED; ev="binary package=$pk"
  else cls=UNKNOWN; ev="process ownership not proven"
  fi
  item "$cls" "$proto/$addr:$port/${name:-unknown}" "$ev"
  if [[ "$cls" == SHANILO_CONFIRMED && "$proto" == tcp ]]; then SPORTS+="${SPORTS:+|}$port"; fi
done < <(T ss -tulnpH)


echo "  host TCP ports attributed to Shanilo: ${SPORTS:-none}"

section "6. NGINX (file names and yes/no tests only)"
if [[ -d "$R/etc/nginx" ]]; then
  echo "  nginx active=$(T systemctl is-active nginx || echo unknown); package=$(pkg_of /usr/sbin/nginx || echo none)"
  for f in "$R"/etc/nginx/sites-enabled/* "$R"/etc/nginx/conf.d/*; do
    [[ -e "$f" ]] || continue
    b="$(basename "$f")"; sh=no; ca=no
    [[ -n "$SPORTS" ]] && grep -qE ":($SPORTS)([^0-9]|$)" "$f" 2>/dev/null && sh=yes
    grep -qE ':3000([^0-9]|$)|/opt/storefront|saghatchi\.ir' "$f" 2>/dev/null && ca=yes
    if [[ "$sh" == yes && "$ca" == no ]]; then item SHANILO_CONFIRMED "nginx:$b" "proxies to a confirmed Shanilo port"
    elif [[ "$ca" == yes && "$sh" == no ]]; then item CARPET "nginx:$b" "references Carpet marker"
    elif [[ "$ca" == yes && "$sh" == yes ]]; then item SHARED "nginx:$b" "references both workloads"
    elif pk="$(pkg_of "${f#"$R"}")"; then item SHARED "nginx:$b" "package-owned: $pk"
    else item UNKNOWN "nginx:$b" "no ownership evidence"
    fi
  done
else echo "  /etc/nginx absent"; fi

section "7. DOCKER RESOURCES"
if [[ "$DOCKER_OK" == 1 ]]; then
  echo "  -- containers were classified above using image/Compose/mount evidence"
  echo "  -- images"
  while read -r image size; do
    if [[ "$image" == ghcr.io/mohamadpersboy/* ]]; then item CARPET "image:$image" "Carpet registry namespace; size=$size"
    else item UNKNOWN "image:$image" "image name alone does not prove workload ownership; size=$size"
    fi
  done < <(T docker images --format '{{.Repository}}:{{.Tag}} {{.Size}}')
  echo "  -- volumes"
  while IFS='|' read -r name labels; do
    project="$(grep -oE 'com.docker.compose.project=[^,} ]+' <<<"$labels" | head -1 | cut -d= -f2-)"
    case "$project" in storefront|storefront-mongo) item UNKNOWN "volume:$name" "Compose project label=$project; volume ownership alone is not enough to prove data safety" ;;
      *) item UNKNOWN "volume:$name" "no independent ownership evidence" ;;
    esac
  done < <(T docker volume ls --format '{{.Name}}|{{.Labels}}')
  echo "  -- networks"
  while IFS='|' read -r name labels; do
    project="$(grep -oE 'com.docker.compose.project=[^,} ]+' <<<"$labels" | head -1 | cut -d= -f2-)"
    case "$name" in bridge|host|none) item SHARED "network:$name" "Docker built-in network" ;;
      *) [[ "$project" == storefront || "$project" == storefront-mongo ]] && item UNKNOWN "network:$name" "Compose project label=$project; inspect endpoints before ownership decision" || item UNKNOWN "network:$name" "no ownership evidence" ;;
    esac
  done < <(T docker network ls --format '{{.Name}}|{{.Labels}}')
  echo "  -- docker system df"; T docker system df | sed 's/^/    /'
fi

section "8. DIRECTORIES"
dirs=()
for d in "$R"/home/* "$R"/opt/* "$R"/srv/* "$R"/var/www/* "$R/var/lib/mongodb" "$R/var/log/mongodb" "$R/var/lib/docker" "$R/var/lib/containerd"; do
  [[ -d "$d" ]] && dirs+=("$d")
done
for pp in "${dirs[@]:-}"; do
  [[ -n "$pp" ]] || continue
  p="${pp#"$R"}"
  o="$(owner_of "$pp")"; sz="$(dirsize "$pp")"
  case "$p" in
    /var/lib/mongodb|/var/log/mongodb) mongo_class; item "$CLS" "$p" "owner=$o; size=$sz; $EV" ;;
    /var/lib/docker|/var/lib/containerd) item SHARED "$p" "container runtime storage; size=$sz" ;;
    /opt/storefront*) item CARPET "$p" "Carpet deploy path; owner=$o; size=$sz" ;;
    *) if [[ "$o" == "$SU" ]]; then item SHANILO_CONFIRMED "$p" "owner=$SU; size=$sz"
       elif [[ "$o" == "$CU" ]]; then item CARPET "$p" "owner=$CU; size=$sz"
       else item UNKNOWN "$p" "owner=$o; size=$sz"
       fi ;;
  esac
done
if [[ -d "$R$SHOME" ]]; then
  echo "  -- top-level entries in Shanilo home (names only)"
  for e in "$R$SHOME"/* "$R$SHOME"/.[!.]*; do
    [[ -e "$e" ]] || continue
    echo "    $(safe "$(basename "$e")") size=$(dirsize "$e") owner=$(owner_of "$e")"
  done
fi
if [[ -n "$SUID" ]]; then
  echo "  -- paths owned by Shanilo outside home (max 30; no file contents)"
  timeout 60 find "${R:-/}" -xdev -maxdepth 5 \( -path "$R/proc" -o -path "$R/sys" -o -path "$R$SHOME" -o -path "$R/var/lib/docker" \) -prune -o -user "$SU" -print 2>/dev/null | head -30 | while read -r f; do echo "    $(safe "${f#"$R"}")"; done
fi

section "9. HOST MONGODB (no DB connection)"
echo "  config: /etc/mongod.conf readable=$([[ -r "$MONGOCONF" ]] && echo yes || echo no)"
for k in dbPath port bindIp bindIpAll replSetName authorization engine cacheSizeGB oplogSizeMB; do
  v="$(conf_val "$k")"; [[ -n "$v" ]] && echo "    $k=$(safe "$v")"
done
echo "  service active=$(T systemctl is-active mongod || echo unknown) enabled=$(T systemctl is-enabled mongod || echo unknown)"
while read -r pid usr rss cpu _ threads; do
  [[ -n "$pid" ]] || continue
  cn="$(cont_of "$pid")"
  if [[ -n "$cn" ]]; then echo "  mongod pid=$pid owner=$(safe "$usr") rss=$(mib "$rss") inside-container=$cn (not host mongod)"
  else echo "  mongod pid=$pid owner=$(safe "$usr") rss=$(mib "$rss") HOST process"
  fi
done < <(ps -C mongod -o pid=,user:20=,rss=,pcpu=,etime=,nlwp= 2>/dev/null)
echo "  data dir /var/lib/mongodb size=$(dirsize "$R/var/lib/mongodb")"
echo "  processes with an established connection to :27017 (process names and PIDs only):"
T ss -tnpH state established '( sport = :27017 )' | grep -oE '\("[^\"]+",pid=[0-9]+' | sed -E 's/\("([^\"]+)",pid=([0-9]+)/    \1 pid=\2/' | sort -u
mongo_class; echo "  host mongod verdict=[$CLS] $EV"; item "$CLS" "host-mongod:27017" "$EV"

section "10. HOST RESOURCES"
free -m | sed 's/^/  /'
T swapon --show | sed 's/^/  /'
df -h / | sed 's/^/  /'
echo "  vCPU=$(nproc) load=$(cut -d' ' -f1-3 "$R/proc/loadavg")"
[[ "$DOCKER_OK" == 1 ]] && T docker stats --no-stream --format '  {{.Name}} mem={{.MemUsage}} cpu={{.CPUPerc}}'

section "11. SUMMARY"
printf '  SHANILO_CONFIRMED: %s\n  CARPET           : %s\n  SHARED           : %s\n  UNKNOWN          : %s\n' "${#L_S[@]}" "${#L_C[@]}" "${#L_H[@]}" "${#L_U[@]}"
echo "  SHANILO_CONFIRMED is evidence of ownership, NOT approval to delete."
echo "  CARPET is evidence of workload association, NOT approval to stop or change it."
echo "  UNKNOWN resources must remain untouched until ownership is established."
echo "  report saved: $OUT"
exec >&- 2>&-
wait "$TEE_PID" 2>/dev/null
