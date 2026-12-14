#!/bin/bash
# macOS Bash 3.2. Pass an already verified KML alias and its current local port.
set -euo pipefail
umask 077
export LC_ALL=C
if [[ $# != 2 || ! $1 =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ || ! $2 =~ ^[1-9][0-9]{0,4}$ ]] || (( $2 > 65535 )); then
  echo "Usage: bash check-transfer.sh SSH_ALIAS VERIFIED_LOCAL_PORT" >&2
  exit 2
fi
host=$1
port=$2
config=$(ssh -G "$host" </dev/null)
field() { awk -v key="$1" '$1 == key { print $2; exit }' <<< "$config"; }
if [[ $(field hostname) != 127.0.0.1 || $(field port) != "$port" ]]; then
  echo 'Stop: expected a KML loopback tunnel on the given port.' >&2
  exit 2
fi
for key in proxycommand proxyjump remotecommand; do
  value=$(field "$key")
  if [[ -n "$value" && "$value" != none ]]; then
    echo "Stop: check custom $key manually." >&2
    exit 2
  fi
done
if [[ $(field requesttty) == force ]]; then
  echo 'Stop: RequestTTY force can corrupt SFTP. Compare RequestTTY=no first.' >&2
  exit 2
fi
opts=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o UpdateHostKeys=no
      -o ConnectTimeout=12 -o ClearAllForwardings=yes -o ControlPath=none
      -o ServerAliveInterval=15 -o ServerAliveCountMax=2)
marker=$(ssh -T "${opts[@]}" "$host" 'printf "KML_CHECK"' </dev/null)
if [[ $marker != KML_CHECK ]]; then
  echo 'Stop: unexpected stdout from a non-interactive SSH command.' >&2
  exit 1
fi
echo 'Checking SFTP'
printf 'pwd\n' | sftp -b - "${opts[@]}" "$host"
local_dir=$(mktemp -d "${TMPDIR:-/tmp}/kml-transfer.XXXXXXXX")
remote_dir=''
cleanup() {
  rc=$?
  trap - EXIT
  if [[ -n "$remote_dir" ]]; then
    if ! ssh -T "${opts[@]}" "$host" "rm -f '$remote_dir/sample' '$remote_dir/sample.done' && rmdir '$remote_dir'" </dev/null; then
      echo "Check remote test directory: $remote_dir" >&2
      rc=1
    fi
  fi
  rm -f "$local_dir/sample" "$local_dir/sample.done" "$local_dir/received"
  rmdir "$local_dir"
  if (( rc == 0 )); then echo "SCP round trip OK. SHA-256 $original"; fi
  exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
result=$(ssh -T "${opts[@]}" "$host" 'umask 077; mktemp -d /tmp/kml-transfer.XXXXXXXX' </dev/null)
if [[ ! $result =~ ^/tmp/kml-transfer\.[a-zA-Z0-9]{8}$ ]]; then
  echo 'Unexpected remote output. Check non-interactive output and temporary directories.' >&2
  exit 1
fi
remote_dir=$result
dd if=/dev/urandom of="$local_dir/sample" bs=1048576 count=2 2>/dev/null
touch "$local_dir/sample.done"
echo 'Testing default SCP upload and download'
scp "${opts[@]}" "$local_dir/sample" "$local_dir/sample.done" "$host:$remote_dir/"
scp "${opts[@]}" "$host:$remote_dir/sample" "$local_dir/received"
digest() { shasum -a 256 < "$1" | awk '{print $1}'; }
original=$(digest "$local_dir/sample")
received=$(digest "$local_dir/received")
if [[ -z $original || $original != "$received" ]]; then
  echo 'SCP data mismatch' >&2
  exit 1
fi
