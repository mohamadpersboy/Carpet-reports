#!/usr/bin/env bash
# Phase 6.1.2.3 — builds an isolated, fully synthetic test world for shanilo-audit.sh. Nothing real is read or written.
# Usage: bash scripts/vps/shanilo-audit-fixture.sh <empty-or-new-dir>
#   <dir>/root    fixture file tree (use as AUDIT_ROOTFS; contains the required marker)
#   <dir>/bin     PATH shims for live commands: docker systemctl ps ss dpkg id getent stat find du free df swapon nproc
#                 plus logging shims for forbidden tools (mongosh, firewall, sysctl, crontab, nginx, ...)
#   <dir>/logs    call logs written by the shims (docker.log systemctl.log forbidden.log)
#   <dir>/canaries.txt  every synthetic secret planted anywhere (one per line); none may ever appear in audit output
# Variants: FIXTURE_MONGOCONF=match (default) | other (other replica set) | none (no mongod.conf)
set -euo pipefail
D="${1:?usage: shanilo-audit-fixture.sh <dir>}"
[[ "$D" == /* ]] || { echo "fixture dir must be absolute" >&2; exit 1; }
[[ ! -e "$D" || -z "$(ls -A "$D" 2>/dev/null)" ]] || { echo "fixture dir must be empty" >&2; exit 1; }
mkdir -p "$D"; D="$(cd "$D" && pwd)"
R="$D/root"; B="$D/bin"; X="$D/docker"; L="$D/logs"
mkdir -p "$R"/{etc/cron.d,etc/nginx/sites-enabled,etc/nginx/conf.d,home/shanilo/app,home/shanilo/.ssh,home/carpetadmin,opt/storefront,opt/stray,var/lib/mongodb,var/lib/docker,var/lib/systemd/linger,var/spool/cron/crontabs,usr/sbin,proc} "$B" "$X/labels" "$X/mounts" "$L"
echo shanilo-audit-test-fixture > "$R/.audit-test-rootfs"
touch "$R/var/lib/systemd/linger/shanilo" "$R/usr/sbin/cron"

# ---------- synthetic secrets (credential-shaped AND plain lines, so redaction cannot hide a leak)
cat > "$D/canaries.txt" <<'EOF'
ZZCANARY-ENVFILE-PLAIN
ZZCANARY-ENVFILE-URI
ZZCANARY-SSHKEY-PLAIN
ZZCANARY-SSHKEY-BLOB
ZZCANARY-CRON-PLAIN
ZZCANARY-CRON-TOKEN
ZZCANARY-CARPETCRON-PLAIN
ZZCANARY-CRONTAB-PLAIN
ZZCANARY-CRONTAB-BEARER
ZZCANARY-NGINX-PLAIN
ZZCANARY-NGINX-PROXYSECRET
ZZCANARY-MONGOCONF-PLAIN
ZZCANARY-KEYFILE-PATH
ZZCANARY-PSARG
ZZCANARY-PSENV
ZZCANARY-CONFIGENV
ZZCANARY-LABEL
ZZCANARY-NAME
ZZCANARY-URL
EOF
echo "MONGODB_URI=mongodb://admin:ZZCANARY-ENVFILE-URI@10.0.0.5:27017/db"  > "$R/home/shanilo/app/.env"
echo "plain line ZZCANARY-ENVFILE-PLAIN"                                   >> "$R/home/shanilo/app/.env"
echo "ssh-ed25519 AAAAZZCANARY-SSHKEY-BLOB shanilo@x"                       > "$R/home/shanilo/.ssh/authorized_keys"
echo "# plain ZZCANARY-SSHKEY-PLAIN"                                       >> "$R/home/shanilo/.ssh/authorized_keys"
printf '# ZZCANARY-CRON-PLAIN\n0 * * * * shanilo /home/shanilo/run.sh --token ZZCANARY-CRON-TOKEN\n' > "$R/etc/cron.d/job-shanilo"
printf '# ZZCANARY-CARPETCRON-PLAIN\n0 * * * * root /opt/storefront/cron.sh\n'                     > "$R/etc/cron.d/job-carpet"
printf '0 * * * * root /bin/true\n'                                                                 > "$R/etc/cron.d/job-package"
printf '0 * * * * root /bin/false\n'                                                                > "$R/etc/cron.d/job-unknown"
printf '# ZZCANARY-CRONTAB-PLAIN\n0 3 * * * curl -H "Authorization: Bearer ZZCANARY-CRONTAB-BEARER" https://x\n' > "$R/var/spool/cron/crontabs/shanilo"
printf '0 4 * * * /opt/storefront/backup.sh\n' > "$R/var/spool/cron/crontabs/carpetadmin"
printf '0 5 * * * /bin/true\n'                 > "$R/var/spool/cron/crontabs/someoneelse"
printf 'server { server_name shanilo.example; # ZZCANARY-NGINX-PLAIN\n location / { proxy_pass http://u:ZZCANARY-NGINX-PROXYSECRET@127.0.0.1:4100; } }\n' > "$R/etc/nginx/sites-enabled/app-a"
printf 'server { server_name saghatchi.ir; location / { proxy_pass http://127.0.0.1:3000; } }\n' > "$R/etc/nginx/sites-enabled/shanilo-named-but-carpet"
printf 'server { location /a { proxy_pass http://127.0.0.1:4100; } location /b { proxy_pass http://127.0.0.1:3000; } }\n' > "$R/etc/nginx/sites-enabled/both"
printf 'server { server_name other; location / { proxy_pass http://127.0.0.1:9999; } }\n' > "$R/etc/nginx/sites-enabled/mystery"
printf 'server { server_name mongo-like; location / { proxy_pass http://127.0.0.1:27018; } }\n' > "$R/etc/nginx/sites-enabled/container-mongo-port"
printf 'server { listen 80 default_server; }\n' > "$R/etc/nginx/sites-enabled/default"
case "${FIXTURE_MONGOCONF:-match}" in
  match) printf '# ZZCANARY-MONGOCONF-PLAIN\nstorage:\n  dbPath: /var/lib/mongodb\nreplication:\n  replSetName: shaniloTestRS\nnet:\n  port: 27017\n  bindIp: 127.0.0.1\nsecurity:\n  authorization: enabled\n  keyFile: /root/ZZCANARY-KEYFILE-PATH\n' > "$R/etc/mongod.conf" ;;
  other) printf '# ZZCANARY-MONGOCONF-PLAIN\nstorage:\n  dbPath: /var/lib/mongodb\nreplication:\n  replSetName: rs0\nsecurity:\n  keyFile: /root/ZZCANARY-KEYFILE-PATH\n' > "$R/etc/mongod.conf" ;;
  none) ;;
  *) echo "bad FIXTURE_MONGOCONF" >&2; exit 1 ;;
esac
echo "0.10 0.20 0.30 1/100 999" > "$R/proc/loadavg"

# ---------- fake /proc: pid -> cgroup (v2 systemd, v2 plain, cgroupfs), cmdline/environ carry canaries and must never be read
idc() { printf '%s%052d' "$1" 0; }
ID_D="$(idc dddddddddddd)"; ID_E="$(idc eeeeeeeeeeee)"; ID_F="$(idc ffffffffffff)"
for pid in 501 502 503 504 505 506 507 508 509 510 511; do
  mkdir -p "$R/proc/$pid"
  echo "0::/system.slice/host-$pid.service" > "$R/proc/$pid/cgroup"
  printf 'node\0server.js\0--password=ZZCANARY-PSARG\0' > "$R/proc/$pid/cmdline"
  printf 'SECRET=ZZCANARY-PSENV\0' > "$R/proc/$pid/environ"
done
echo "0::/system.slice/docker-$ID_E.scope" > "$R/proc/504/cgroup"      # mongod in container mongo-db (cgroup v2, systemd driver)
echo "0::/system.slice/docker-$ID_D.scope" > "$R/proc/505/cgroup"      # node in container compose-and-mount (Carpet)
echo "12:memory:/docker/$ID_F"             > "$R/proc/507/cgroup"      # busybox in foreign container (cgroupfs driver)
ln -s ../../usr/sbin/cron "$R/proc/509/exe"                            # binary owned by a package (via the dpkg shim)
printf '%s\n' "501 shanilo node 90000 1.0 11" "502 mongodb mongod 223000 1.2 40" "503 root weirdd 8000 0.0 2" \
  "504 999 mongod 400000 2.0 55" "505 999 node 70000 0.5 9" "506 root docker-proxy 3000 0.0 4" "507 999 busybox 3000 0.0 1" \
  "508 carpetadmin worker 5000 0.0 2" "509 root cron 4000 0.0 1" "510 root docker-proxy 3000 0.0 4" "511 root docker-proxy 3000 0.0 4" > "$D/ps.table"

# ---------- synthetic Docker world (short id | name | image | status | ports); labels/mounts per container
CT="$X/containers"; : > "$CT"
mk() { # short name image ports ; labels via LBL (newline list) ; mounts via MNT (newline "type source")
  printf '%s|%s|%s|Up 1 hour|%s\n' "$(idc "$1")" "$2" "$3" "$4" >> "$CT"
  printf '%s' "${LBL:-}" > "$X/labels/$1"; printf '%s' "${MNT:-}" > "$X/mounts/$1"; LBL=""; MNT=""
}
CMP=$'com.docker.compose.config-hash=abc\ncom.docker.compose.project=storefront\ncom.docker.compose.project.working_dir=/opt/storefront\ncom.docker.compose.service=app\ncom.docker.compose.version=2'
LBL="" MNT=$'bind /tmp/foreign'                                                    mk aaaaaaaaaaaa storefront-pretender nginx:latest ""
LBL="" MNT=$'bind /opt/storefront/repo'                                            mk bbbbbbbbbbbb carpet-image-mount ghcr.io/mohamadpersboy/storefront:test "0.0.0.0:3000->3000/tcp, :::3000->3000/tcp"
LBL="$CMP" MNT=$'bind /tmp/foreign'                                                mk cccccccccccc compose-only nginx:latest ""
LBL="$CMP" MNT=$'bind /opt/storefront/repo'                                        mk dddddddddddd compose-and-mount nginx:latest ""
LBL=$'com.docker.compose.project=storefront-mongo\ncom.docker.compose.project.working_dir=/opt/storefront' MNT=$'volume /var/lib/docker/volumes/vol-mongo/_data' mk eeeeeeeeeeee mongo-db mongo:8.0.4 ""
LBL="" MNT=$'bind /var/lib/other'                                                  mk ffffffffffff other-app busybox ""
LBL="" MNT=$'bind /home/shanilo/app'                                               mk 111111111111 shanilo-app node:20 "0.0.0.0:8081->8081/tcp"
LBL="" MNT=$'bind /opt/storefront/x\nbind /home/shanilo/y'                         mk 222222222222 conflict-box ghcr.io/mohamadpersboy/x:1 ""
LBL="$CMP" MNT=$'bind /opt/storefront/../etc'                                       mk 333333333333 dotdot-box nginx:latest ""
LBL=$'com.docker.compose.project=storefront\ncom.docker.compose.project.working_dir=/opt/storefront-evil' MNT=$'bind /opt/storefront/repo' mk 888888888888 lookalike-box nginx:latest ""
LBL="" MNT=""                                                                      mk 444444444444 svc-token=ZZCANARY-NAME nginx:latest ""
LBL="$CMP" MNT=$'volume /opt/storefront/data'                                      mk 555555555555 volume-type-mount nginx:latest ""
LBL=$'com.docker.compose.project=shanilo-stack\ncom.docker.compose.project.working_dir=/home/shanilo/stack' MNT="" mk 666666666666 shanilo-compose nginx:latest ""
LBL="$CMP"$'\ncom.example.token=ZZCANARY-LABEL' MNT=$'bind /opt/storefront/z'       mk 777777777777 label-secret nginx:latest ""
LBL="" MNT=""                                                                      mk 999999999999 shanilo-lookalike busybox ""
printf '%s\n' "nginx:latest 20MB" "ghcr.io/mohamadpersboy/storefront:test 100MB" "mongo:8.0.4 900MB" "busybox:latest 4MB" "https://u:ZZCANARY-URL@reg.example/x:1 5MB" > "$X/images"
printf '%s\n' "vol-mongo|com.docker.compose.project=storefront-mongo,x=y" "stray|" > "$X/volumes"
printf '%s\n' "bridge|" "storefront_db|com.docker.compose.project=storefront-mongo" "weird|" > "$X/networks"

# ---------- shims
cat > "$B/docker" <<'SH'
#!/usr/bin/env bash
FX="$(cd "$(dirname "$0")/.." && pwd)"; X="$FX/docker"
echo "$*" >> "$FX/logs/docker.log" 2>/dev/null || true
[[ "${FAKE_DOCKER_DENIED:-0}" == 1 ]] && { echo "permission denied" >&2; exit 1; }
case "$*" in *Config.Env*|*Config.Cmd*|*Entrypoint*) echo "docker-secret-leak ZZCANARY-CONFIGENV"; exit 0 ;; esac
case "$1" in
  info) exit 0 ;;
  ps)
    if [[ "$*" == *--no-trunc* ]]; then awk -F'|' '{print $1" "$2}' "$X/containers"
    elif [[ "$*" == *" -a "* ]]; then awk -F'|' '{printf "%s|%s|%s|%s\n", substr($1,1,12),$2,$3,$4}' "$X/containers"
    else awk -F'|' '$5!="" {printf "%s|%s|%s|%s|%s\n", substr($1,1,12),$2,$3,$4,$5}' "$X/containers"; fi ;;
  inspect)
    id="${@: -1}"; id="${id:0:12}"; fmt=""
    for ((i=1;i<=$#;i++)); do [[ "${!i}" == --format ]] && { j=$((i+1)); fmt="${!j}"; }; done
    lab() { sed -n "s/^$1=//p" "$X/labels/$id" 2>/dev/null | head -1; }
    if [[ "$fmt" == *'index .Config.Labels'* ]]; then
      printf '%s|%s\n' "$(lab com.docker.compose.project)" "$(lab com.docker.compose.project.working_dir)"
      if [[ "$fmt" == *'eq .Type "bind"'* ]]; then awk '$1=="bind"{print $2}' "$X/mounts/$id"; else awk '{print $2}' "$X/mounts/$id"; fi
    elif [[ "$fmt" == *'.Config.Labels'* ]]; then       # whole map in Go's alphabetical order (the unsafe way to parse labels)
      if [[ "${LABEL_ORDER:-}" == reverse ]]; then sort -r "$X/labels/$id"; else sort "$X/labels/$id"; fi | paste -sd' ' | sed 's/^/map[/; s/$/]/'
    else awk '{print $2}' "$X/mounts/$id"; fi ;;
  images) cat "$X/images" ;;
  volume) cat "$X/volumes" ;;
  network) cat "$X/networks" ;;
  system) echo "TYPE TOTAL"; echo "Images 5" ;;
  stats) echo "mongo-db mem=1GiB cpu=2%" ;;
  *) exit 0 ;;
esac
SH
cat > "$B/ps" <<'SH'
#!/usr/bin/env bash
FX="$(cd "$(dirname "$0")/.." && pwd)"; T="$FX/ps.table"; a="$*"
case "$a" in
  *"-o user= -p "*) awk -v p="${a##*-p }" '$1==p{print $2}' "$T" ;;
  *"-C mongod"*) awk '$3=="mongod"{printf "%s %s %s %s 05:00:00 %s\n",$1,$2,$4,$5,$6}' "$T" ;;
  *args*|*command*|*cmd*) echo "node server.js --password=ZZCANARY-PSARG SECRET=ZZCANARY-PSENV" ;;
  *--sort*) sort -k4,4nr "$T" ;;
  *"user:20=,rss=,pcpu="*) awk '{print $2, $4, $5}' "$T" ;;
  *"pid=,user:20=,comm="*) cat "$T" ;;
esac
SH
cat > "$B/ss" <<'SH'
#!/usr/bin/env bash
case "$*" in
  *established*) echo 'ESTAB 0 0 127.0.0.1:27017 127.0.0.1:5555 users:(("node",pid=501,fd=9))' ;;
  *-tulnpH*)
    echo 'tcp LISTEN 0 511 127.0.0.1:4100 0.0.0.0:* users:(("node",pid=501,fd=19))'
    echo 'tcp LISTEN 0 511 127.0.0.1:27017 0.0.0.0:* users:(("mongod",pid=502,fd=11))'
    echo 'tcp LISTEN 0 511 0.0.0.0:8888 0.0.0.0:* users:(("weirdd",pid=503,fd=3))'
    echo 'tcp LISTEN 0 511 0.0.0.0:27018 0.0.0.0:* users:(("mongod",pid=504,fd=7))'
    echo 'tcp LISTEN 0 511 0.0.0.0:3001 0.0.0.0:* users:(("node",pid=505,fd=9))'
    echo 'tcp LISTEN 0 511 0.0.0.0:3000 0.0.0.0:* users:(("docker-proxy",pid=506,fd=4))'
    echo 'tcp LISTEN 0 511 0.0.0.0:7000 0.0.0.0:* users:(("busybox",pid=507,fd=4))'
    echo 'tcp LISTEN 0 511 0.0.0.0:5000 0.0.0.0:* users:(("worker",pid=508,fd=4))'
    echo 'tcp LISTEN 0 511 0.0.0.0:8081 0.0.0.0:* users:(("docker-proxy",pid=510,fd=4))'
    echo 'tcp LISTEN 0 511 0.0.0.0:9999 0.0.0.0:* users:(("docker-proxy",pid=511,fd=4))'
    echo 'tcp LISTEN 0 511 0.0.0.0:6000 0.0.0.0:* users:(("cron",pid=509,fd=4))' ;;
esac
SH
cat > "$B/systemctl" <<'SH'
#!/usr/bin/env bash
FX="$(cd "$(dirname "$0")/.." && pwd)"; echo "$*" >> "$FX/logs/systemctl.log" 2>/dev/null || true
case "$1" in
  list-units) printf '%s\n' "shanilo-app.service loaded active running x" "carpet-web.service loaded active running x" "storefront.service loaded active running x" "mongod.service loaded active running m" "mystery.service loaded active running y" "shanilo-home.service loaded active running z" ;;
  list-unit-files) echo "ssh.service enabled enabled" ;;
  list-timers) echo "Mon x y z w mytimer.timer weird.service" ;;
  show) case "$2" in
      shanilo-app.service) printf 'User=shanilo\nFragmentPath=/etc/systemd/system/shanilo-app.service\n' ;;
      carpet-web.service)  printf 'User=carpetadmin\nFragmentPath=/etc/systemd/system/carpet-web.service\n' ;;
      shanilo-home.service) printf 'User=\nFragmentPath=/home/shanilo/.config/systemd/user/x.service\n' ;;
      ssh.service) printf 'User=\nFragmentPath=/lib/systemd/system/ssh.service\n' ;;
      *) printf 'User=\nFragmentPath=/etc/systemd/system/%s\n' "$2" ;;
    esac ;;
  is-active) echo active ;; is-enabled) echo enabled ;;
esac
SH
cat > "$B/dpkg" <<'SH'
#!/usr/bin/env bash
case "$2" in
  /etc/cron.d/job-package) echo "pkgcron: $2" ;; /usr/sbin/nginx) echo "nginx-core: $2" ;; /etc/nginx/sites-enabled/default) echo "nginx-common: $2" ;;
  /lib/systemd/system/ssh.service) echo "openssh-server: $2" ;; /usr/sbin/cron) echo "cron: $2" ;; *) exit 1 ;;
esac
SH
cat > "$B/id" <<'SH'
#!/usr/bin/env bash
case "$*" in "-u shanilo") echo 1002 ;; "-u carpetadmin") echo 1003 ;; "-u "*) exit 1 ;; *) exec /usr/bin/id "$@" ;; esac
SH
cat > "$B/getent" <<'SH'
#!/usr/bin/env bash
[[ "$1 $2" == "passwd shanilo" ]] && echo "shanilo:x:1002:1002::/home/shanilo:/bin/bash" || exit 2
SH
cat > "$B/stat" <<'SH'
#!/usr/bin/env bash
if [[ "$1 $2" == "-c %U" ]]; then case "$3" in */home/shanilo*) echo shanilo ;; */home/carpetadmin*) echo carpetadmin ;; *) echo root ;; esac
else exec /usr/bin/stat "$@"; fi
SH
cat > "$B/find" <<'SH'
#!/usr/bin/env bash
echo /var/tmp/shanilo-leftover
SH
printf '#!/usr/bin/env bash\necho "1024 ${@: -1}"\n' > "$B/du"
printf '#!/usr/bin/env bash\necho "              total  used  free"; echo "Mem:           9700  1000  8000"\n' > "$B/free"
printf '#!/usr/bin/env bash\necho "/swap file 4G"\n' > "$B/swapon"
printf '#!/usr/bin/env bash\necho "Filesystem Size Used Avail"; echo "/dev/vda1 89G 15G 74G"\n' > "$B/df"
printf '#!/usr/bin/env bash\necho 6\n' > "$B/nproc"
for f in mongosh mongo mongodump mongorestore nc ncat ufw iptables ip6tables nft sysctl crontab nginx rm-rf-test; do
  printf '#!/usr/bin/env bash\nFX="$(cd "$(dirname "$0")/.." && pwd)"; echo "%s $*" >> "$FX/logs/forbidden.log" 2>/dev/null || true\n' "$f" > "$B/$f"
done
: > "$L/docker.log"; : > "$L/systemctl.log"; : > "$L/forbidden.log"
chmod 755 "$B"/* ; chmod -R a+rX "$D"
echo "fixture ready: $D"
