# core — núcleo em Zig

## O que eu quero
- A lógica que não depende de plataforma, escrita uma vez e usada pelo app macOS e pelo núcleo sem janela no Linux.
- Os trechos de Windows ficaram do app que saiu (`../docs/adr/0050-windows-app-retired.md`): ninguém os
  compila; saem quando alguém mexer no arquivo por outro motivo.
- Uma API C pequena e estável, num header público, como única porta para os apps.

## O que eu não quero
- Código de interface, desenho ou tipos de AppKit aqui.
- Feature importando o miolo de outra: só a porta de entrada.
- Erro virando crash: toda função da API C devolve erro explícito.

## Como eu quero
- Zig (`../docs/adr/0002-zig-core-with-c-api.md`). Uma pasta por feature em features/, e shared/ só com o que 2+ features usam.
- O build junta núcleo, simdutf e highway num único libcadex.a com o `zig ar` (ver `build.zig`).
  Alvo padrão: macOS 13, CPU base (o app roda em outros Macs, não só nesta máquina).
- No Mac, o build também gera o programa `cadex` (`features/agent-tools/CLAUDE.md`, raiz em
  `cadex_cli.zig`): não é uma porta para o app, é o que as sessões de agente abertas pelo Cadex rodam.
  Usa só libc e `shared/`, sem a libghostty, e reserva folga no cabeçalho para a assinatura.
- No Mac, também o programa `cadex-terminald`, o daemon do terminal (`features/terminal/CLAUDE.md`,
  raiz em `cadex_terminal_daemon.zig`): o PTY e `shared/`, sem a libghostty, com a mesma folga.
- O engine da memória, `cadex-memory`, é Rust e não sai do `zig build`: crate em
  `features/memory/server/`, com os crates do ai-memory fixados por commit
  (`features/memory/CLAUDE.md`, `../docs/adr/0028-project-memory.md`); `make memory` o compila.
- Memória: quem aloca libera; a API C deixa claro de quem é cada buffer.
- Funções da API C com prefixo cadex_ e o nome da feature (ex.: cadex_terminal_open).

## Como validar
- `make core-test` (ou `zig build test` dentro de `core/`) passa, sem vazamento no alocador de teste.
