# 0043 — O Cadex Web: uma página para o telefone, servida pelo app na tailnet

Data: 2026-12-09 · Status: aceita (o dono, 2026-12-09) · Revê em parte `docs/adr/0001-macos-first-native-app.md` (HTML
fora da janela do Mac) e substitui, como caminho do dono, o SSH do plano 39
(`docs/plans/39-terminals-from-the-phone.md`) · Spec `docs/spec/web.md` · Plano
`docs/plans/41-cadex-web.md`

## Contexto
O plano 39 levou os terminais ao telefone por SSH: Login Remoto, chave, Termius ou Blink, o `cadex`
no PATH, "Manter os terminais" ligado, e o `cadex` no terminal do telefone. O dono, 2026-12-09:
"é ridículo fazer via terminal pelo telefone. É muito difícil"; montar o Termius, o SSH e o
terminal não deu, e "não tem aplicativo bom para isso no iOS". O que ele
quer: abrir uma página, ver os projetos, os terminais e o que os agentes mandam, responder e abrir
sessões, sem digitar nada num terminal.

O app já tem quase tudo pronto: a tela de cada terminal em células (`cadex_terminal_update_frame`),
a conversa de cada sessão do Claude lida do log com o caminho dado pelos hooks
(`AgentTranscriptParse`), o estado do agente pelo OSC 7501, a resposta de permissão (ADR 0023), o
registro de comandos (ADR 0005) e um servidor que só escuta no IP da tailnet e só aceita aparelhos
do dono por WhoIs (`FileShareServer`, ADR 0030).

## Decisão
- **Uma página HTML servida pelo app do Mac**, na tailnet, numa porta própria (47102), só no IP
  100.x e só para aparelhos do mesmo usuário do Tailscale (WhoIs). Nada escuta na rede local nem na
  internet. O HTTPS, quando ligado, vem do `tailscale serve` do dono.
- **A interface do app no Mac continua nativa.** O ADR 0001 vale para a janela do Cadex; a página é
  outro cliente, para um aparelho onde o Cadex não roda. HTML, CSS e JavaScript escritos do zero,
  sem framework e sem dependência, embutidos no app.
- **O app manda o que já calculou, a página só desenha.** A tela de um terminal vai em linhas de
  texto com cor, a conversa vai em entradas (mensagem, resposta, ferramenta, resultado). Não há
  emulador de terminal no navegador: o parser é um só, o do núcleo. A aba no Mac não muda de
  tamanho por causa do telefone, e funciona sem "Manter os terminais" (o app tem a tela de toda aba).
- **Toda ação da página é um comando registrado**, rodado pelo id no mesmo registro do ⌘K (ADR
  0005). A página só oferece comandos marcados como seguros para o telefone; a lista é curta e cresce
  por escolha.
- **Escrever para o agente é digitar na aba do Mac**, pelo mesmo caminho das palavras do dono (ADR
  0036): o que se manda pelo telefone aparece no Mac e na conversa.
- **Desligada por padrão** (web.enabled): ligar é um comando, e o app mostra o endereço e um QR code.
  Com ela ligada, o app é o servidor: o Cadex precisa estar aberto e o Mac acordado (feature power).
- **O SSH do plano 39 fica**, para quem quiser, mas sai do guia como caminho principal.

## Consequências
- Mais um servidor no app, com o mesmo cuidado do `cadex share`: tailnet, WhoIs, token de página.
- Custo no Mac só com a página aberta: a tela da aba olhada, no máximo 10 vezes por segundo e só
  quando muda, e as entradas novas da conversa. Entra no `make perf`.
- O texto da resposta do Claude chega quando a mensagem fecha (o log não é gravado palavra por
  palavra). Para acompanhar letra a letra, a visão Tela.
- O log é formato interno do Claude Code (ADR 0019): leitura defensiva, linha desconhecida é pulada.
  O Codex precisa de um leitor dele.
- O Windows não ganha a página até o port da moldura nova.
