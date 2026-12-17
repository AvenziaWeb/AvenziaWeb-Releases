#!/bin/bash
set -Eeuo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
[[ $EUID == 0 ]]
opt=/opt/avenziaweb
var=/var/lib/avenziaweb
channel=alpha
if [[ ${1:-} == request ]]; then
 request=$var/panel/update.request
 if [[ -f $request && ! -L $request && $(stat -c%s "$request") -le 6 ]]; then
  if grep -qx stable "$request"; then channel=stable; fi
 fi
 rm -f "$request"
fi
exec 9>/run/avenziaweb.lock
flock -n 9
umask 077
status(){ echo "$*" >"$opt/update.status"; chmod 644 "$opt/update.status"; logger -t avenziaweb "$*"; }
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
trap 'status "Échec de vérification ou de sauvegarde"' ERR
status "Vérification en cours"
cd "$tmp"
get(){ curl --proto '=https' --proto-redir '=https' -fsSL "$base/$1" -o "$1"; }
signature(){ openssl dgst -sha256 -verify "$opt/release.pem" -signature "$1.sig" "$1"; }
base=https://raw.githubusercontent.com/AvenziaWeb/AvenziaWeb-Releases/main
get "$channel.json"; get "$channel.json.sig"; signature "$channel.json"
version=$(sed -n 's/^.*"Version":"\([0-9.]*\(-alpha\)\?\)".*$/\1/p' "$channel.json")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-alpha)?$ ]]
current=$("$opt/cli" version)
if ! dpkg --compare-versions "${version/-/\~}" gt "${current/-/\~}"; then status "À jour ($current)"; exit 0; fi
base=https://github.com/AvenziaWeb/AvenziaWeb-Releases/releases/download/v$version
get checksums.sha256; get checksums.sha256.sig; signature checksums.sha256
check(){ get "$1"; awk -v file="$1" '$2==file' checksums.sha256 | sha256sum -c -; }
check VERSION
[[ $(cat VERSION) == "$version" ]]
backup=$var/backup-$(date +%s)
mkdir "$backup"
cp -a /etc/avenziaweb "$backup/"
bins=(cli)
for role in panel agent; do if [[ -f $opt/$role ]]; then bins+=("$role"); fi; done
if [[ -f $opt/panel ]]; then runuser -u avenziaweb -- pg_dump -Fc avenziaweb >"$backup/panel.dump"; fi
for bin in "${bins[@]}"; do check "avenziaweb-$bin-linux-amd64"; cp -a "$opt/$bin" "$backup/"; done
rollback(){
 trap - ERR
 for bin in "${bins[@]}"; do install -m755 "$backup/$bin" "$opt/$bin.old"; mv "$opt/$bin.old" "$opt/$bin"; done
 "$opt/cli" restart || true
 status "Échec, exécutables restaurés depuis $backup"
 exit 1
}
trap rollback ERR
for bin in "${bins[@]}"; do install -m755 "avenziaweb-$bin-linux-amd64" "$opt/$bin.new"; mv "$opt/$bin.new" "$opt/$bin"; done
"$opt/cli" restart
if [[ -f $opt/panel ]]; then curl --retry 6 --retry-connrefused -fsS "http://127.0.0.1:$(cat "$opt/panel.port")/api/v1/health"; fi
if [[ -f $opt/agent ]]; then curl --retry 6 --retry-connrefused -kfsS "https://127.0.0.1:$(cat "$opt/agent.port")/health"; fi
status "Version $version installée"


