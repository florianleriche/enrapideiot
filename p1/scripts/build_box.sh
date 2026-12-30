#!/bin/sh
# Construit une box Vagrant VirtualBox ARM64 à partir de l'image officielle
# publiée par Rocky Linux. Leur OVF est générique (x86), VirtualBox sur
# Apple Silicon refuse donc de la démarrer telle quelle : on recrée une VM
# ARM autour du disque officiel, puis on la package avec `vagrant package`.
#
# À lancer sur l'hôte, depuis n'importe où : sh scripts/build_box.sh
set -eu

SRC_URL="https://dl.rockylinux.org/pub/rocky/10/images/aarch64/Rocky-10-Vagrant-Vbox-10.3-20261112.0.aarch64.vagrant.virtualbox.box"
SRC_SHA256="45e2d5041e7207e477dc104fb20d164568b40996a4f432b0a56b32ff8f315837"
BOX_NAME="rockylinux-10.3-arm64"

CACHE_DIR="${HOME}/.cache/iot-box"
OUT_BOX="${CACHE_DIR}/${BOX_NAME}.box"
WORK_DIR="${CACHE_DIR}/work"
VM_NAME="${BOX_NAME}-build"

# Sur un hôte x86_64 le Vagrantfile utilise directement la box officielle.
if [ "$(uname -m)" = "x86_64" ]; then
    echo "Hôte x86_64 : box officielle utilisée directement, rien à construire."
    exit 0
fi

if vagrant box list | grep -q "^${BOX_NAME} "; then
    echo "Box ${BOX_NAME} déjà installée, rien à faire."
    exit 0
fi

mkdir -p "$CACHE_DIR"
SRC_BOX="${CACHE_DIR}/$(basename "$SRC_URL")"

if [ ! -f "$SRC_BOX" ]; then
    echo "==> Téléchargement de l'image officielle Rocky Linux"
    curl -fL -o "${SRC_BOX}.part" "$SRC_URL"
    mv "${SRC_BOX}.part" "$SRC_BOX"
fi

echo "==> Vérification du SHA256"
echo "${SRC_SHA256}  ${SRC_BOX}" | shasum -a 256 -c -

cleanup() {
    VBoxManage unregistervm "$VM_NAME" --delete >/dev/null 2>&1 || true
    rm -rf "$WORK_DIR"
}
trap cleanup EXIT
cleanup
mkdir -p "$WORK_DIR"
tar -xf "$SRC_BOX" -C "$WORK_DIR" box.vmdk

echo "==> Création d'une VM VirtualBox ARM autour du disque officiel"
VBoxManage clonemedium disk "${WORK_DIR}/box.vmdk" "${WORK_DIR}/disk.vdi" --format VDI >/dev/null
VBoxManage closemedium disk "${WORK_DIR}/box.vmdk" >/dev/null 2>&1 || true
rm -f "${WORK_DIR}/box.vmdk"

VBoxManage createvm --name "$VM_NAME" --platform-architecture arm \
    --ostype RedHat10_arm64 --basefolder "$WORK_DIR" --register >/dev/null
VBoxManage modifyvm "$VM_NAME" --firmware efi --cpus 1 --memory 1024 \
    --nic1 nat --nictype1 82540EM --audio-enabled off --usb-xhci on \
    --graphicscontroller qemuramfb --vram 33 \
    --mouse usb --keyboard usb
VBoxManage storagectl "$VM_NAME" --name "VirtIO Controller" --add virtio
VBoxManage storageattach "$VM_NAME" --storagectl "VirtIO Controller" \
    --port 0 --device 0 --type hdd --medium "${WORK_DIR}/disk.vdi"

echo "==> Packaging de la box"
rm -f "$OUT_BOX"
vagrant package --base "$VM_NAME" --output "$OUT_BOX"

echo "==> Ajout de la box à Vagrant"
vagrant box add --force --name "$BOX_NAME" "$OUT_BOX"

echo "Box ${BOX_NAME} prête."
