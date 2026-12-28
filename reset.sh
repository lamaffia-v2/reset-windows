#!/bin/bash
# reset.sh — uso:
#   sudo bash reset.sh                 -> lista os usuários do Windows (só leitura)
#   sudo bash reset.sh NOME_USUARIO    -> reseta a senha somente desse usuário

USER="$1"
step() { echo; echo "[passo] $*"; }

# 1. Instala chntpw (com timeout para não travar sem internet)
step "1/5 verificando chntpw"
if ! command -v chntpw >/dev/null; then
  timeout 60 wget -q http://archive.ubuntu.com/ubuntu/pool/universe/c/chntpw/chntpw_140201-1_amd64.deb -O /tmp/chntpw.deb \
    || { echo "FALHA: download do chntpw (sem internet ou timeout)"; exit 1; }
  dpkg -i /tmp/chntpw.deb || { echo "FALHA: instalação do chntpw"; exit 1; }
fi
command -v chntpw >/dev/null || { echo "FALHA: chntpw não instalado"; exit 1; }

# 2. Encontra a partição do Windows
step "2/5 procurando partição NTFS"
PART=$(lsblk -no NAME,FSTYPE,LABEL | awk '$2=="ntfs" && $3 ~ /Windows|OS/ {print "/dev/"$1; exit}')
[ -z "$PART" ] && PART=$(lsblk -no NAME,FSTYPE | awk '$2=="ntfs" {print "/dev/"$1; exit}')
[ -z "$PART" ] && { echo "FALHA: nenhuma partição NTFS encontrada"; lsblk -f; exit 1; }
echo "Partição Windows: $PART"

# 3. Corrige e monta (timeout: ntfs-3g pode travar se o Windows estiver em hibernação)
step "3/5 ntfsfix e montagem"
timeout 60 ntfsfix "$PART" || echo "aviso: ntfsfix retornou erro, tentando montar mesmo assim"
mkdir -p /mnt/win
timeout 60 mount -t ntfs-3g "$PART" /mnt/win \
  || { echo "FALHA: não consegui montar $PART (Windows hibernado? Desligue pelo Windows com Desligar, sem Hibernar)"; exit 1; }

cd /mnt/win/Windows/System32/config || { echo "FALHA: pasta config do Windows não encontrada"; cd /; umount /mnt/win; exit 1; }

# 4a. Sem argumento: lista os usuários e sai
if [ -z "$USER" ]; then
  step "4/5 listando usuários"
  timeout 30 chntpw -l SAM
  cd /; umount /mnt/win
  echo
  echo "Para resetar um usuário: sudo bash $0 NOME_USUARIO"
  exit 0
fi

# 4b. Com argumento: reseta a senha desse usuário (backup do SAM antes)
step "4/5 resetando senha de '$USER' (backup em SAM.bak)"
cp SAM SAM.bak
printf '1\nq\ny\n' | timeout 30 chntpw -u "$USER" SAM

# 5. Sai do diretório e desmonta
step "5/5 desmontando"
cd /; umount /mnt/win
echo "✅ Senha de '$USER' removida. Reinicie e entre sem senha."
