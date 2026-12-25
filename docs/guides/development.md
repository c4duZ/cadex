# Desenvolver o Cadex

Como compilar, como ele é por dentro, quanto pesa e como sai uma versão. O que o app faz está no
[README](../../README.md), e o comportamento de cada feature em [`docs/spec/`](../spec/).

## Compilar e testar

```
core/            núcleo em Zig: shared/ e features/<feature>/
apps/macos/      app Swift: shared/ e features/<feature>/, mesmos nomes do núcleo
docs/            vocabulário, decisões (adr/), comportamento (spec/), planos e guias
tools/           verificações do repositório
```

Cada feature tem um `CLAUDE.md` curto com o que ela faz, as regras e como testar; a regra geral está
no [`CLAUDE.md`](../../CLAUDE.md) da raiz.

Requisitos: macOS 13+, as Command Line Tools (Swift 6, sem o Xcode completo), Zig 0.16 e, para o
engine da memória, o Rust do [rustup](https://rustup.rs).

```bash
make check            # manifestos, testes do núcleo, da memória e do app
make run              # compila e abre o app
make package          # dist/Cadex.app universal, assinado ad hoc
make perf             # o orçamento de peso
```

## Arquitetura

```
                    ┌──────────────────────────────────────┐
                    │          Núcleo (Zig, API C)         │
                    │  terminal ── libghostty-vt           │
                    │  explorer · search · source-control  │
                    │  git-history · editor · markdown     │
                    │  workspace · agent-tools (`cadex`)   │
                    │  memory ── `cadex-memory` (Rust)     │
                    └──────────────────▲───────────────────┘
                                       │ API C
                          ┌────────────┴────────────┐
                          │   App macOS (Swift)     │
                          │   AppKit · Metal        │
                          │   PDFKit · AVKit        │
                          └─────────────────────────┘
```

- **Núcleo:** a lógica que não depende de sistema, escrita uma vez em Zig. Gera também o `cadex`, o
  programa que as sessões de agente rodam (status line, hooks, comandos, skills e MCP), e o
  `cadex-terminald`, que guarda os terminais quando essa opção está ligada. A memória é a exceção: o
  engine do ai-memory, em Rust, num executável à parte.
- **App:** uma interface nativa e fina, que desenha, recebe entrada e chama o núcleo.

O porquê de cada escolha está nos [ADRs](../adr/): [app nativo, macOS primeiro](../adr/0001-macos-first-native-app.md) ·
[núcleo em Zig](../adr/0002-zig-core-with-c-api.md) · [libghostty-vt](../adr/0003-libghostty-vt-terminal-model.md) ·
[reescrita do zero](../adr/0004-clean-rewrite.md) · [só Mac](../adr/0050-windows-app-retired.md).

## Tamanho e memória

Métrica do projeto, conferida a cada release ([ADR 0007](../adr/0007-one-step-install.md)), num Mac
com M4. Entre parênteses, a versão ou o plano em que foi medido:

| | Cadex |
|---|---|
| download no Mac (DMG ou ZIP, 3.2.0) | 33 MB |
| app instalado no Mac (universal, com o engine da memória, 3.2.0) | 94 MB |
| memória com um terminal aberto (0.1.0) | 66 MB |
| cada aba de terminal a mais, escondida (2.2.0) | 1 MB |
| o app parado com o Cadex Web ligado, sem celular (plano 41) | 72–75 MB |
| o processo da memória com sessão de agente, sem o modelo de busca (plano 22) | 13 MB |
| uma corrida de 3 e uma execução de 5 tarefas abertas (plano 24) | 141–160 MB |

O app leva as duas arquiteturas, as gramáticas do tree-sitter e o engine da memória dentro; sem
sessão de agente, o processo da memória nem existe. O `make perf` mede as situações que já deixaram
o app pesado e falha acima do limite.

## Publicar uma versão

1. Suba `CFBundleShortVersionString` e `CFBundleVersion` em `apps/macos/packaging/Info.plist`.
2. Rode `apps/macos/packaging/release.sh --publish "O que mudou"`. Precisa do `create-dmg` (brew), do
   `gh` logado na conta dona do repositório e da chave de atualização (Keychain `cadex-update-signing`
   ou `CADEX_UPDATE_KEY` no `.env`) ([ADR 0016](../adr/0016-in-app-updates.md)).

O script gera o DMG, o ZIP com o checksum, o `install.sh` e o `latest.json` assinado, e cria a release
com nomes sem a versão, para os links de download sempre pegarem a última.
`CADEX_DMG_PLAIN=1` faz o DMG sem a arrumação do Finder, para quando o terminal não pode controlá-lo.
