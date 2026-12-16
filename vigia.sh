#!/usr/bin/env bash
# Confere, de fora da VPS, que o lab e a monitoria estão de pé. Sai com 1 se algo falhou.
# O log do Actions é público: nenhum endereço privado aparece nele (vêm de segredos e são
# mascarados). Os detalhes, com os nomes, vão só para $RESULTADO, que o aviso manda ao Telegram.
#
# Variáveis (segredos do repo, ver README):
#   VIGIA_IP_TAILNET  IP da VPS na tailnet
#   VIGIA_PRIVADOS    hosts privados, separados por espaço (precisam responder abaixo de 500)
#   VIGIA_SAUDE       host da monitoria, cujo /saude precisa dizer ok
#   TAILNET=1         o runner entrou na tailnet (senão só os sites públicos são conferidos)
set -uo pipefail
RESULTADO=${RESULTADO:-resultado.txt}
: > "$RESULTADO"
falhas=0

mascarar() { [ -n "${GITHUB_ACTIONS:-}" ] && [ -n "$1" ] && echo "::add-mask::$1"; return 0; }
mascarar "${VIGIA_IP_TAILNET:-}"
mascarar "${VIGIA_SAUDE:-}"
for h in ${VIGIA_PRIVADOS:-}; do mascarar "$h"; done

falhou() {  # $1 = texto para o log (sem nomes), $2 = detalhe para o Telegram
  echo "FALHA $1"
  echo "• $2" >> "$RESULTADO"
  falhas=$((falhas + 1))
}

# Sites públicos: se todos caem juntos, a VPS ou o proxy caiu.
for url in https://portfolio.ssdvdlab.tech/ https://vitrinejadigital.com.br/; do
  codigo=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 --retry 2 --retry-delay 5 "$url")
  if [[ "$codigo" =~ ^2 ]]; then echo "ok    $url ($codigo)"; else falhou "$url ($codigo)" "$url respondeu $codigo"; fi
done

if [ "${TAILNET:-0}" = 1 ]; then
  : "${VIGIA_IP_TAILNET:?falta o segredo VIGIA_IP_TAILNET}"
  # Apps privados: de dentro da VPS o tailscale-only responde 403 antes de chegar ao app, e um
  # 504 atrás dele passaria despercebido. Daqui (tailnet) a resposta é a do app.
  n=0
  for host in ${VIGIA_PRIVADOS:-}; do
    n=$((n + 1))
    codigo=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 --retry 2 --retry-delay 5 \
      --resolve "$host:443:$VIGIA_IP_TAILNET" "https://$host/")
    if [ "$codigo" != 000 ] && [ "$codigo" -lt 500 ]; then
      echo "ok    privado #$n ($codigo)"
    else
      falhou "privado #$n ($codigo)" "https://$host/ respondeu $codigo"
    fi
  done

  # A própria monitoria: Prometheus, Alertmanager, Loki, Grafana e o alerta Watchdog.
  if [ -n "${VIGIA_SAUDE:-}" ]; then
    corpo=$(curl -s --max-time 20 --retry 2 --retry-delay 5 -w '\n%{http_code}' \
      --resolve "$VIGIA_SAUDE:443:$VIGIA_IP_TAILNET" "https://$VIGIA_SAUDE/saude")
    codigo=${corpo##*$'\n'}
    json=${corpo%$'\n'*}
    if [ "$codigo" = 200 ] && [ "$(echo "$json" | jq -r '.ok' 2>/dev/null)" = true ]; then
      echo "ok    monitoria"
    else
      detalhe=$(echo "$json" | jq -r '.componentes | to_entries | map(select(.value != "ok") | "\(.key): \(.value)") | join("; ")' 2>/dev/null)
      falhou "monitoria ($codigo)" "monitoria /saude respondeu $codigo ${detalhe:+($detalhe)}"
    fi
  fi
else
  echo "aviso: sem tailnet nesta rodada, apps privados e monitoria não conferidos"
fi

{
  echo "## Vigia"
  if [ "$falhas" = 0 ]; then echo "Tudo de pé."; else echo "$falhas falha(s); detalhes no Telegram."; fi
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
[ "$falhas" = 0 ]
