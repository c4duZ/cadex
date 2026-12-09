# 0044 — O Cadex Web em HTTPS pelo `tailscale serve`, e avisos por Web Push

Data: 2026-12-09 · Status: aceita (o dono, 2026-12-09: "Sim, com push"; ligou o Serve na tailnet e
aprovou o desenho) · Completa `docs/adr/0043-cadex-web-on-the-tailnet.md` · Segue as regras do
`tailscale serve` do `docs/adr/0030-installed-tailscale.md` · Spec `docs/spec/web.md` · Plano
`docs/plans/41-cadex-web.md`, fase F

## Contexto
O dono quer o aviso no telefone quando um agente espera por ele ou termina, com a página fechada.
No iPhone isso só existe para uma página posta na tela de início e servida em HTTPS (Web Push, iOS
16.4+). A página do ADR 0043 é HTTP, no IP 100.x, e confere cada aparelho pelo WhoIs.

O HTTPS de um nome `.ts.net` vem do `tailscale serve`, que recebe o telefone e repassa a uma porta
local deste Mac. Quem conecta no Cadex passa a ser o próprio Tailscale: o WhoIs veria só o Mac. O
Serve, em compensação, acrescenta à requisição quem é o usuário (`Tailscale-User-Login`).

Testado no Mac do dono em 2026-12-09 (Tailscale 1.104.7), com o Serve ligado na tailnet: o
certificado do nome `.ts.net` foi aceito pelo `curl`, e uma requisição que mandou
`Tailscale-User-Login: intruso@example.com` chegou ao servidor local com o login verdadeiro do dono;
o Serve troca o cabeçalho que vem de fora pelo que ele sabe.

## Decisão
- **HTTPS pelo `tailscale serve` do dono**, ligado pelo Cadex só com `web.https`, numa porta HTTPS
  configurável (`web.httpsPort`, 8443 por padrão, para deixar a 443 aos compartilhamentos), e
  desligado só o que o Cadex ligou (ADR 0030: nunca `serve reset`). O Serve tem de estar ligado na
  tailnet uma vez, pelo dono, no painel do Tailscale; sem ele o Cadex diz isso e o link para ligar.
- **Uma segunda porta, só em 127.0.0.1** (`web.port` + 1), que só o Serve usa. Cada requisição
  precisa do `Tailscale-User-Login` do dono deste Mac; sem ele, ou com outro, 403. É a única coisa do
  Cadex Web no loopback: a porta HTTP continua só no 100.x com WhoIs, como no ADR 0043.
- **A mesma página nos dois endereços.** Em HTTP ela faz tudo menos os avisos; em HTTPS, posta na
  tela de início, pede a permissão de avisos num botão (o iOS só pergunta a partir de um toque).
- **Web Push com a chave do Mac.** O Mac gera uma chave VAPID (P-256) e guarda no arquivo dele, só
  legível pelo dono; cada telefone que aceita avisos manda a sua inscrição (o endereço do push da
  Apple e as chaves dele). Cada aviso é cifrado para aquele telefone (RFC 8291, aes128gcm) e assinado
  com a chave VAPID (RFC 8292); vai aos servidores de push da Apple, que repassam sem ler.
  CryptoKit do macOS, sem dependência.
- **O que vira aviso:** um agente esperando o dono (permissão, pergunta) e um agente que terminou.
  O texto é o que a fila do Mac já mostra; tocar abre a página no terminal dele.

## Consequências
- O primeiro serviço de fora que o Cadex usa. Sai do Mac só o aviso cifrado, para o endereço que o
  próprio telefone deu, e só com `web.https` ligado e um telefone inscrito.
- Um programa rodando no Mac como o dono pode falar com a porta do loopback fingindo o cabeçalho.
  Ele já lê os arquivos do dono; a porta não dá a ele nada que já não tivesse.
- Trocar a porta HTTPS ou a HTTP muda o endereço: a página posta na tela de início tem de ser posta
  de novo. O guia do telefone e o guia de configurações do agente dizem isso.
- Sem o Serve na tailnet, ou numa tailnet que o proíbe, a página segue em HTTP, sem avisos.
