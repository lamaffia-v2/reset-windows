#!/bin/bash
# reset.sh — uso:
#   sudo bash reset.sh                 -> lista os usuários do Windows (só leitura)
#   sudo bash reset.sh NOME_USUARIO    -> reseta a senha somente desse usuário
# Log completo em: /var/log/reset-win.log

USER="$1"
LOG=/var/log/reset-win.log

# Reexecuta este script dentro de um pipe: toda a saída vai para a tela e para o log, com hora em cada linha
if [ -z "$RESET_WIN_LOGGED" ]; then
  export RESET_WIN_LOGGED=1
  bash "$0" "$@" 2>&1 | while IFS= read -r line; do printf '%s %s\n' "$(date '+%H:%M:%S')" "$line" | tee -a "$LOG"; done
  exit "${PIPESTATUS[0]}"
fi

echo "===== início: $(date '+%d/%m/%Y %H:%M:%S') | argumento: '${USER:-<nenhum, só listar>}' ====="

STEP_START=$(date +%s)
step() {
  local now=$(date +%s)
  [ -n "$CURRENT_STEP" ] && echo "[tempo] $CURRENT_STEP levou $((now - STEP_START))s"
  CURRENT_STEP="$*"
  STEP_START=$now
  echo
  echo "[passo] $*"
}
fail() {
  echo "FALHA em '$CURRENT_STEP': $*"
  echo "Log salvo em $LOG"
  exit 1
}

# 1. Instala chntpw (com timeout para não travar sem internet)
step "1/5 verificando chntpw"
if ! command -v chntpw >/dev/null; then
  echo "chntpw não instalado, baixando..."
  timeout 60 wget -v http://archive.ubuntu.com/ubuntu/pool/universe/c/chntpw/chntpw_140201-1_amd64.deb -O /tmp/chntpw.deb \
    || fail "download do chntpw (sem internet ou timeout de 60s)"
  dpkg -i /tmp/chntpw.deb || fail "instalação do chntpw (dpkg)"
fi
command -v chntpw >/dev/null || fail "chntpw continua não instalado"
echo "chntpw ok: $(command -v chntpw)"

# 2. Encontra a partição do Windows
step "2/5 procurando partição NTFS"
lsblk -f
PART=$(lsblk -no NAME,FSTYPE,LABEL | awk '$2=="ntfs" && $3 ~ /Windows|OS/ {print "/dev/"$1; exit}')
[ -z "$PART" ] && PART=$(lsblk -no NAME,FSTYPE | awk '$2=="ntfs" {print "/dev/"$1; exit}')
[ -z "$PART" ] && fail "nenhuma partição NTFS encontrada (veja a lista acima)"
echo "Partição Windows escolhida: $PART"

# 3. Corrige e monta (timeout: ntfs-3g pode travar se o Windows estiver em hibernação)
step "3/5 ntfsfix e montagem"
timeout 60 ntfsfix "$PART"; echo "ntfsfix saiu com código $?"
mkdir -p /mnt/win
timeout 60 mount -t ntfs-3g "$PART" /mnt/win \
  || fail "montagem de $PART (Windows hibernado? Desligue pelo Windows com Desligar, sem Hibernar)"
echo "montado em /mnt/win"

cd /mnt/win/Windows/System32/config || { cd /; umount /mnt/win; fail "pasta config do Windows não encontrada"; }
ls -la SAM || fail "arquivo SAM não existe nessa partição"

# 4a. Sem argumento: lista os usuários e sai
if [ -z "$USER" ]; then
  step "4/5 listando usuários"
  timeout 30 chntpw -l SAM; echo "chntpw -l saiu com código $?"
  cd /; umount /mnt/win
  echo
  echo "Para resetar um usuário: sudo bash $0 NOME_USUARIO"
  echo "===== fim: $(date '+%H:%M:%S') ====="
  exit 0
fi

# 4b. Com argumento: reseta a senha desse usuário (backup do SAM antes)
step "4/5 resetando senha de '$USER' (backup em SAM.bak)"
cp SAM SAM.bak || fail "backup do SAM"
printf '1\nq\ny\n' | timeout 30 chntpw -u "$USER" SAM; echo "chntpw -u saiu com código $?"

# 5. Sai do diretório e desmonta
step "5/5 desmontando"
cd /; umount /mnt/win || fail "desmontagem de /mnt/win"
echo "✅ Senha de '$USER' removida. Reinicie e entre sem senha."
echo "===== fim: $(date '+%H:%M:%S') | log em $LOG ====="
