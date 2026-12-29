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
- **O dono sempre sabe, e vê se quiser.** A página tem os logins dele: cada uma é uma linha embaixo do
  terminal do agente na barra lateral, como uma subpágina dele (`docs/design/sidebar/8-paginas-do-agente.html`).
  O ponteiro espia numa imagem; o clique a abre inteira, no centro todo, e outro clique (ou Esconder,
  na barra da página) a esconde de novo, com o agente seguindo nela; ir a outra aba também a esconde; o ✕ fecha. Aberta inteira, não tem
  aba na barra de cima; no preview ao lado do terminal, não tem linha na barra lateral. Um item na barra de
  status foi feito antes e o dono não gostou do lugar.
- **Várias ao mesmo tempo, com nome.** `page` em cada ferramenta diz qual (celular e computador lado a
  lado, um subagente em cada); sem nome, a de sempre. Até 4 por agente e 8 escondidas ao todo: cada
  página é um processo do WebKit. No teto, o agente é avisado e fecha uma (`browser_close`). As
  chamadas do navegador respondem em paralelo.
- **Só desenha quando precisa** (o dono: "não ser carregada visualmente sem necessidade"). Entre os
  pedidos a página não está em janela nenhuma e o WebKit não a desenha; a miniatura é uma imagem tirada
  quando o ponteiro para na linha, nunca a página viva.
- **Sessão limpa a pedido.** `clean` no goto dá uma página sem os logins do dono, com armazenamento só
  dela, que some com ela.
- **Não fica para trás.** Fecha com o terminal do agente ou depois de 10 minutos sem pedido.
- **Nada salta na frente do dono.** Escondida, um link de janela nova segue na própria página, e um
  endereço de outro app (`mailto:`) não abre nada.
- **`preview.agentPages` `"visible"`** volta ao painel sempre aberto.

## Alternativas recusadas
- **Um navegador sem tela à parte (Playwright, Chromium):** outra instalação, outro motor e sem poder
  virar a página que o dono vê.
- **A miniatura ao vivo na barra lateral:** desenharia o tempo todo uma página que ninguém olha.
- **Escondida sem aviso:** o agente usaria os logins do dono sem ele saber.
- **O app decidir sozinho o que mostrar:** só o agente sabe se é conferência ou resultado; a regra vai nas
  instruções da sessão.

## Consequências
- Os testes em Playwright de um projeto continuam com o Playwright.
- Medido em 2026-12-28 (quatro páginas, uma com animação sem parar): 0,0% de CPU cada uma, parada e
  escondida, e de 13 a 17 MB; três páginas que demoram 2 s abrem juntas em 2,7 s.
- Trocar entre limpa e com logins troca a página: os dados de uma não passam para a outra.
