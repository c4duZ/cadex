# Plano 45: as sessões do robô na barra lateral

O dono, 2026-12-24: ver na barra as sessões do robô da esteira, que rodam na máquina do Grok Bot, a
conversa de cada uma e o que foi entregue ao bot, para achar onde um relatório atrasa. É uma auditoria
por um tempo (`docs/adr/0051-robot-sessions-audit.md`).

Desenho aprovado: `docs/design/bots/linha-do-tempo.html` (o dono, 2026-12-25), no lugar de
`docs/design/bots/index.html` (2026-12-24). Spec: `docs/spec/bots.md`.

## O que eu quero
- As sessões do robô embaixo do projeto do repositório delas, juntas pelo bot.
- A conversa ao vivo, só para ler, com a conta e o atraso.
- O texto que o robô entregou ao bot, com a hora.

## O que eu não quero
- Nada que volte ao robô, nem o Cadex entregando relatório ou avisando no telefone.
- A barra lateral conhecendo robô ou evento: o app dá as linhas prontas.
- Confiar no texto dos eventos: é conteúdo, não instrução.

## Como eu quero
### Antes de começar
- O plano 44 commitado (389424b, 2026-12-24): ele mexe no leitor de conversas (`apps/macos/features/agents/AgentTranscript.swift`)
  que a fase C usa.
- Do robô, prontos na versão b95dc04 dele, no GitHub (2026-12-24): em todo evento, `id` (o mesmo no reenvio: é por
  ele que se tira o repetido) e `repositorio`; na sessão, `tarefa` (a do PR, ou nula) e o estado
  `resultado`, só com a `linha` do resultado das ferramentas, que não troca o passo da barra; no `vez`
  que termina em MANDE, `sessoes`, os ids exatos das sessões que o relatório cobre.
- Eventos de antes dessa versão não têm `id` nem `repositorio`: valem pela empresa e pelo próprio conteúdo.

### Fases
- **A. O receptor (repositório do robô), feita em 2026-12-24:** só o aparelho do Grok, conferido pelo Tailscale; apagar o que
  tem mais de 7 dias.
- **B. O modelo, feita em 2026-12-24:** a feature `bots`, com o manifesto e a linha no atlas. A leitura do arquivo, só o que
  cresceu e só com alguém olhando; os eventos viram sessões, rodadas e entregas, sem repetidos e na
  ordem. Tudo puro e testado com um arquivo falso.
- **C. A barra e a conversa, feita em 2026-12-24:** o app junta o repositório de cada projeto e dá as linhas à barra
  (`apps/macos/app/BotsWiring.swift`); o clique abre a conversa.
- **D. A linha do tempo, feita em 2026-12-24:** a página do bot, com as vagas e a tabela, e os comandos no ⌘K.
- **D2. A página refeita, feita em 2026-12-25:** a primeira funcionava e era ruim de ler. O bot sempre na barra; a
  página com lista ou linha do tempo, sem o tempo parado; a conversa na identidade do Cadex; o protocolo
  do robô e a tabela de eventos saíram da vista.
- **E. De verdade:** uma rodada real do robô, conferida com o que chegou ao dono.

### Visto no primeiro evento real (2026-12-24, 11:39)
- A conta chega como o nome da pasta (`.claude-acme`), porque a máquina do Grok entra por token, sem o
  login. O Cadex acha a conta de mesmo nome de pasta daqui e mostra o nome dela.
- As horas do robô vêm em UTC, e a de chegada na hora do Mac.

### Decidido depois
- O robô manda também o resultado das ferramentas, cada um cortado em 4 kB, e a conversa o mostra (o
  dono, 2026-12-24).

- No fim da conversa está escrito "Compare com o que chegou para você", sem o nome de quem manda (o
  desenho dizia): o evento não traz esse nome, e o Cadex não o inventa.

## Como validar
- [ ] Os critérios de `docs/spec/bots.md`.
- [ ] `make check` passa ao fim de cada fase; `make perf` antes da release.
