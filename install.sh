#!/bin/bash
set -Eeuo pipefail
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
role=panel
version=0.0.1-alpha
opt=/opt/avenziaweb
etc=/etc/avenziaweb
var=/var/lib/avenziaweb
unit=avenziaweb-$role
service=/etc/systemd/system/$unit.service
user=avenziaweb
port=${PANEL_PORT:-9080}
if [[ $role == agent ]]; then user=aw-agent; port=${AGENT_PORT:-9443}; fi
die(){ echo "AvenziaWeb : $*" >&2; exit 1; }
[[ $EUID == 0 ]] || die 'Exécuter en root'
source /etc/os-release
[[ $ID == debian && $VERSION_ID == 12 && $(dpkg --print-architecture) == amd64 ]] || die 'Debian 12 amd64 requis'
[[ $port =~ ^[1-9][0-9]{3,4}$ && $port -ge 1024 && $port -le 65535 ]] || die 'Port invalide'
for tool in systemctl openssl curl sha256sum ss flock; do command -v "$tool" >/dev/null || die "Installer $tool (iproute2 pour ss)"; done
exec 9>/run/avenziaweb.lock
flock -n 9 || die 'Opération en cours'
systemctl list-units --type=service --state=running --no-pager
ss -lnt
for dir in /etc/{nginx,apache2,caddy,pterodactyl,mysql,postgresql}; do if [[ -d $dir ]]; then echo "Configuration conservée : $dir"; fi; done
if [[ -f $service ]]; then
 grep -Fxq "ExecStart=$opt/$role" "$service" && [[ -f $opt/$role.port ]] || die 'Service existant inconnu'
 port=$(cat "$opt/$role.port")
else
 [[ -z $(ss -H -ltn "sport = :$port") ]] || die "Port $port occupé, choisir PANEL_PORT ou AGENT_PORT"
 [[ ! -e $opt/$role && ! -e $var/$role ]] || die 'Installation partielle, inspecter les fichiers existants'
fi
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
trap 'echo "Échec ligne $LINENO, contrôler journalctl -u $unit et les prérequis. Données conservées." >&2' ERR
base=https://github.com/AvenziaWeb/AvenziaWeb-Releases/releases/download/v$version
fetch(){
 if [[ -n ${AW_LOCAL:-} ]]; then cp "$AW_LOCAL/$1" "$tmp/$1"; else curl --proto '=https' --proto-redir '=https' -fsSL "$base/$1" -o "$tmp/$1"; fi
}
cat >"$tmp/pub" <<'KEY'
-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEAoJVzzqi9iN9Ry/rIv/uN
put9x9txCUvANyrX1o3WA7z9igwmgKod8nBqu1/a5WUbQf1dtekpvDzK5Zd/1RYh
TroYcmDcuuEO9wwVRL+Ei4jorGJrh+9GcnorsAbsSbhf6lRVKvKHOsDhqNzXHq6l
cBY0jxw+GfLG3Pl9GFCLWRTiL5fb8pm0sgcmHfsPOaS/0SKCFK1gNssPq5r5Dzw4
JQ8GlunB7sCsVVpVFgpe7lcvQvSOtH9LAMnEkGUlPUBz/AqoLmkJpEqi7KPMVtyX
IsZ32ee4X/Hna907unSlB15slOUyyw3whIt/jfwXBND9yOZzfDBGpcaBg81iFpHP
cWqG1mZfTJVDnkn/NKJFdkEYUAarXj0KY8nWyW+MATsOm8Cc6PSuqIfTiXEInmgH
S5E0g5GRnu9KLI1rh/cZLn4AmAUP1r6TZZwUQ6wGBum2KnVwVH75LAxX2CqtGetE
2abOcLGDjZtsgqF1rUmTt9zwT+FZWSDhutrkbGTVhaVVAgMBAAE=
-----END PUBLIC KEY-----
KEY
fetch checksums.sha256
fetch checksums.sha256.sig
openssl dgst -sha256 -verify "$tmp/pub" -signature "$tmp/checksums.sha256.sig" "$tmp/checksums.sha256"
verify(){
 fetch "$1"
 (cd "$tmp"; awk -v file="$1" '$2==file' checksums.sha256 | sha256sum -c -)
}
verify VERSION
[[ $(cat "$tmp/VERSION") == "$version" ]] || die 'Version inattendue'
verify avenziaweb-$role-linux-amd64
verify avenziaweb-cli-linux-amd64
verify update.sh
if [[ -f $service ]]; then
 systemctl start "$unit"
 systemctl is-active "$unit"
 echo 'Déjà installé. Utiliser avenziaweb update pour changer de version.'
 exit 0
fi
if [[ -e /usr/local/bin/avenziaweb && $(readlink -f /usr/local/bin/avenziaweb) != "$opt/cli" ]]; then die 'Commande avenziaweb déjà utilisée'; fi
[[ ! -e $etc/$role.env ]] || die 'Fichier de configuration préexistant, vérifier avant installation'
if [[ -f $opt/release.pem ]]; then cmp -s "$opt/release.pem" "$tmp/pub" || die 'Clé de distribution différente'; fi
if getent passwd "$user" >/dev/null; then die "Compte système $user déjà présent, vérifier avant installation"; fi
if [[ $role == panel ]]; then
 if ! command -v pg_isready >/dev/null; then apt-get update; apt-get install -y --no-remove postgresql; fi
 pg_isready -h /var/run/postgresql || die 'Démarrer PostgreSQL local ou configurer manuellement'
 if runuser -u postgres -- psql -Atqc "SELECT 1 FROM pg_roles WHERE rolname='avenziaweb' UNION SELECT 1 FROM pg_database WHERE datname='avenziaweb'" | grep -q 1; then die 'Rôle ou base avenziaweb préexistant, aucune réinitialisation'; fi
else
 if ! command -v docker >/dev/null; then apt-get update; apt-get install -y --no-remove docker.io; fi
 docker info >/dev/null || die 'Démarrer Docker'
 docker pull nginx:stable-alpine
 docker pull mariadb:11.4
 docker build -t aw-php:8.3 - <<'PHP'
FROM php:8.3-fpm-alpine
RUN docker-php-ext-install mysqli pdo_mysql
PHP
fi
useradd --system --user-group --home-dir "$var/$role" --shell /usr/sbin/nologin "$user"
install -d -m755 "$opt" "$etc" "$var" /var/log/avenziaweb
install -d -m750 -o "$user" -g "$user" "$var/$role"
for bin in "$role" cli; do
 if [[ ! -f $opt/$bin ]]; then install -m755 "$tmp/avenziaweb-$bin-linux-amd64" "$opt/$bin"; fi
done
if [[ ! -e /usr/local/bin/avenziaweb ]]; then ln -s "$opt/cli" /usr/local/bin/avenziaweb; fi
install -m755 "$tmp/update.sh" "$opt/update.sh"
install -m644 "$tmp/pub" "$opt/release.pem"
echo "$port" >"$opt/$role.port"
extra=''
if [[ $role == panel ]]; then
 runuser -u postgres -- createuser --no-createdb --no-createrole --no-superuser avenziaweb
 runuser -u postgres -- createdb -O avenziaweb avenziaweb
 echo "LISTEN=127.0.0.1:$port" >"$etc/panel.env"
 extra='Environment="DATABASE_URL=host=/var/run/postgresql dbname=avenziaweb sslmode=disable"'
 cat >/etc/systemd/system/avenziaweb-update.path <<EOF
[Path]
PathExists=$var/panel/update.request
[Install]
WantedBy=multi-user.target
EOF
 cat >/etc/systemd/system/avenziaweb-update.service <<EOF
[Service]
Type=oneshot
ExecStart=/bin/bash $opt/update.sh request
EOF
else
 usermod -aG docker "$user"
 install -d -m755 -o "$user" -g "$user" "$var/agent/proxy"
 chmod 751 "$var/agent"
 if [[ ! -e $etc/agent.key && ! -e $etc/agent.crt ]]; then
 openssl req -x509 -newkey rsa:3072 -nodes -days 730 -subj /CN=avenziaweb-agent -keyout "$etc/agent.key" -out "$etc/agent.crt"
 fi
 chgrp aw-agent "$etc/agent.key"
 chmod 640 "$etc/agent.key"
 echo "LISTEN=:$port" >"$etc/agent.env"
 echo 'CADDY=0' >>"$etc/agent.env"
fi
cat >"$service" <<EOF
[Unit]
Description=AvenziaWeb $role
After=network-online.target docker.service postgresql.service
[Service]
User=$user
Group=$user
WorkingDirectory=$var/$role
EnvironmentFile=$etc/$role.env
$extra
ExecStart=$opt/$role
Restart=on-failure
RestartSec=4
NoNewPrivileges=yes
PrivateTmp=yes
ProtectHome=yes
ProtectSystem=strict
ReadWritePaths=$var/$role
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now "$unit"
if [[ $role == panel ]]; then
 systemctl enable --now avenziaweb-update.path
 curl -fsS --retry 10 --retry-connrefused "http://127.0.0.1:$port/api/v1/health"
 echo "URL via tunnel SSH : http://127.0.0.1:$port"
 echo "Jeton d'activation unique :"
 /usr/local/bin/avenziaweb activation regenerate
else
 curl -kfsS --retry 10 --retry-connrefused "https://127.0.0.1:$port/health"
 echo "Agent TLS port $port. Générer la commande dans Nodes."
fi
logger -t avenziaweb "Installation $role $version"


