# 0047 — O preview guarda os logins e os dados dos sites

Data: 2026-12-14 · Status: aceita (pedido do dono, 2026-12-14: "loguei com o Google lá… fechei uma
aba, abri ela de novo logo depois… ainda tem que estar logado") · Substitui, no ADR 0018, a regra
"dados do site só enquanto o app está aberto" · Estende `docs/adr/0046-agent-devtools.md` · Spec
`docs/spec/preview.md`

## Contexto
Cada página do preview tinha um armazenamento próprio e só na memória (`nonPersistent`): fechar a
aba perdia o login, a página do agente não via o login da do dono, e fechar o Cadex perdia tudo. O
dono loga em sites (o Google, o backend de teste) e quer continuar logado, ele e os agentes.

## Decisão
- Um armazenamento só para todas as páginas de todos os previews, as do dono e as dos agentes, de
  todos os projetos: logou numa, está logado em todas (`PreviewData.swift`).
- Em disco, num perfil próprio do Cadex (`WKWebsiteDataStore(forIdentifier:)`, um id fixo; no
  macOS 13, sem perfis, o armazenamento padrão do app), separado do Safari e de outros apps:
  cookies, localStorage, IndexedDB e o cache HTTP (o dono quis o cache). Sobrevive a fechar a
  página, o Cadex e reiniciar o Mac.
- `preview.keepData` (ligado por padrão) desliga: o armazenamento único fica só na memória.
- `preview.clear-data` (⌘K, "Limpar os dados dos sites do preview"), com uma pergunta: tira tudo.
- O ⌘R numa página deste Mac (localhost) recarrega sem o cache: um script mudado servido velho
  parecia a mudança não funcionando.
- Segredos: `browser_secret` só entrega valores de páginas deste Mac (localhost); para qualquer
  outro site, `browser_site_secret`, a mesma coisa fora da lista do que roda sem perguntar, então o
  Claude Code pede ao dono a cada uso. A máscara de tudo o que as ferramentas devolvem continua.

## Por que assim
- Com o login guardado, um `browser_secret` livre deixaria um agente levar a sessão do Google do
  dono para um arquivo sem ele ver. Recusar sites de fora quebraria o uso que o dono quer (tirar os
  próprios dados de um site com o próprio token, a LGPD); perguntar a cada vez mantém os dois.
- O Claude Code pergunta por ferramenta, não por argumento: por isso duas ferramentas, e não uma
  que pergunte só às vezes.
- Um armazenamento único gasta menos memória que um por página.

## Alternativas recusadas
- **Um perfil por projeto:** o dono quer logar uma vez.
- **Os cookies do Chrome ou do Safari:** ler o banco e o Keychain de outro navegador (a recusa do
  ADR 0025 continua).
- **Sem cache em disco:** o dono quis o cache; o ⌘R de localhost resolve o arquivo velho.

## Consequências
- Todo agente que usa o preview navega logado como o dono, nos sites em que ele logou, e pode agir
  neles (o clique é de verdade para o site). O `browser_eval` e o clique já pedem permissão; numa
  sessão aberta sem permissões (`--dangerously-skip-permissions`), nada pergunta, nem o
  `browser_site_secret`.
- Os dados ficam no disco do Mac, na pasta do perfil do WebKit do Cadex, até o dono limpar.
- O cache pode ocupar centenas de MB com o uso; o comando de limpar o tira junto.
