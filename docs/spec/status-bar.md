# status-bar

## Para que serve
Responder, embaixo da janela, às perguntas de quem trabalha com vários agentes: falta entregar algo?
Alguém espera por mim? A conta aguenta? O Mac está apertado? Que máquina está livre? Cada item
responde uma, e o cartão dele diz a resposta na primeira frase
(`../adr/0052-status-bar-answers.md`). Medidas da moldura nova (`../adr/0035-work-frame.md`; tokens em
`../design/work-frame/tokens.json`, components.statusBar).

## Comportamento
### Os itens
A barra tem dois lados, e cada lado é uma lista de itens em ordem.

| item (id) | na barra | padrão |
|---|---|---|
| Projeto (project) | "portfolio · main ↑2 · +120 −34": o projeto, o branch, os commits a enviar e a baixar, as linhas mudadas | esquerda |
| Navegador do agente (browser) | "Agente no navegador: localhost:3000", ou "2 agentes no navegador". Some sem página escondida em uso; com uma só, o clique a mostra | esquerda |
| Agentes (agents) | "2 trabalhando", o ícone em azul; ou "1 espera você", âmbar. Some sem nenhum dos dois | esquerda |
| Conta (usage) | "Claude pessoal · 5h 27% · sem 77%": a conta do agente do terminal com foco, ou a do próximo (`agents.md`) | esquerda |
| Este Mac (mac) | "RAM 12,2 GB · CPU 18%" | direita |
| Máquinas (machines) | só a palavra: uma máquina desligada é um dia comum | direita |
| Celular (phone) | a palavra, com o ícone do QR code (`web.md`) | direita |
| Café (keepAwake) | o ícone, cheio quando ligado; o clique liga e desliga (`power.md`) | desligado |
| Atualização (update) | "Atualizar para 3.3.0", "Reabrir para atualizar" ou "Atualizações"; só com versão nova do Cadex, do Claude Code ou do Codex (`updates.md`) | direita |

### A barra fica quieta
- **Âmbar só em três casos:** um agente espera o dono, a memória do Mac está no fim, a conta está quase
  no limite (90%). Vermelho nunca.
- **Azul só no ícone:** agente trabalhando, versão nova.
- **O ícone de agente** é o cursor que clica, na barra e no resto do app e no celular (o dono, 2026-12-26):
  sem estrela e sem velocímetro. O robô é só das sessões dos bots.
- A memória está no fim quando o macOS diz crítico, ou diz alerta com 90% em uso. Só o alerta não basta:
  ele aparece com 12 de 16 GB (medido em 2026-12-25).

### Os cartões
O ponteiro parado 0,18 s abre o cartão, que sai com o ponteiro. O clique no item o prende até um clique
fora, o Esc ou outro clique no item (o café, em vez disso, liga e desliga). Todos têm a cara dos menus
do app: o mesmo canto, a mesma linha, os mesmos títulos de seção, o mesmo vidro, sem seta.

- A primeira linha é a conclusão, em uma frase.
- Texto claro leva a algum lugar; texto apagado só informa.
- No máximo um botão cheio por cartão. O que se resolve ali acontece no botão ("Enviando…", "Enviado",
  ou o erro com "Tentar de novo") e o cartão fica; o que leva a outro lugar o fecha; "…" ainda pergunta.
- Pergunta abre numa folha do app, nunca no alerta do sistema.
- O cartão só lê enquanto está aberto.

| item | o cartão |
|---|---|
| Projeto | quantos commits só existem neste Mac e há quanto tempo, ou o que o servidor tem a mais; Revisar as mudanças; Enviar ou Baixar; Trocar de branch… |
| Navegador do agente | cada página escondida em uso, de quem, se está sem logins; clicar mostra; Parar em cada uma |
| Agentes | quem espera, há quanto tempo e o que pede; depois quem trabalha; Ver o pedido; Abrir o quadro |
| Conta | se a semana aguenta até reiniciar, no ritmo dela, e qual conta tem folga; cada conta com a semana e, mais fina, a sessão de 5 h; o clique escolhe; Usar a conta com folga; Adicionar conta… |
| Este Mac | quantos agentes ainda cabem, ou quem pesa; memória e processador lado a lado, os três maiores de cada, por app; o Cadex numa linha, com a lista dos terminais no clique; o que dá para liberar; o Monitor de Atividade |
| Máquinas | Tailscale (os aparelhos) e SSH (os servidores), o ping de cada um, qual está livre e qual está com o disco enchendo; Nova tarefa na livre; Testar de novo (`machines.md`, `ssh.md`) |
| Celular | se um telefone usa o Cadex e quando foi a última vez; Ligar outro aparelho… (o QR numa folha); Ligar e Desligar |
| Café | por que o Mac está acordado e até quando; os quatro modos numa lista; Configurar |
| Atualização | a versão nova e o que ela traz; Atualizar o Cadex e Reabrir agora; Pular; o Claude Code e o Codex, cada um com o seu botão |

**Dá para liberar** só aparece quando há algo:
- **Servidor esquecido:** ouve numa porta, o terminal dele já fechou e roda há mais de um dia. O ✕ manda
  SIGTERM e diz se ele não quis parar.
- **Tarefas já na main:** nada pendente, sem terminal aberto e sem mexida há um dia. O ✕ apaga as pastas
  e os branches, conferindo cada uma de novo antes; a que mudou fica.

### Mudanças sem pulo
- O item clicável acende sob o ponteiro, com 6 pt em volta para o fundo.
- Item que muda de largura faz os seguintes deslizarem (0,22 s), e o texto que muda esmaece (0,18 s).
  Projeto e conta longos são cortados com "…".
- O branch nunca passa por "nenhum" ao trocar de pasta: o anterior fica até o novo chegar.

### Personalizar
- Botão direito na barra: cada item (marcado se aparece) e "Customize Status Bar…", que abre a janela
  Customize com Left e Right; arrastar reordena e troca de lado.
- No ⌘K: "Customize Status Bar" e "Show or Hide a Status Bar Item".
- Vale para todas as janelas na hora e fica no settings.json (statusBar.left e statusBar.right).
- Item escondido não custa nada: não mede, não vigia, não pergunta à rede.

### Medidas
- RAM e CPU são lidas a cada 2 s, só com o item à vista ou o cartão aberto; os processos, só com o cartão.
- As linhas mudadas são contadas 0,6 s depois da última mudança do git, fora da thread principal.

### Janela estreita e nada aberto
- Abaixo de 1000 pt fica o primeiro item da esquerda e os dois primeiros da direita; o resto vai para um
  "…", e escolher um deles abre o cartão dele ali.
- Sem projeto aberto, saem Projeto e Agentes.

## Estados
- **Dado ainda não lido:** o item mostra só o nome; o cartão diz "Medindo…".
- **Pasta sem repositório:** o cartão do projeto diz isso.
- **Nenhum item:** a barra continua com a altura dela; o botão direito ainda abre o menu.

## Casos de borda
- settings.json com item desconhecido ou repetido: ignorado, vira aviso; o resto vale.
- Uma barra de antes da versão 10 vira a nova uma vez; só o café fica, para quem o tinha.
- Outro Cadex aberto (uma cópia de teste) tem linha própria em "Quanto é o Cadex".

## Critérios de aceite
- [ ] Sem configuração: Projeto, Agentes, Navegador do agente e Conta; Este Mac, Máquinas, Celular e Atualização.
- [ ] Enviar pelo cartão muda o botão para "Enviado" e o ↑ some; recusado, o motivo aparece ali.
- [ ] Um agente pedindo permissão deixa Agentes âmbar, e "Ver o pedido" leva ao terminal dele.
- [ ] Com uma máquina desligada, a barra não muda de cor.
- [ ] Cartões, menus, dicas e folhas acompanham a opacidade da janela (`themes.md`).
- [ ] Com todos os itens ligados, o `make perf` fica no orçamento.
