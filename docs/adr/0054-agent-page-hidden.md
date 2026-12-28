# 0054 — A página do agente fica escondida até ter algo para mostrar

Data: 2026-12-28 · Status: aceita (o dono, 2026-12-28) · Revê `docs/adr/0025-agent-drives-preview.md` e
`docs/adr/0041-preview-pages-per-agent.md` neste ponto: a primeira ferramenta não abre mais o painel ·
Spec `docs/spec/preview.md`

## Contexto
A primeira ferramenta do navegador sempre abria o preview ao lado do terminal, também quando o agente
só ia conferir uma tela ou tirar um print. O dono quer o navegador do Cadex no lugar do Playwright,
com os dois modos: "quando for algo que eu preciso ver, mostra. quando for tirar print das telas, por
exemplo, abre ele escondido".

## Decisão
- **Escondida por padrão.** `browser_goto` abre a página em nenhum painel; os pedidos emprestam a ela a
  janela que nunca aparece (`PreviewBackstage`), como a uma página de outra aba.
- **O agente mostra quando é para o dono ver.** `browser_show` (ou `show` no goto) põe a mesma página, no
  ponto em que está, no preview ao lado do terminal dele, sem trazer a aba nem tomar o teclado.
  `cadex preview` continua sendo para o dono ver. Página já no painel continua nele.
- **O dono sempre sabe.** A página tem os logins dele: enquanto houver uma escondida em uso, a barra de
  status diz onde o agente está; o clique mostra e o cartão tem Parar. O item entra uma vez também em
  quem já tinha arrumado a barra; tirado depois, fica fora.
- **Sessão limpa a pedido.** `clean` no goto dá uma página sem os logins do dono, com armazenamento só
  dela, que some com ela.
- **Não fica para trás.** Fecha com o terminal do agente ou depois de 10 minutos sem pedido.
- **Nada salta na frente do dono.** Escondida, um link de janela nova segue na própria página, e um
  endereço de outro app (`mailto:`) não abre nada.
- **`preview.agentPages` `"visible"`** volta ao painel sempre aberto.

## Alternativas recusadas
- **Um navegador sem tela à parte (Playwright, Chromium):** outra instalação, outro motor e sem poder
  virar a página que o dono vê.
- **Escondida sem aviso:** o agente usaria os logins do dono sem ele saber.
- **O app decidir sozinho o que mostrar:** só o agente sabe se é conferência ou resultado; a regra vai nas
  instruções da sessão.

## Consequências
- Os testes em Playwright de um projeto continuam com o Playwright.
- Trocar entre limpa e com logins troca a página: os dados de uma não passam para a outra.
