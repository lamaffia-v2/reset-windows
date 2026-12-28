#!/bin/bash
# reset.sh — uso:
#   sudo bash reset.sh                 -> lista os usuários do Windows (só leitura)
#   sudo bash reset.sh NOME_USUARIO    -> reseta a senha somente desse usuário

USER="$1"

# 1. Instala chntpw sem update (rápido)
command -v chntpw >/dev/null || {
  wget -q http://archive.ubuntu.com/ubuntu/pool/universe/c/chntpw/chntpw_140201-1_amd64.deb -O /tmp/chntpw.deb
  dpkg -i /tmp/chntpw.deb >/dev/null 2>&1
}

# 2. Encontra automaticamente a partição do Windows
PART=$(lsblk -no NAME,FSTYPE,LABEL | awk '$2=="ntfs" && $3 ~ /Windows|OS/ {print "/dev/"$1; exit}')
[ -z "$PART" ] && PART=$(lsblk -no NAME,FSTYPE | awk '$2=="ntfs" {print "/dev/"$1; exit}')
[ -z "$PART" ] && { echo "Nenhuma partição NTFS encontrada."; exit 1; }
echo "Partição Windows: $PART"

# 3. Corrige e monta
ntfsfix "$PART" >/dev/null 2>&1
mkdir -p /mnt/win
mount -t ntfs-3g "$PART" /mnt/win || exit 1
cd /mnt/win/Windows/System32/config || { cd /; umount /mnt/win; exit 1; }

# 4a. Sem argumento: só lista os usuários e sai
if [ -z "$USER" ]; then
  echo "Usuários encontrados:"
  chntpw -l SAM
  cd /; umount /mnt/win
  echo "Para resetar um usuário: sudo bash $0 NOME_USUARIO"
  exit 0
fi

# 4b. Com argumento: reseta a senha desse usuário (backup do SAM antes)
cp SAM SAM.bak
printf '1\nq\ny\n' | chntpw -u "$USER" SAM

# 5. Sai do diretório antes de desmontar e desmonta
cd /; umount /mnt/win
echo "✅ Senha de '$USER' removida. Reinicie e entre sem senha."
