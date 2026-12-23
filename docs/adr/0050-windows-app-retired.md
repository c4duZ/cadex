# 0050 — O app do Windows saiu do repositório

Data: 2026-12-23 · Status: aceita (substitui os ADRs 0012 e 0014; revê o 0001 na parte do Windows)

## Contexto
O app do Windows foi escrito entre 2026-10-19 e 2026-10-22 (planos 9 a 13), compilado do Mac. O último
trabalho próprio dele é dessa semana. Medido em 2026-12-23:
- 214 commits de feature tocaram o app do Mac desde então; no do Windows mudou quase só a tabela de ícones,
  gerada da do Mac.
- 15 features e 245 comandos existem só no Mac (agentes, memória, projetos, orquestração, Cadex Web…).
- A última release com Windows é a 3.1.2 (2026-11-20), com 1 ou 2 downloads por arquivo. Os links do README
  davam 404 desde a 3.1.3.
- O cache de compilação chegou a 8,5 GB no Mac do dono, e cada `make check` compilava o app para duas
  arquiteturas. O disco chegou a 342 MB livres numa conferência.

## Decisão
- O app (`apps/windows/`), as ferramentas dele, os alvos `windows-*` do Makefile, a paridade de comandos e
  a parte do Windows no script de release saem da `main`. O Cadex é um app para o Mac.
- O último estado fica na tag `windows-ultimo`: `git show windows-ultimo:apps/windows/...`.
- O núcleo fica como está. Os trechos de Windows dele são poucos e não pesam; ninguém os compila nem
  testa, e saem quando alguém mexer no arquivo por outro motivo. O núcleo sem janela no Linux continua
  (`0031-run-on-remote.md`, `0045-remote-worker.md`).

## Consequências
- Comando, ícone ou feature nova não precisa de par no Windows.
- Os planos 9 a 13 e os ADRs 0012 e 0014 ficam como história. Voltar ao Windows é decisão do dono e um
  projeto novo: o app da tag serve de base, não de ponto de partida pronto.
- Não propor o port de volta "para manter a paridade": foi considerado aqui.
