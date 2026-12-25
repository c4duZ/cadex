# 0051 — As sessões do robô na barra lateral: auditoria só de leitura, por um tempo

Data: 2026-12-24 · Status: aceita (o dono, 2026-12-24) · Spec `docs/spec/bots.md` · Plano
`docs/plans/45-robot-sessions.md` · Desenho `docs/design/bots/linha-do-tempo.html`

## Contexto
O robô da esteira roda sessões do Claude na máquina do Grok Bot e entrega o relatório a um bot
(um por empresa), que passa a outro, que manda ao dono. Relatórios
atrasaram, e o dono não tinha como ver onde pararam nem o que cada sessão fazia.

O robô já manda cada passo ao Mac pela tailnet. Um receptor em Python, ligado pelo launchd, grava os
eventos num arquivo de linhas JSON.

## Decisão
- **O Cadex só mostra.** Nada volta ao robô, e o Cadex não entrega o relatório por conta própria nem
  avisa no telefone. Ele mostra o que foi entregue ao bot, e o dono compara com o que recebeu.
- **"Entregue ao bot", nunca "enviado".** Ninguém achou registro do que o Grok mandou no chat. A
  confirmação pelo próprio bot foi pensada e saiu: é uma regra a mais em cada prompt e só diz o que o
  bot acha que fez.
- **O receptor fica, e o Cadex lê o arquivo.** Ele grava com o Cadex fechado, e a hora de chegada
  continua certa. Tomar o lugar dele foi pensado e saiu: é mais código para algo temporário. Ele passa a
  aceitar só o aparelho do Grok, conferido no Tailscale, e a apagar o que tem mais de 7 dias.
- **O projeto é o do repositório em que a sessão roda**, nunca o do código da tarefa: a APP-18 roda em
  `acme/portfolio` e fica no Portfolio.
- **Uma feature só, fácil de tirar.** O modelo, a leitura e as telas moram na pasta `bots`; a barra
  recebe linhas prontas e não sabe o que é um robô.

## Consequências
- O texto dos eventos é conteúdo de fora: é desenhado, nunca executado nem tratado como instrução.
- Sem o robô mandar, não há como distinguir um comando longo de uma queda de rede: a tela diz há quanto
  tempo foi o último passo.
- Quando o dono não precisar mais, saem a pasta, a ligação no app, a spec e o receptor.
