#!/usr/bin/env bash
# Prepares a fresh Ubuntu LTS VM. Run as root, from a copy of this directory on the VM:
#   bash setup-vm.sh staging|production
# Safe to run again: it refreshes the config files but keeps .env, secrets and data.
set -euo pipefail

MODE=${1:-}
[[ $MODE == staging || $MODE == production ]] || { echo "Usage: $0 staging|production" >&2; exit 1; }
[[ $EUID -eq 0 ]] || { echo 'Run as root.' >&2; exit 1; }

SRC=$(cd "$(dirname "$0")" && pwd)
APP=/srv/wir
export DEBIAN_FRONTEND=noninteractive

echo '== Packages'
apt-get update
apt-get -y upgrade
# Docker comes from Ubuntu's own packages, so automatic updates cover it as well.
apt-get install -y docker.io docker-compose-v2 ufw unattended-upgrades rsync

echo '== Automatic security updates, with a reboot at 03:30 UTC when one is needed'
cat > /etc/apt/apt.conf.d/52wir <<'CONF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
Unattended-Upgrade::Automatic-Reboot "true";
Unattended-Upgrade::Automatic-Reboot-Time "03:30";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
CONF

echo '== Swap'
if [[ -z $(swapon --show) ]]; then
  fallocate -l 2G /swapfile
  chmod 600 /swapfile
  mkswap /swapfile
  swapon /swapfile
  grep -q '^/swapfile ' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo '== User "wir"'
# Being in the docker group is as powerful as root: protect this user's SSH keys accordingly.
id wir &>/dev/null || useradd --create-home --shell /bin/bash wir
usermod -aG docker wir
if [[ -s /root/.ssh/authorized_keys && ! -e /home/wir/.ssh/authorized_keys ]]; then
  install -d -m 700 -o wir -g wir /home/wir/.ssh
  install -m 600 -o wir -g wir /root/.ssh/authorized_keys /home/wir/.ssh/authorized_keys
fi

echo '== SSH: keys only'
if [[ -s /home/wir/.ssh/authorized_keys ]]; then
  # sshd keeps the first value it reads, hence the 00- prefix.
  printf 'PasswordAuthentication no\nPermitRootLogin prohibit-password\n' > /etc/ssh/sshd_config.d/00-wir.conf
  systemctl reload ssh 2>/dev/null || true # not running yet with socket activation
else
  echo 'WARNING: no SSH key found, so password login was left as it is.' >&2
fi

echo '== Firewall'
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443
ufw --force enable

echo "== $APP"
install -d -o wir -g wir "$APP" "$APP/caddy" "$APP/data" "$APP"/data/{static,static/audio,static/rss,images-cache,site,map}
install -d -m 700 -o wir -g wir "$APP/secrets"
install -m 644 -o wir -g wir "$SRC/compose.yaml" "$APP/"
install -m 755 -o wir -g wir "$SRC/deploy.sh" "$APP/"
install -m 644 -o wir -g wir "$SRC/caddy/common.caddy" "$APP/caddy/"
install -m 644 -o wir -g wir "$SRC/caddy/Caddyfile.$MODE" "$APP/caddy/Caddyfile"
if [[ ! -e $APP/.env ]]; then
  sed -e "s/^WIR_UID=.*/WIR_UID=$(id -u wir)/" -e "s/^WIR_GID=.*/WIR_GID=$(id -g wir)/" \
    "$SRC/env.example" > "$APP/.env"
  chown wir:wir "$APP/.env"
  chmod 644 "$APP/.env"
fi

systemctl enable --now docker
echo "Done: this VM is ready for $MODE. Next: copy the secret and data, then deploy (see README.md)."
