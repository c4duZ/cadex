# worktrees (app macOS)

## O que eu quero
- As tarefas de um repositório (`../../../../docs/spec/worktrees.md`, plano 19 fase D): New Task cria a
  worktree e o branch, copia os arquivos fora do git, roda os hooks de preparo e abre o agente;
  cada tarefa tem status e comentário; sair só sem perder trabalho.

## O que eu não quero
- Reimplementar o git: tudo pelo núcleo (`../../../../core/features/worktrees/CLAUDE.md`). A
  exceção é o "Rodar em" (plano 23): o git de outra máquina, que o núcleo daqui não alcança, roda lá
  pelo ssh do dono.
- Guardar status ou comentário no git: é nota do Cadex.
- Escrever no .claude.json: a confiança da pasta é o próprio Claude Code que pergunta.

## Como eu quero
- `WorktreesCore.checkout(around:)`: a raiz do repositório lida do disco, sem processo do git, para dizer se
  um comando pode rodar (⌘K e menus).
- `WorktreesCore.swift`: a camada fina sobre `cadex_worktrees_*` (e a raiz do repositório, o branch
  atual e a autorização da pasta).
- `WorktreesStore.swift`: as notas em `…/Cadex/worktrees.json` (CADEX_WORKTREES_FILE numa instância
  de teste, plano 24): por tarefa o status (a fazer, em
  andamento, em revisão, pronto), o comentário, o ponto de partida e a data; por repositório os hooks
  já vistos e se o aviso da confiança já foi mostrado.
- `WorktreesController.swift`: WorktreesController.shared. `plan` (branch único, pasta
  `<repo>.worktrees/<branch>` ou worktrees.root, ponto de partida, o que pede um sim: autorizar a
  pasta, hooks novos, a confiança), `make`, `tasks`, `note` (para o grupo em Agents),
  `whatWouldBeLost`, `remove`, `setStatus` (avisa `onStatusChange`: o app passa "review" à memória
  como marco de consolidação, plano 22 fase F), `setComment`.
- A folha Nova tarefa (plano 29 fase B; mockup NewTask, components.newTask e components.sheet), a
  porta única da tarefa e da corrida: `NewTaskModel.swift` (puro: `NewTaskRequest` com o pedido,
  onde, o branch tirado do pedido e os agentes; dois ou mais é corrida, sempre em cópias; o que
  falta para começar; `NewTaskAgent` com conta, máquina, modelo e uso), `NewTaskSheet.swift` (o
  fundo escurecido e o painel de 640 pt: o pedido, ONDE, QUEM FAZ com o menu de cada agente e o "+",
  o aviso da corrida, as linhas que o app manda, `NewTaskNote`, no lugar das perguntas de antes, uma
  delas podendo travar o Começar; "in <projeto> ▾" troca de projeto; ⌘↩ e Esc) e
  `NewTaskParts.swift` (a opção, a linha do agente, a nota). O que cria é do app
  (`../../app/NewTaskWiring.swift`).
- worktrees.set-status e -set-comment também aceitam `status=` e `comment=` do agente (plano 20): da
  tarefa do terminal dele (`taskOf`, só uma worktree de tarefa, nunca o repositório), sem lista.
- As tarefas aparecem na árvore da esquerda (feature sidebar; a página Tasks saiu no plano 27 fase D).
  `WorktreesCommands.swift`:
  worktrees.new-task, -new-race (a folha com dois agentes), -open, -remove, -set-status, -set-comment e -edit-setup-hooks, com as listas
  no ⌘K; o que pergunta e abre abas é do app (`../../app/WorktreesWiring.swift`).
- "Rodar em" outra máquina (plano 23, fase C; `../../../../docs/adr/0031-run-on-remote.md`, o
  mínimo): `RemoteTaskScript.swift` (puro: o script que acha ou clona o repositório lá, busca o
  origin e faz `git worktree add` a partir do `base` do origin, branch único como aqui, e imprime
  `CADEX_TASK_PATH`/`CADEX_TASK_BRANCH`; o de remover; a aba com os hooks e `claude` por um shell de
  login; tudo entre aspas simples), `RemoteTasks.swift` (`RemoteTask`, `RunTarget` e o
  `RemoteTaskRunner`: `ssh -o BatchMode=yes`, nunca pergunta; o 255 do ssh vira "conecte numa aba"
  ou "não respondeu") e `WorktreesRemote.swift` (`makeRemote` e `removeRemote`: a tarefa só entra na
  lista quando a worktree existe lá; a pasta do repositório por máquina fica lembrada). As notas
  ganham `remote` e `remoteFolders`, lidas com `decodeIfPresent` (um arquivo de antes continua
  valendo inteiro). worktrees.new-task-on e
  worktrees.open-remote-shell, e worktrees.remove lista as remotas também.
- A corrida (plano 24, fase C): `plan(name:repo:base:)` aceita o ponto de partida escolhido;
  `discard` apaga a pasta de uma worktree descartada (direto, sem a Lixeira: o dono, 2026-11-16),
  esquece a nota e roda `git worktree prune` (a branch fica); `deleteBranch` é o `git
  branch -D` depois da confirmação do app. No remoto, RemoteTaskRunner.uploadPrompt manda o
  prompt pela entrada do ssh para um arquivo do `mktemp` lá, e `RemoteTaskScript.agent(path:hooks:
  promptFile:model:)` roda `claude "$(cat <arquivo>)"` (o texto nunca no comando; caminho e modelo
  conferidos).
- O ambiente descartável (plano 23, fase E; `../../../../docs/adr/0032-workspace-recipes.md`):
  `EnvironmentRecipe.swift` (o .cadex/environment.toml, por um leitor de TOML só do que a receita
  usa, sem dependência; erro com a linha, nunca meia receita; `authkey_env` é o nome da variável,
  nunca a chave) e `TaskEnvironment.swift` (o ambiente nas notas: contêiner, sidecar, contexto,
  estado; o script de subir, digitado numa aba: imagem ou build, o sidecar do Tailscale com a chave
  do shell do dono pelo ambiente, o contêiner na rede dele com a worktree montada, o preparo e o
  `claude` lá dentro; e os argumentos de suspender (`stop`), retomar e destruir).
  worktrees.environment-up, -suspend, -resume e -destroy listam as tarefas, locais e remotas, que
  aceitam a ação.

## Como validar
- `make macos-test` (WorktreesTests): num repositório de verdade, o plano, a tarefa criada com o
  `.env`, as notas que voltam depois de reabrir, a segunda tarefa sem pedir nada, a remoção recusada
  com mudança e aceita sem ela; o "Rodar em" com um ssh falso que roda o comando aqui
  (`tests/Remote.swift`): a worktree feita "lá", o nome único, sem repositório (pergunta antes de
  clonar), a remoção recusada com mudança, as falhas do ssh, a aba com os hooks e o claude; o
  ambiente com um docker falso que anota as chamadas (`tests/Environment.swift`): a receita, subir
  com o sidecar sem a chave nos argumentos, sem a chave no shell nada sobe, Dockerfile, suspender,
  retomar e destruir; a corrida: duas tarefas do mesmo ponto, uma apagada (com um arquivo sem
  commit), o git esquecendo, a branch ficando com o commit até apagar; o prompt remoto chegando inteiro e nada rodando.
