# 0052 — Cada item da barra de status responde uma pergunta

Data: 2026-12-25 · Status: aceita (o dono, 2026-12-25) · Spec `docs/spec/status-bar.md`

## Contexto
A barra tinha 18 itens que mostravam coisas: portas, terminais, contêineres, páginas da memória, três
números de memória e processador, SSH e Tailscale separados. O dono: "cada uma dessas tem que ter um
propósito". Os cartões tinham cara própria, diferente dos menus, e o servidor fora do ar acendia a
barra num dia comum.

## Decisão
- **Um item existe se responde uma pergunta**, e o cartão começa pela resposta. Ficaram oito: Projeto,
  Agentes, Conta, Este Mac, Máquinas, Celular, Café e Atualização.
- **Saíram** Ports, Terminals, a gaveta, Docker, Memory, Folder, Git branch e Environment. Os comandos
  deles continuam no ⌘K, e a gaveta no ⌥⌘`.
- **A barra fica quieta:** âmbar só para agente esperando, memória no fim e conta quase no limite.
- **O cartão é o menu do app com outro conteúdo**, e o que flutua segue a opacidade escolhida, um passo
  mais fechado que a janela.
- **O Cadex lê carga e disco das máquinas do dono por ssh.** Só ao abrir o cartão, uma linha que não
  grava nada lá, e só onde a chave entra sozinha (`BatchMode`); quem recusou não é perguntado de novo
  naquela abertura do app, a não ser no "Testar de novo". O dono aprovou em 2026-12-25; antes o Cadex só abria a porta.
- **Claude Code e Codex têm a versão conferida** no registro público do npm, sem mandar nada do Mac, e
  são atualizados pelo `update` deles, só no clique.

## Consequências
- Toda barra salva vira a nova uma vez (versão 10 do settings.json); quem arrumou a sua, arruma de novo.
- "Máquina livre" depende da chave: sem ela, o cartão diz só se a máquina está no ar.
- Item novo precisa dizer que pergunta responde.
