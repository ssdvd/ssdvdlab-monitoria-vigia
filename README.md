# ssdvdlab-monitoria-vigia

Vigia externo do lab. A cada 10 minutos, um runner do GitHub (fora da VPS) confere:

- os sites públicos (`portfolio.ssdvdlab.tech`, `vitrinejadigital.com.br`): se caírem juntos, a VPS
  ou o proxy caiu;
- pela tailnet, cada app privado (precisa responder abaixo de 500);
- pela tailnet, o `/saude` da monitoria: Prometheus, Alertmanager, Loki e Grafana prontos e o alerta
  `Watchdog` ativo (prova que as regras estão sendo avaliadas e entregues).

Quando o estado muda (caiu ou voltou), manda uma mensagem no Telegram. Enquanto continua caído, não
repete: cada rodada vermelha aparece na aba Actions.

## Repo público, log público

Este repo é público para ter minutos de Actions sem limite, e por isso o log das rodadas também é.
Nenhum endereço privado fica no código nem aparece no log: tudo vem de segredos do repo e é
mascarado (`***`). Os apps aparecem no log só como `privado #n`; o nome de quem falhou vai apenas
na mensagem do Telegram. O workflow não roda em pull request, então os segredos nunca chegam a
código de fora.

## Como funciona

- [.github/workflows/vigia.yml](.github/workflows/vigia.yml): agenda, entrada na tailnet por OIDC
  (tag `tag:ci`, que pela ACL só alcança a porta 443 da VPS), conferência e aviso.
- [vigia.sh](vigia.sh): as conferências. Dá para rodar à mão de uma máquina na tailnet com as
  variáveis abaixo e `TAILNET=1`.
- Se o runner não conseguir entrar na tailnet, a rodada confere só os sites públicos (instabilidade
  do Tailscale ou do GitHub não vira alarme).
- O próprio workflow religa o agendamento a cada rodada, porque o GitHub desliga cron de repo
  público depois de 60 dias sem commit.

## Segredos do repo

| Segredo | O quê |
|---|---|
| `TELEGRAM_BOT_TOKEN`, `TELEGRAM_CHAT_ID` | bot e chat que recebem o aviso |
| `TS_OAUTH_CLIENT_ID`, `TS_AUDIENCE` | trust credential OIDC do Tailscale |
| `VIGIA_IP_TAILNET` | IP da VPS na tailnet |
| `VIGIA_PRIVADOS` | hosts dos apps privados, separados por espaço |
| `VIGIA_SAUDE` | host da monitoria (o vigia chama `/saude`) |

App privado novo: acrescente o host em `VIGIA_PRIVADOS` (Settings → Secrets → Actions).

## Testar

Actions → vigia → Run workflow.
