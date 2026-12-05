#!/usr/bin/env bash
# Phase 6.1.2 — READ-ONLY live audit: which VPS resources belong to Shanilo, to Carpet, to both, or to nobody we can prove.
#
#   sudo bash scripts/vps/shanilo-audit.sh [--shanilo-user NAME] [--carpet-user NAME] [--no-du] [--print-report-path]
#
# NEVER: stops/restarts/enables/disables anything, deletes or writes any VPS file (except ONE report file), prunes Docker,
#        connects to the host mongod (it only reads /etc/mongod.conf and the local socket table), changes sysctl/ufw/THP.
# NEVER PRINTED: .env or cron/crontab/nginx file CONTENT, process arguments or environment, secrets, tokens, URIs with credentials,
#        docker inspect Config/Env. Cron and nginx files are only tested with a yes/no `grep -q`; the answer is printed, not the line.
# PRINTED: names, PIDs, owners, RSS/CPU, ports, sizes, and a few allowlisted non-secret mongod.conf keys (strict value pattern).
# CLASSES: SHANILO_CONFIRMED (ownership evidence) | CARPET | SHARED | UNKNOWN. A name alone is never evidence.
#   SHANILO_CONFIRMED means "we can prove it is Shanilo's". It does NOT mean "safe to delete": that is a later, separate approval.
# REPORT: /root/vps-audit/shanilo-audit-<UTC>.txt (non-root: ~/.local/state/vps-audit), dir 0700, file 0600, outside any git repo,
#   never overwritten. AUDIT_DIR=<abs dir> / AUDIT_OUT=<abs file> override. AUDIT_ROOTFS is a TEST-ONLY path prefix for file lookups.
set -uo pipefail
HERE="$(cd "$(dirname "$0")/../.." && pwd)"
SU="shanilo"; CU="carpetadmin"; DO_DU=1; PRINT_PATH=0; R="${AUDIT_ROOTFS:-}"
EXPECT_RS="shaniloTestRS"; EXPECT_DBPATH="/var/lib/mongodb"
while [ $# -gt 0 ]; do case "$1" in
  --shanilo-user) SU="$2"; shift;; --carpet-user) CU="$2"; shift;; --no-du) DO_DU=0;; --print-report-path) PRINT_PATH=1;;
  -h|--help) sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0;;
  *) echo "unknown option $1 (see --help)" >&2; exit 1;; esac; shift; done
[[ "$SU" =~ ^[a-z_][a-z0-9_-]{0,31}$ && "$CU" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || { echo "bad user name" >&2; exit 1; }

# ------------------------------------------------ report file (outside git, 0600, never overwritten)
die() { echo "REFUSED: $*" >&2; exit 2; }
check_dir() { local d="$1" m o real
  [[ "$d" = /* ]] || die "report directory must be absolute: $d"; [ -d "$d" ] || die "report directory missing: $d"
  real="$(realpath -e "$d" 2>/dev/null)" || die "cannot resolve $d"
  m="$(stat -c %a "$real")"; (( 8#$m & 8#022 )) && die "$real is group/world-writable (mode $m)"
  o="$(stat -c %u "$real")"; { [ "$o" = 0 ] || [ "$o" = "$(id -u)" ]; } || die "$real owned by uid $o (must be root or you)"
  git -C "$real" rev-parse --is-inside-work-tree >/dev/null 2>&1 && die "$real is inside a git repository"
  case "$real/" in "$HERE"/*) die "$real is inside the repository";; esac; echo "$real"; }
if [ "$(id -u)" = 0 ]; then BASE="${AUDIT_DIR:-/root/vps-audit}"; else BASE="${AUDIT_DIR:-${XDG_STATE_HOME:-${HOME:-/nonexistent}/.local/state}/vps-audit}"; fi
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
if [ -n "${AUDIT_OUT:-}" ]; then
  [[ "$AUDIT_OUT" = /* ]] || die "AUDIT_OUT must be absolute"
  { [ -e "$AUDIT_OUT" ] || [ -L "$AUDIT_OUT" ]; } && die "$AUDIT_OUT exists (never overwritten)"
  OD="$(check_dir "$(dirname "$AUDIT_OUT")")" || exit 2; OUT="$OD/$(basename "$AUDIT_OUT")"
elif [ "$PRINT_PATH" = 1 ] && [ ! -d "$BASE" ]; then OUT="$BASE/shanilo-audit-$STAMP.txt"
else
  [ -d "$BASE" ] || { [[ "$BASE" = /* ]] || die "AUDIT_DIR must be absolute"; (umask 077; mkdir -p "$BASE") || die "cannot create $BASE"; chmod 700 "$BASE"; }
  OD="$(check_dir "$BASE")" || exit 2; OUT="$OD/shanilo-audit-$STAMP.txt"
fi
[ "$PRINT_PATH" = 1 ] && { echo "$OUT"; exit 0; }
( umask 077; set -C; : > "$OUT" ) 2>/dev/null || die "cannot create $OUT"; chmod 600 "$OUT"

# ------------------------------------------------ output filter (safety net) + helpers
redact() { sed -E \
  -e 's#([A-Za-z][A-Za-z0-9+.-]*://)[^/@[:space:]]+@#\1***@#g' \
  -e 's#((--?)?(access[_-]?token|auth[_-]?token|token|api[_-]?key|apikey|secret|password|passwd|pwd|passphrase)[=: ]+)[^[:space:],;"'"'"']+#\1***#Ig' \
  -e 's#(Bearer|Basic)[[:space:]]+[A-Za-z0-9._~+/=-]{8,}#\1 ***#Ig'; }
exec > >(redact | tee -a "$OUT") 2>&1
sec() { echo; echo "================ $* ================"; }
have() { command -v "$1" >/dev/null 2>&1; }
T() { timeout "${RUN_TIMEOUT:-25}" "$@" 2>/dev/null; }
SAFE_VAL='^[A-Za-z0-9_./,:@+=-]{1,120}$'
safe() { [[ "$1" =~ $SAFE_VAL ]] && printf '%s' "$1" || printf '<not printed>'; }
declare -a L_S=() L_C=() L_H=() L_U=()
item() { # CLASS label evidence
  local l; l="$(safe "$2")"
  printf '  [%-17s] %s%s\n' "$1" "$l" "${3:+  — $3}"
  case "$1" in SHANILO_CONFIRMED) L_S+=("$l");; CARPET) L_C+=("$l");; SHARED) L_H+=("$l");; *) L_U+=("$l");; esac; }
pkg_of() { local p="$1" r q; [ -n "$p" ] || return 1
  for q in "$p" "$(realpath -e "$p" 2>/dev/null)"; do [ -n "$q" ] || continue; r="$(T dpkg -S "$q" | head -1 | cut -d: -f1)"; [ -n "$r" ] && { echo "$r"; return 0; }; done; return 1; }
owner_of() { stat -c %U "$1" 2>/dev/null; }
mib() { awk -v k="${1:-0}" 'BEGIN{printf "%.1f MiB", k/1024}'; }
dirsize() { [ "$DO_DU" = 1 ] || { echo skipped; return; }; local k; k="$(timeout 90 du -skx "$1" 2>/dev/null | cut -f1)"; [ -n "$k" ] && mib "$k" || echo "n/a"; }

# ------------------------------------------------ prefetch (silent, read-only)
SUID="$(id -u "$SU" 2>/dev/null || true)"; SHOME="$(getent passwd "$SU" 2>/dev/null | cut -d: -f6)"; SHOME="${SHOME:-/home/$SU}"
MONGOCONF="$R/etc/mongod.conf"
conf_val() { awk -v k="$1" '$1==k":"{ $1=""; sub(/^ +/,""); gsub(/["'"'"']/,""); sub(/ +#.*/,""); print; exit }' "$MONGOCONF" 2>/dev/null; }
MONGO_RS="$(conf_val replSetName)"; MONGO_DBPATH="$(conf_val dbPath)"
mongo_class() { # sets CLS EV from config evidence only
  if [ "$MONGO_RS" = "$EXPECT_RS" ] && [ "$MONGO_DBPATH" = "$EXPECT_DBPATH" ]; then CLS=SHANILO_CONFIRMED EV="mongod.conf replSetName=$EXPECT_RS, dbPath=$EXPECT_DBPATH (Carpet uses rs0 in Docker)"
  else CLS=UNKNOWN EV="mongod.conf does not show replSetName=$EXPECT_RS + dbPath=$EXPECT_DBPATH"; fi; }
declare -A CNAME=(); CPORTS=""
if have docker && T docker info >/dev/null; then
  while read -r id nm; do [ -n "$id" ] && CNAME["${id:0:12}"]="$nm"; done < <(T docker ps -a --no-trunc --format '{{.ID}} {{.Names}}')
  CPORTS="$(T docker ps --format '{{.Names}} {{.Ports}}')"; DOCKER_OK=1
else DOCKER_OK=0; fi
# cont_of PID -> prints the Docker container name if the process lives in a container (cgroup v2 systemd driver "docker-<id>.scope",
# cgroupfs driver "/docker/<id>"). Reads only /proc/PID/cgroup. Empty = host process (or docker not usable).
cont_of() { local cid; cid="$(grep -oE 'docker[-/][0-9a-f]{12}' "$R/proc/$1/cgroup" 2>/dev/null | head -1 | grep -oE '[0-9a-f]{12}$')"
  [ -n "$cid" ] && echo "${CNAME[$cid]:-container-$cid}"; }
classify_unit() { local u="$1" show usr frag pk
  show="$(T systemctl show "$u" -p User -p FragmentPath)"; usr="$(sed -n 's/^User=//p' <<<"$show")"; frag="$(sed -n 's/^FragmentPath=//p' <<<"$show")"
  case "$u" in mongod.service|mongodb.service) mongo_class; return;; esac
  if [ -n "$SUID" ] && [ "$u" = "user@$SUID.service" ]; then CLS=SHANILO_CONFIRMED EV="systemd user manager of uid $SUID"
  elif [ -n "$usr" ] && [ "$usr" = "$SU" ]; then CLS=SHANILO_CONFIRMED EV="User=$SU in unit"
  elif [ -n "$frag" ] && [[ "$frag" == "$SHOME"/* ]]; then CLS=SHANILO_CONFIRMED EV="unit file lives in $SU home"
  elif [ -n "$usr" ] && [ "$usr" = "$CU" ]; then CLS=CARPET EV="User=$CU in unit"
  elif pk="$(pkg_of "$frag")"; then CLS=SHARED EV="unit file owned by package $pk"
  else CLS=UNKNOWN EV="no ownership evidence (User=${usr:-root/none})"; fi; }

echo "SHANILO VPS LIVE AUDIT (read-only) $(date -u +%FT%TZ)  host=$(hostname)  shanilo-user=$SU  carpet-user=$CU"
echo "report: $OUT (mode $(stat -c %a "$OUT"))"
[ "$(id -u)" = 0 ] || echo "NOTE: not root. Process owners, ports of other users, docker and some sizes may be incomplete. Re-run with sudo."
[ "$DOCKER_OK" = 1 ] || echo "NOTE: docker not usable here; Docker sections will be empty."

sec "1. IDENTITY of user $SU"
if [ -n "$SUID" ]; then
  echo "  uid=$SUID home=$(safe "$SHOME") shell=$(safe "$(getent passwd "$SU" | cut -d: -f7)") groups=$(safe "$(id -nG "$SU" | tr ' ' ',')")"
  [ -e "$R/var/lib/systemd/linger/$SU" ] && echo "  linger: ON (user services can run without login)" || echo "  linger: off"
  ak="$R$SHOME/.ssh/authorized_keys"; [ -r "$ak" ] && echo "  authorized_keys: $(grep -cvE '^\s*(#|$)' "$ak") key(s) (not printed)" || echo "  authorized_keys: none/unreadable"
else echo "  user $SU does not exist on this host (then nothing can be proven by ownership)"; fi

sec "2. SYSTEMD services (running + enabled)"
mapfile -t UNITS < <( { T systemctl list-units --type=service --state=running --no-legend --plain | awk '{print $1}'; \
                        T systemctl list-unit-files --type=service --state=enabled --no-legend --plain | awk '{print $1}'; } | sort -u )
for u in "${UNITS[@]:-}"; do [ -n "$u" ] || continue; classify_unit "$u"
  st="$(T systemctl is-active "$u")"; item "$CLS" "$u" "$EV; state=${st:-?}"; done
echo "  failed units: $(T systemctl --failed --no-legend --plain | awk '{print $1}' | tr '\n' ' ')"

sec "3. PROCESSES (name, PID, owner, RSS, CPU, threads — never arguments)"
echo "  -- aggregate by owner (RSS / %CPU):"
ps -eo user:20=,rss=,pcpu= 2>/dev/null | awk '{r[$1]+=$2;c[$1]+=$3;n[$1]++} END{for(u in r) printf "    %-20s %5d procs  %9.1f MiB  %5.1f %%CPU\n",u,n[u],r[u]/1024,c[u]}' | sort -k4 -nr
echo "  -- top 25 by RSS + every process owned by $SU:"
PSLIST="$(mktemp)"; trap 'rm -f "$PSLIST"' EXIT   # private temp file of this script only (process list: name/PID/owner/RSS)
proc_class() { local pid="$1" usr="$2" comm="$3" nm exe pk
  nm="$(cont_of "$pid")"
  # container FIRST: a mongod inside Docker (storefront-mongo) must never be judged by the HOST /etc/mongod.conf
  if [ -n "$nm" ]; then case "$nm" in storefront*) CLS=CARPET EV="inside container $nm";; *) CLS=UNKNOWN EV="inside container $nm";; esac
  elif [ "$usr" = "$SU" ]; then CLS=SHANILO_CONFIRMED EV="process owned by $SU"
  elif [ "$comm" = mongod ]; then mongo_class
  elif [ "$usr" = "$CU" ]; then CLS=CARPET EV="process owned by $CU"
  elif exe="$(readlink -f "$R/proc/$pid/exe" 2>/dev/null)" && pk="$(pkg_of "$exe")"; then CLS=SHARED EV="binary owned by package $pk"
  else CLS=UNKNOWN EV="no ownership evidence"; fi; }
{ ps -eo pid=,user:20=,comm=,rss=,pcpu=,nlwp= --sort=-rss 2>/dev/null | head -25
  ps -eo pid=,user:20=,comm=,rss=,pcpu=,nlwp= 2>/dev/null | awk -v u="$SU" '$2==u'; } | sort -u -k1,1n > "$PSLIST"
while read -r pid usr comm rss cpu thr; do
  proc_class "$pid" "$usr" "$comm"; cs="$(printf '%s' "$comm" | tr -c 'A-Za-z0-9_.:-' '_')"
  item "$CLS" "pid=$pid:$cs" "owner=$(safe "$usr"); rss=$(mib "$rss"); cpu=${cpu}%; threads=$thr; $EV"; done < <(cat "$PSLIST")

sec "4. CRON and TIMERS (existence + yes/no tests only; content never printed)"
for d in cron.d cron.hourly cron.daily cron.weekly cron.monthly; do
  for f in "$R/etc/$d"/*; do [ -f "$f" ] || continue; b="$(basename "$f")"
    if [ "$d" = cron.d ] && grep -qE "(^|[^A-Za-z0-9_])$SU([^A-Za-z0-9_]|$)|$SHOME" "$f" 2>/dev/null; then item SHANILO_CONFIRMED "/etc/$d/$b" "references user/home of $SU (content not printed)"
    elif [ "$d" = cron.d ] && grep -q "/opt/storefront" "$f" 2>/dev/null; then item CARPET "/etc/$d/$b" "references /opt/storefront (content not printed)"
    elif pk="$(pkg_of "${f#"$R"}")"; then item SHARED "/etc/$d/$b" "owned by package $pk"
    else item UNKNOWN "/etc/$d/$b" "not package-owned, no ownership evidence"; fi; done; done
for f in "$R"/var/spool/cron/crontabs/*; do [ -f "$f" ] || continue; b="$(basename "$f")"; n="$(grep -cvE '^\s*(#|$)' "$f" 2>/dev/null)"
  case "$b" in "$SU") item SHANILO_CONFIRMED "crontab:$b" "$n active line(s), content not printed";;
    "$CU") item CARPET "crontab:$b" "$n active line(s), content not printed";; *) item UNKNOWN "crontab:$b" "$n active line(s), content not printed";; esac; done
[ -d "$R$SHOME/.config/systemd/user" ] && for f in "$R$SHOME/.config/systemd/user"/*; do [ -e "$f" ] && item SHANILO_CONFIRMED "user-unit:$(basename "$f")" "lives in $SU home"; done
while read -r t; do
  [ -n "$t" ] || continue; classify_unit "$t"; item "$CLS" "timer-runs:$t" "$EV"; done < <(T systemctl list-timers --all --no-legend --plain | awk '{print $NF}' | sort -u)

sec "5. LISTENING PORTS"

while read -r proto _ _ _ la _ proc; do
  port="${la##*:}"; addr="${la%:*}"; pid=""; nm=""
  if [[ "$proc" =~ \(\(\"([^\"]+)\",pid=([0-9]+) ]]; then nm="${BASH_REMATCH[1]}"; pid="${BASH_REMATCH[2]}"; fi
  own=""; [ -n "$pid" ] && own="$(ps -o user= -p "$pid" 2>/dev/null | tr -d ' ')"
  cn=""; [ -n "$pid" ] && cn="$(cont_of "$pid")"
  if [ -n "$cn" ]; then case "$cn" in storefront*) c=CARPET ev="process inside container $cn";; *) c=UNKNOWN ev="process inside container $cn";; esac
  elif [ -n "$own" ] && [ "$own" = "$SU" ]; then c=SHANILO_CONFIRMED ev="process owner=$SU"
  elif [ "$nm" = mongod ]; then mongo_class; c=$CLS ev=$EV
  elif [ "$nm" = docker-proxy ] && grep -E '^storefront' <<<"$CPORTS" | grep -q ":$port->"; then c=CARPET ev="published by a storefront* container"
  elif [ -n "$own" ] && [ "$own" = "$CU" ]; then c=CARPET ev="process owner=$CU"
  elif [ -n "$pid" ] && pk="$(pkg_of "$(readlink -f "$R/proc/$pid/exe" 2>/dev/null)")"; then c=SHARED ev="binary owned by package $pk"
  else c=UNKNOWN ev="${nm:+process $nm, }no ownership evidence${pid:+}"; [ -z "$pid" ] && ev="process not visible (run with sudo)"; fi
  item "$c" "$proto/$addr:$port/${nm:-?}" "$ev"; done < <(T ss -tulnpH)
SPORTS="$(T ss -tlnpH | while read -r _ _ _ la _ proc; do
  [[ "$proc" =~ pid=([0-9]+) ]] || continue; [ -z "$(cont_of "${BASH_REMATCH[1]}")" ] || continue; o="$(ps -o user= -p "${BASH_REMATCH[1]}" 2>/dev/null | tr -d ' ')"
  { [ "$o" = "$SU" ] || { [ "$(ps -o comm= -p "${BASH_REMATCH[1]}" 2>/dev/null | tr -d " ")" = mongod ] && [ "$MONGO_RS" = "$EXPECT_RS" ]; }; } && echo "${la##*:}"; done | grep -E '^[0-9]+$' | sort -u | paste -sd'|')"
echo "  ports attributed to $SU / old mongod (used for the nginx check): ${SPORTS:-none}"

sec "6. NGINX (file names + yes/no tests; content never printed)"
if [ -d "$R/etc/nginx" ]; then echo "  nginx service: $(T systemctl is-active nginx || echo not-active); package: $(pkg_of /usr/sbin/nginx || echo none)"
  for f in "$R"/etc/nginx/sites-enabled/* "$R"/etc/nginx/conf.d/*; do [ -e "$f" ] || continue; b="$(basename "$f")"
    sh=no; ca=no
    [ -n "$SPORTS" ] && grep -qE ":($SPORTS)([^0-9]|$)" "$f" 2>/dev/null && sh=yes
    grep -qE ":3000([^0-9]|$)|/opt/storefront|saghatchi\.ir" "$f" 2>/dev/null && ca=yes
    if [ $sh = yes ] && [ $ca = no ]; then item SHANILO_CONFIRMED "nginx:$b" "proxies to a port of $SU (Carpet markers: no)"
    elif [ $ca = yes ] && [ $sh = no ]; then item CARPET "nginx:$b" "references port 3000 / saghatchi.ir (Shanilo ports: no)"
    elif [ $ca = yes ] && [ $sh = yes ]; then item SHARED "nginx:$b" "references both Carpet and Shanilo ports"
    elif pk="$(pkg_of "${f#"$R"}")"; then item SHARED "nginx:$b" "conffile of package $pk"
    else item UNKNOWN "nginx:$b" "no evidence either way"; fi; done
else echo "  /etc/nginx not present: no vhosts to classify"; fi

sec "7. DOCKER (names, image names, sizes; Config/Env never read)"
if [ "$DOCKER_OK" = 1 ]; then
  echo "  -- containers:"
  while IFS='|' read -r id nm im stt; do
    mounts="$(T docker inspect --format '{{range .Mounts}}{{.Source}} {{end}}' "$id")"
    if [[ " $mounts" == *" $SHOME"* ]]; then c=SHANILO_CONFIRMED ev="bind-mounts a path under $SU home"
    elif [[ "$nm" == storefront* || "$im" == ghcr.io/mohamadpersboy/* ]]; then c=CARPET ev="Carpet container/image ($stt)"
    else c=UNKNOWN ev="no ownership evidence ($stt)"; fi
    item "$c" "container:$nm" "image=$(safe "$im"); $ev"; done < <(T docker ps -a --format '{{.ID}}|{{.Names}}|{{.Image}}|{{.Status}}')
  echo "  -- images:"
  while read -r im sz; do
    case "$im" in ghcr.io/mohamadpersboy/*) c=CARPET ev="Carpet image";; *) c=UNKNOWN ev="no ownership evidence";; esac
    item "$c" "image:$im" "size=$sz; $ev"; done < <(T docker images --format '{{.Repository}}:{{.Tag}} {{.Size}}')
  echo "  -- volumes:"
  while IFS='|' read -r nm lb; do prj="$(grep -oE 'com.docker.compose.project=[^,]*' <<<"$lb" | cut -d= -f2)"
    case "$prj" in storefront*) c=CARPET ev="compose project $prj";; *) c=UNKNOWN ev="no ownership evidence";; esac
    item "$c" "volume:$nm" "$ev"; done < <(T docker volume ls --format '{{.Name}}|{{.Labels}}')
  echo "  -- networks:"
  while IFS='|' read -r nm lb; do prj="$(grep -oE 'com.docker.compose.project=[^,]*' <<<"$lb" | cut -d= -f2)"
    case "$nm" in bridge|host|none) c=SHARED ev="Docker built-in network";;
      *) case "$prj" in storefront*) c=CARPET ev="compose project $prj";; *) c=UNKNOWN ev="no ownership evidence";; esac;; esac
    item "$c" "network:$nm" "$ev"; done < <(T docker network ls --format '{{.Name}}|{{.Labels}}')
  echo "  -- docker system df:"; T docker system df | sed 's/^/    /'
fi

sec "8. DIRECTORIES (owner, size)"
dirs=(); for d in "$R"/home/* "$R"/opt/* "$R"/srv/* "$R"/var/www/* "$R/var/lib/mongodb" "$R/var/log/mongodb" "$R/var/lib/docker" "$R/var/lib/containerd"; do [ -d "$d" ] && dirs+=("${d#"$R"}"); done
for p in "${dirs[@]:-}"; do [ -n "$p" ] || continue; o="$(owner_of "$R$p")"; sz="$(dirsize "$R$p")"
  case "$p" in
    /var/lib/mongodb|/var/log/mongodb) mongo_class; item "$CLS" "$p" "owner=$o; size=$sz; $EV";;
    /var/lib/docker|/var/lib/containerd) item SHARED "$p" "Docker/containerd storage; size=$sz";;
    /opt/storefront*) item CARPET "$p" "Carpet deploy dir; owner=$o; size=$sz";;
    *) if [ "$o" = "$SU" ]; then item SHANILO_CONFIRMED "$p" "owner=$SU; size=$sz"
       elif [ "$o" = "$CU" ]; then item CARPET "$p" "owner=$CU; size=$sz"
       else item UNKNOWN "$p" "owner=$o; size=$sz; no ownership evidence"; fi;; esac; done
if [ -d "$R$SHOME" ]; then echo "  -- top level of $SHOME (names that pass the safe pattern, sizes):"
  for e in "$R$SHOME"/* "$R$SHOME"/.[!.]*; do [ -e "$e" ] || continue; echo "    $(safe "$(basename "$e")")  $(dirsize "$e")  owner=$(owner_of "$e")"; done; fi
if [ -n "$SUID" ]; then echo "  -- files owned by $SU outside its home (paths only, max 30, depth<=5, same filesystem):"
  timeout 60 find "${R:-/}" -xdev -maxdepth 5 \( -path "$R/proc" -o -path "$R/sys" -o -path "$R$SHOME" -o -path "$R/var/lib/docker" \) -prune -o -user "$SU" -print 2>/dev/null | head -30 | while read -r f; do echo "    $(safe "$f")"; done; fi

sec "9. OLD MONGODB (no connection is made; config file, process table, socket table only)"
echo "  config $MONGOCONF: $([ -r "$MONGOCONF" ] && echo readable || echo not-readable)"
for k in dbPath port bindIp bindIpAll replSetName authorization engine cacheSizeGB oplogSizeMB; do v="$(conf_val "$k")"; [ -n "$v" ] && echo "    $k: $(safe "$v")"; done
echo "  service: active=$(T systemctl is-active mongod || echo ?) enabled=$(T systemctl is-enabled mongod || echo ?)"
while read -r pid usr rss cpu et thr; do cn="$(cont_of "$pid")"
  echo "  mongod process pid=$pid owner=$(safe "$usr") rss=$(mib "$rss") cpu=${cpu}% uptime=$et threads=$thr — $([ -n "$cn" ] && echo "inside container $(safe "$cn") (Carpet/other, NOT the host mongod)" || echo "HOST process")"; done < <(ps -C mongod -o pid=,user:20=,rss=,pcpu=,etime=,nlwp= 2>/dev/null)
echo "  data dir ${EXPECT_DBPATH}: $(dirsize "$R$EXPECT_DBPATH")"
echo "  processes with an established connection to :27017 (names only):"
T ss -tnpH state established '( sport = :27017 )' | grep -oE '\("[^"]+",pid=[0-9]+' | sed -E 's/\("([^"]+)",pid=([0-9]+)/    \1 pid=\2/' | sort -u
mongo_class; echo "  verdict: [$CLS] $EV"; item "$CLS" "host-mongod:27017" "$EV"

sec "10. OVERALL RESOURCES"
free -m | sed 's/^/  /'; echo; T swapon --show | sed 's/^/  /'; echo; df -h / | sed 's/^/  /'
echo "  vCPU: $(nproc)  load: $(cut -d' ' -f1-3 /proc/loadavg)"
[ "$DOCKER_OK" = 1 ] && { echo "  -- docker stats (one sample):"; T docker stats --no-stream --format '  {{.Name}}  mem={{.MemUsage}}  cpu={{.CPUPerc}}' ; }

sec "11. SUMMARY"
printf '  SHANILO_CONFIRMED: %s\n  CARPET           : %s\n  SHARED           : %s\n  UNKNOWN          : %s\n' "${#L_S[@]}" "${#L_C[@]}" "${#L_H[@]}" "${#L_U[@]}"
echo "  SHANILO_CONFIRMED = proven ownership. It is NOT approval to delete. A removal plan needs a separate step and your approval."
echo "  UNKNOWN items must stay untouched until evidence exists."
echo "  report saved: $OUT"
