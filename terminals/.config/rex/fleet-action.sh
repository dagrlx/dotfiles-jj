#!/bin/sh
# Actualiza o reinicia el servidor de Rex en los equipos que abre el panel "Equipos".
# Uso: fleet-action.sh update|restart etiqueta=destino_ssh ...   (la Mac es mac=-)
# FLEET_DRY=1 muestra lo que haría sin ejecutar nada.

ACTION=$1
shift
CHANNEL=preview

REX=$(command -v rex) || REX="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"

# Lo que corre dentro de Rex y se cortaría. tuios va en su propio servicio.
LIST_AGENTS='ps -u "$(id -un)" -o pid=,etime=,args= | grep -E "(^| |/)(claude|codex)( |$)" | grep -v -e app-server -e "grep " | cut -c1-110'

REMOTE_SHOW='R=$(command -v rex || echo "$HOME/.local/bin/rex")
printf "  instalada:   "; "$R" version | head -1
printf "  en servicio: "; "$R" server status | sed -n "s/^version: //p"'

REMOTE_UPDATE='set -e
if dpkg -s rex >/dev/null 2>&1; then
  sudo apt-get update
  sudo apt-get install --only-upgrade rex
elif [ -x "$HOME/.local/bin/rex" ]; then
  curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh -s -- --user --channel '"$CHANNEL"'
else
  echo "No sé cómo se instaló Rex aquí; no toco nada."; exit 1
fi
systemctl --user restart rex.service
sleep 3'

REMOTE_RESTART='set -e
systemctl --user restart rex.service
sleep 3'

case $ACTION in
  update) VERB="Actualizar y reiniciar" REMOTE=$REMOTE_UPDATE ;;
  restart) VERB="Reiniciar" REMOTE=$REMOTE_RESTART ;;
  *) echo "acción desconocida: $ACTION"; exit 2 ;;
esac

finish() {
  printf '\nPulsa Enter para cerrar. '
  read -r _
  exit "$1"
}

echo "$VERB el servidor de Rex en:"
for item in "$@"; do
  label=${item%%=*} target=${item#*=}
  printf '\n== %s\n' "$label"
  if [ "$target" = - ]; then
    echo "  (esta Mac: se cortan TODAS las sesiones locales, incluida la de este panel)"
    sh -c "$LIST_AGENTS"
  else
    agents=$(ssh -o BatchMode=yes -o ConnectTimeout=6 "$target" "$LIST_AGENTS")
    echo "${agents:-  sin claude ni codex corriendo}"
  fi
done

printf '\nSe cierran los programas abiertos dentro de Rex en esos equipos. ¿Seguir? [s/N] '
read -r answer
case $answer in
  s | S) ;;
  *) echo "Cancelado, no se cambió nada."; finish 0 ;;
esac

failed=0
mac=
for item in "$@"; do
  label=${item%%=*} target=${item#*=}
  if [ "$target" = - ]; then
    mac=1 # se deja para el final porque corta esta terminal
    continue
  fi
  printf '\n== %s\n' "$label"
  if [ -n "$FLEET_DRY" ]; then
    printf '  [simulado] ssh -t %s:\n%s\n' "$target" "$REMOTE"
    continue
  fi
  if ssh -t "$target" "$REMOTE"; then
    ssh -o BatchMode=yes "$target" "$REMOTE_SHOW"
  else
    echo "  FALLÓ en $label"
    failed=1
  fi
done

if [ -n "$mac" ]; then
  printf '\n== mac\n'
  if [ "$ACTION" = update ]; then
    echo "  El servidor de la Mac lo gestiona la app: Settings → Server → Update Server…"
  elif [ -n "$FLEET_DRY" ]; then
    echo "  [simulado] rex do client.server.restart"
  else
    client=$("$REX" client ls --json | jq -r '[.clients[] | select(.info.kind == "app" and .info.name == "Rex" and .info.platform == "macos") | .client_id] | first // empty')
    echo "  La app te pedirá confirmar el reinicio."
    "$REX" ${client:+-C "$client"} do client.server.restart || failed=1
  fi
fi

finish $failed
