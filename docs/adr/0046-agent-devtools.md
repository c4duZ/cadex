# 0046 — O DevTools do agente no preview

Data: 2026-12-14 · Status: aceita (pedido do dono, 2026-12-14: "precisamos dar poder de devtools
total pro agente ao acessar algum site") · Estende `docs/adr/0025-agent-drives-preview.md` · Spec
`docs/spec/preview.md`, O DevTools do agente

## Contexto
O agente já lê a árvore da página, clica, digita, tira print e lê o console. O dono quer que ele
faça o que alguém faz com o DevTools do Chrome: rodar código no console, ler e mudar elementos e
estilos, ver as requisições de rede, ler os scripts, medir o desempenho e mexer no armazenamento
(Elements, Console, Sources, Network, Performance, Application).

## Decisão
Seis ferramentas a mais, todas pelo mesmo comando `preview.agent` (`action=`), na página do agente:
- `browser_eval`: roda código do agente no mundo da página (o mesmo do console, com as variáveis da
  página), por `callAsyncJavaScript`, e devolve o resultado em texto; `await` vale. Compilado pelo
  app, não pela página: a CSP da página não o barra. Mudar elementos, estilos ou o armazenamento é
  por aqui, como no console do Chrome.
- `browser_network`: as requisições. Um registrador de `fetch` e `XMLHttpRequest` no mundo da página,
  injetado junto com o leitor do console (quando o agente pega a aba e a cada navegação), guarda
  método, endereço, status, tempo, cabeçalhos e corpo (cortados); a resposta do documento vem do
  `WKNavigationDelegate`; o que carregou antes do registrador vem da lista de tempos do navegador
  (Resource Timing), com tempo e tamanho; os cabeçalhos dessas vêm de uma repetição pelo app
  (`browser_network url=`): só GET, só endereços da lista da página, com os cookies do preview para o
  endereço, sem o limite de CORS que a página teria, marcada como repetição.
- `browser_elements`: o HTML e os estilos calculados de um elemento, por seletor, lidos no mundo
  isolado `cadex-picker`.
- `browser_sources`: os scripts e folhas de estilo da página e o texto de cada um (pedido pela
  própria página, com os cookies dela), em trechos de linhas.
- `browser_performance`: navegação, primeira pintura, LCP, deslocamentos de layout e tarefas longas,
  pelas entradas que o navegador guarda desde o começo (`buffered`).
- `browser_storage`: `localStorage`, `sessionStorage`, os bancos do IndexedDB e os cookies, os
  `HttpOnly` inclusive, pelo `WKHTTPCookieStore` do preview.

Segredos: tudo o que as ferramentas devolvem passa pela máscara (`SecretMask`, no app, não no
agente): JWT, tokens longos, cabeçalhos de autenticação, cookies e campos com nome de segredo saem
mascarados, com onde estão e quando expiram à mostra. O valor só sai por `browser_secret`, como
arquivo 0600 na pasta temporária do usuário, e o agente o usa pelo caminho: a conversa fica nos
históricos, e de lá iria para arquivos, commits e logs. O `browser_eval` roda código arbitrário e
pode contornar a máscara (um token codificado ela não reconhece); por isso ele pede permissão.

`browser_eval` pede permissão ao dono a cada uso, como o clique; as cinco que só leem não pedem,
como as leituras de antes. Tudo volta entre as marcas de conteúdo da página.

## Por que assim
- Fica dentro da ADR 0025: nenhum `WKUserScript`, nenhum `WKScriptMessageHandler`, nenhum clique por
  JavaScript. O registrador de rede é como o leitor do console: só com o agente ligado, refeito a
  cada navegação, nada sem agente.
- Os cookies são os do preview, que guarda dados só enquanto o app está aberto (`nonPersistent`): os
  da sessão que o agente abriu, nunca os do navegador do dono nem do Keychain (a regra do plano 18).

## Alternativas recusadas
- **O Web Inspector do WebKit pelo protocolo remoto** (`_WKInspector`, o inspetor remoto): API
  privada, outra conexão para manter e nada que o dono veja na aba.
- **Chrome por CDP:** a mesma recusa da ADR 0025 (outro navegador a instalar, o dono não vê o agente).
- **Registrador de rede como script fixo**, para pegar as requisições desde o primeiro byte: é o
  `WKUserScript` que a ADR 0018 recusou; o começo da página vem da lista de tempos.

## Consequências
- A página vê o registrador (o `fetch` e o `XMLHttpRequest` trocados) enquanto o agente está ligado,
  como já via o do console.
- Requisições feitas antes do registrador entrar, ou carregadas pelo HTML, só têm cabeçalhos por
  repetição: a resposta é a de agora, não a de então, e um POST nunca é repetido sozinho.
- O agente pode mandar requisições como o usuário logado no preview pelo `browser_eval`; por isso
  ele pede permissão.
