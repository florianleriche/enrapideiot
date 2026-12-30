#!/bin/sh
set -eu

: "${K3S_TOKEN:?K3S_TOKEN manquant (fourni par le Vagrantfile)}"
: "${SERVER_IP:?SERVER_IP manquant (fourni par le Vagrantfile)}"
: "${WORKER_IP:?WORKER_IP manquant (fourni par le Vagrantfile)}"

hostnamectl set-hostname flericheSW

# K3s gère lui-même ses règles iptables ; firewalld les casse.
systemctl disable --now firewalld 2>/dev/null || true

# Interface portant l'IP privée (et non la NAT de Vagrant) pour flannel.
IFACE="$(ip -o -4 addr show | awk -v ip="$WORKER_IP" '$4 ~ "^"ip"/" {print $2}')"

# Attendre que l'API du serveur réponde avant de joindre le cluster.
i=0
until curl -sk "https://${SERVER_IP}:6443/ping" >/dev/null 2>&1; do
    i=$((i + 1))
    if [ "$i" -ge 60 ]; then
        echo "ERREUR : le serveur K3s ${SERVER_IP} ne répond pas." >&2
        exit 1
    fi
    sleep 5
done

if ! command -v k3s >/dev/null 2>&1; then
    curl -sfL https://get.k3s.io | \
        INSTALL_K3S_VERSION="v1.36.5+k3s1" \
        K3S_URL="https://${SERVER_IP}:6443" \
        K3S_TOKEN="$K3S_TOKEN" \
        sh -s - agent \
        --node-ip "$WORKER_IP" \
        --flannel-iface "$IFACE"
fi

systemctl enable k3s-agent
systemctl restart k3s-agent
