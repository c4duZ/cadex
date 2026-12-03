# 0041 — O preview tem páginas, uma por agente

Data: 2026-12-03 · Status: aceita (o dono, 2026-12-03)

## Contexto
O ADR 0025 deu ao agente o preview como navegador: a primeira ferramenta abria, ou reusava, um
preview ao lado do terminal dele. Uma aba do Cadex pode ter quatro terminais com agentes, e cada um
abria o seu preview, ou tomava o painel de preview do anterior. O dono quer um preview por aba e que
cada agente mexa no navegador "independente de qualquer coisa": com o dono noutra aba, noutro
terminal, noutra página ou com o Cadex fechado.

## Decisão
- O documento do painel de preview é um deck de páginas, como as abas de um navegador: a página do
  dono e uma por terminal cujo agente usa o navegador. A faixa das páginas fica sempre à vista, com
  + para o dono abrir outra (com ela só a partir de duas, o dono não achava as páginas).
- O agente sempre age na página dele. Quando ela não está na tela (outra página, outra aba, outro
  projeto, janela minimizada), cada pedido empresta à página a janela que nunca aparece
  (`PreviewBackstage`), como desde 2026-11-26.
- A página visível é do dono: a do agente aparece sozinha só no lugar da página do dono em branco;
  senão ganha um ponto na faixa.
- Com o Cadex fechado, o `cadex` do agente abre o app em segundo plano e manda o pedido de novo (só o
  navegador; os outros comandos continuam dizendo que o Cadex não roda).

## Consequências
- Quatro agentes numa aba usam um painel só, sem um tomar a página do outro.
- "Pick element", Esc e a faixa "Agente usando esta aba" valem para a página mostrada.
- As páginas dos agentes não voltam ao reabrir o app (os previews nunca voltaram).
- Sem o app não há página: o navegador vive nele.
