#!/bin/bash
# reset-win-pass.sh — uso: sudo bash reset-win-pass.sh NOME_USUARIO

USER="$1"
[ -z "$USER" ] && { echo "Uso: sudo bash $0 NOME_USUARIO"; exit 1; }

# 1. Instala chntpw sem update (rápido)
command -v chntpw >/dev/null || {
  wget -q http://archive.ubuntu.com/ubuntu/pool/universe/c/chntpw/chntpw_140201-1_amd64.deb -O /tmp/chntpw.deb
  dpkg -i /tmp/chntpw.deb >/dev/null 2>&1
}

# 2. Encontra automaticamente a partição do Windows
PART=$(lsblk -no NAME,FSTYPE,LABEL | awk '$2=="ntfs" && $3 ~ /Windows|OS/ {print "/dev/"$1; exit}')
[ -z "$PART" ] && PART=$(lsblk -no NAME,FSTYPE | awk '$2=="ntfs" {print "/dev/"$1; exit}')
echo "Partição Windows: $PART"

# 3. Corrige e monta
ntfsfix "$PART" >/dev/null 2>&1
mkdir -p /mnt/win
mount -t ntfs-3g "$PART" /mnt/win

# 4. Reseta a senha automaticamente (sem menu interativo)
cd /mnt/win/Windows/System32/config || exit 1
cp SAM SAM.bak
printf '1\nq\ny\n' | chntpw -u "$USER" SAM

# 5. Desmonta e sai
umount /mnt/win
echo "✅ Senha de '$USER' removida. Reinicie e entre sem senha."
