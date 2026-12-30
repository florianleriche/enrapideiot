#!/bin/sh
set -eu

: "${K3S_TOKEN:?K3S_TOKEN manquant (fourni par le Vagrantfile)}"
: "${SERVER_IP:?SERVER_IP manquant (fourni par le Vagrantfile)}"

hostnamectl set-hostname flericheS

# K3s gère lui-même ses règles iptables ; firewalld les casse.
systemctl disable --now firewalld 2>/dev/null || true

# Interface portant l'IP privée (et non la NAT de Vagrant) pour flannel.
IFACE="$(ip -o -4 addr show | awk -v ip="$SERVER_IP" '$4 ~ "^"ip"/" {print $2}')"

if ! command -v k3s >/dev/null 2>&1; then
    curl -sfL https://get.k3s.io | \
        INSTALL_K3S_VERSION="v1.36.5+k3s1" \
        K3S_TOKEN="$K3S_TOKEN" \
        sh -s - server \
        --node-ip "$SERVER_IP" \
        --flannel-iface "$IFACE" \
        --write-kubeconfig-mode 644
fi

systemctl enable k3s
systemctl restart k3s
