#!/usr/bin/env bash
source /opt/bytebite/bin/lib.sh

python3 -m venv /opt/oci-cli
/opt/oci-cli/bin/pip install --quiet --upgrade pip oci-cli

# The volume attachment is created after the instance boots, so cloud-init has to wait for it.
for _ in $(seq 1 120); do
  [ -e "$DATA_DEVICE" ] && break
  sleep 5
done
[ -e "$DATA_DEVICE" ] || { echo "data volume never attached" >&2; exit 1; }

blkid "$DATA_DEVICE" >/dev/null || mkfs.ext4 -L bytebite-data "$DATA_DEVICE"
mkdir -p "$DATA_DIR"
grep -q "LABEL=bytebite-data" /etc/fstab || echo "LABEL=bytebite-data $DATA_DIR ext4 defaults,_netdev,nofail 0 2" >> /etc/fstab
systemctl daemon-reload
mountpoint -q "$DATA_DIR" || mount "$DATA_DIR"

mkdir -p "$DATA_DIR"/{postgres,photos,export,caddy/data,caddy/config}
chown 1000:1000 "$DATA_DIR"/photos "$DATA_DIR"/export

# Oracle's Ubuntu image rejects everything but SSH in iptables; open the web ports ahead of that REJECT.
webRule="-A INPUT -p tcp -m multiport --dports 80,443 -m state --state NEW -j ACCEPT"
if ! grep -qF -- "$webRule" /etc/iptables/rules.v4; then
  sed -i "0,/^-A INPUT -j REJECT/s//${webRule}\n&/" /etc/iptables/rules.v4
  iptables -I INPUT -p tcp -m multiport --dports 80,443 -m state --state NEW -j ACCEPT
fi

systemctl try-reload-or-restart ssh
systemctl enable fail2ban
systemctl restart fail2ban
systemctl enable --now bytebite-duckdns.timer bytebite.service bytebite-backup.timer
