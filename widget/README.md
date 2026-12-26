<div align="center">
  <img src="icon.png" alt="capybara" width="96" />
</div>

# Capybara: o widget

Widget de desktop que mostra quanto do limite do Claude você já gastou, troca de
conta sozinho e coloca os comandos do capybara em botões.

Windows 10/11. Precisa do Claude Code instalado, que é de onde vêm os dados.

## Rodar

Na raiz do repositório:

```cmd
capybara.cmd
```

Faz tudo: checa Node, instala dependências, baixa o binário do Electron, instala
o gerenciador de contas e abre o widget. Numa máquina nova é o único comando.

```cmd
capybara.cmd --build      gera widget\dist\win-unpacked\Capybara.exe
capybara.cmd --sem-cswap  pula a instalação do gerenciador
```

## Tela inicial

Só o essencial, sem rolagem:

- capivara de pixel art que dorme, trabalha e pega fogo conforme o consumo
- sessão de 5h e semana em %, da conta em uso
- **contas**: cada uma vira um bloco com apelido, plano (Pro / Max 5x), status
  do token e uma linha para cada limite (5h, 7d e os limites por modelo que a
  conta reporta), com barra, porcentagem e a hora em que zera, no seu fuso
- **por modelo · 7 dias**: tokens gastos e quanto já foi do limite semanal
- **atividade**: o que a troca automática e o próprio widget estão fazendo
  agora; clique para expandir
- mapa de 30 dias

O status do token sai do mesmo cache que o painel do gerenciador lê, sem chamar
nada: `vivo`, `token morto` (parou de responder), `erro`, `em espera` (de
castigo, com quanto falta), `leitura antiga` ou `sem leitura`.

A atividade é do **agora**. Abrindo o widget ela começa limpa: o que ficou da
sessão anterior não volta pra tela, e se ninguém estiver escrevendo no arquivo
ele é zerado de verdade. A primeira linha diz em que pé está a troca automática,
em que % ela troca e com qual estratégia, ou que está desligada.

Clicar no nome de uma conta troca para ela. Botão direito abre apelido, rotação,
slot, pasta fixa e remoção. Minimizado, o widget continua mostrando a conta em
uso, o plano, os dois limites e em qual das contas você está.

## A capivara

Os desenhos saem dos PNGs originais: um extrator lê o pixel art, separa cada
peça (bicho, estrelas, nuvens, água, zzz, brilho da varinha) e grava tudo em
`renderer/cenas.js` como faixas. Nada é desenhado à mão, e cada peça ganha
animação própria. Os olhos seguem o cursor, piscam, e a boca mastiga token.

| Quando | Quem aparece |
|---|---|
| ocioso | alterna entre quatro capivaras: de perfil, de frente, deitada e de óculos escuros |
| ocioso, até 10% | entra também a de chapéu de festa com balão, de quem quase não gastou |
| ocioso, 25% a 60% | entra também a boiando na água |
| trabalhando | capivara no laptop, teclando |
| executando | capivara com a varinha e a estrela cintilando |
| dormindo | capivara deitada soltando zzz |
| minimizado | paisagem da hora: sol de dia, lua e estrelas de noite |
| 85% | capivara de óculos fumegando: hora de trocar de conta |
| 90% | cara emburrada, de pálpebra pesada, balançando nervosa |
| 100% na sessão de 5h | chorando, com as duas lágrimas escorrendo |
| 100%, faltando mais de 1h pra zerar | debaixo do guarda-chuva, na chuva |
| acabou tudo | olhos rodopiando, com a semana no teto ou nenhuma conta com folga |

## Painéis (botões da barra)

| Botão | O que abre |
|---|---|
| ⇄ | contas e troca automática |
| GitHub | repositórios: quem está atrasado e atualizar |
| caixa | comandos do capybara |
| ⚙ | configurações do widget |

Todos navegam por menu, uma tela por vez.

**Contas**: ligar e desligar a troca automática, limite de troca e estratégia,
ajustes avançados, adicionar conta (a logada agora ou por token), pastas fixas,
backup, valores padrão e diagnóstico. Sem nenhuma conta guardada, o painel abre
com o botão **Adicionar conta** e esconde o que ainda não serve. Se o
gerenciador não estiver instalado, é isso que ele diz.

**Repositórios**: varre as pastas do `sources.json` (ou a pasta que contém o
repositório), agrupa em atrasados / com mudanças / em dia / sem resposta / sem
remoto e atualiza. O update segue o mesmo roteiro do `/capybara-pull`: `fetch
--all --prune --tags`, `pull --rebase --autostash`, submodules e Git LFS.
Arquivos que não estão no Git (soltos ou no `.gitignore`) e têm o mesmo nome de
um que está chegando são guardados em `.git/capybara-nao-rastreados/` antes, e
você é avisado. Submódulo com commit que só existe no seu computador fica como
está. Nada é apagado.

**Capybara**: sincronizar memória, drift por projeto, saúde da memória, diff e
restauração, skills, busca full-text, pastas do sync, diagnóstico, snapshot,
permissões e a suíte de testes.

## Atalhos e uma janela só

Ligado por padrão, o widget escreve dois atalhos `Capybara.lnk`: um em `Startup`
(sobe junto com o Windows) e um na área de trabalho (para abrir na mão).
Empacotado, os dois apontam para o `.exe`; rodando do código, para o Electron
com a pasta do widget como argumento. Desmarcar qualquer um dos dois em ⚙ apaga
o atalho correspondente. Se o OneDrive estiver ligado, a área de trabalho de
verdade é a dele, e o atalho vai para lá.

O ícone dos atalhos vem do `capybara.ico`, não do executável. O Windows guarda
o ícone por caminho e não percebe quando o `.exe` muda por dentro: apontando
para o `.ico`, arte nova é caminho novo e o atalho não fica preso ao desenho
antigo depois de reconstruir.

Ao abrir, o widget também garante que a troca automática esteja no ar com os
seus ajustes.

**Só um por vez.** Abrir de novo não cria uma segunda janela: a que já está
aberta vem para frente. Dois widgets brigariam pelo mesmo gerenciador de contas
e pelos mesmos arquivos de estado.

## Levar as contas pra outro PC

Em ⇄ → backup, ou no botão direito de qualquer conta em **exportar esta conta**.
O login viaja dentro do arquivo, então no outro PC a conta aparece pronta pra
usar, sem passar pelo login de novo.

- **Exportar todas as contas** leva a rotação inteira de uma vez
- **Exportar só uma** usa a conta escolhida no seletor
- **Importar de um arquivo** traz tudo que estiver nele

O arquivo sai como `contas.capybara` (o `.cswap` de exportações antigas continua
abrindo). No outro PC o gerenciador precisa estar instalado antes, o que o
`capybara.cmd` já faz.

Importar guarda as contas, mas não entra em nenhuma: depois, clique no nome da
que vai usar. A conta marcada é sempre a que está logada no Claude Code. Clicar
nela só faz alguma coisa se o login dela sumiu de lá ou se o arquivo trouxe um
mais novo.

Duas coisas importantes: o arquivo sai em **texto puro**, então quem tiver ele
entra na conta. Passe por pendrive e apague depois. E o login exportado **vale
por poucos dias**, então importe logo; passando disso, exporte de novo.

## Bandeja

O × esconde na bandeja em vez de encerrar. Um clique errado ali derrubava a
troca automática junto, e às vezes você só quer o widget fora da tela. O botão
da seta ao lado do × faz o mesmo, e alt+F4 também.

Na bandeja, clique no ícone para mostrar ou esconder. O botão direito abre o
menu com **Abrir**, **Esconder** e **Sair**, e esse Sair é o único que encerra
de verdade (junto com o desligar do Windows).

Quem prefere o comportamento antigo desmarca **fechar esconde na bandeja** em ⚙
e o × volta a encerrar.

## Quão rápido a troca reage

Três tempos se somam, e só dois são nossos:

| Etapa | Quanto | Quem manda |
|---|---|---|
| o gerenciador consultar a API de novo | 180–270s, ele mesmo ajusta conforme o uso sobe | o gerenciador |
| o widget disparar essa consulta no instante em que ela é liberada | até 4s | ⚙ → *manter o uso sempre fresco* |
| a troca automática avaliar e trocar | `autoswitch.intervalSeconds` (mínimo 15) | ⚙ → contas → avançado |

O número que aparece é sempre o que o gerenciador leu. O widget não estima
nada. Por isso, entre uma consulta e outra, o Claude pode mostrar uma
porcentagem maior que a daqui: é a leitura envelhecendo, não erro de conta. O
selo `leitura antiga` na conta avisa quando isso passa de 45min.

**Estratégia importa mais que o limite.** Com `consumo primeiro` a troca só sai
para uma conta que reseta *mais cedo* que a atual. Se a de agora já é a que
reseta primeiro, ela não troca nunca, nem a 100%, e o limite de troca nem chega
a ser consultado. Com `mais folga` ela troca ao passar do limite, para a conta
com mais espaço livre.

## Aquecer contas

O ciclo de 5h de cada conta **só começa a contar na primeira interação**. Uma
conta que nunca foi tocada não está com "5h cheias guardadas": ela está fria, e
o ciclo inteiro vai começar no minuto em que você precisar dela. Além disso, o
login OAuth parado envelhece — e conta com acesso cortado só aparece na hora do
aperto.

`contas > aquecer contas` faz uma chamada mínima (modelo `haiku`, prompt `ok`)
na conta **ativa**, quando a janela dela está parada.

> **Só a ativa, e é de propósito.** Aquecer as outras exigiria `cswap run`, que
> roda o Claude num perfil isolado; o Claude rotaciona os tokens lá dentro e
> nada sincroniza de volta pro cofre. O `cswap switch` passaria a gravar uma
> credencial já consumida — a conta parece viva na lista e morre na troca. Já
> aconteceu aqui; por isso a regra virou teste.

- **A conta ativa não muda.** A chamada vai pelo próprio `claude`, com o login que
  já está em uso, sem trocar de conta. Se o aquecimento morrer no meio, ninguém
  acorda logado na conta errada.
- **O sinal de "fria" é o reset, não a porcentagem.** Uma chamada curta continua
  marcando `0%`; quem diz se o ciclo está no ar é o `resets_at`.
- **Roda sozinho quando o widget abre**, 8s depois da troca automática subir.
  Desligue em `aquecer sozinho ao abrir o widget` se preferir manual.
- **Conta que falha mostra o motivo real** e fica 12h sem nova tentativa — sem
  isso, uma conta com o acesso cortado pela organização seria martelada a cada
  abertura.
- **Pausa entre contas** (`stagger`) desencontra os resets, em vez de deixar
  todas as janelas vencendo no mesmo minuto.

Pelo terminal, o mesmo trabalho: `renew.cmd` na raiz do repositório
(`--dry-run`, `--force`, `--only`, `--stagger`, `--quiet`).

## Como conversa com o gerenciador de contas

**Leitura** vem direto dos arquivos de estado dele, rápido e sem efeito
colateral. **Toda escrita** passa pelo CLI, um comando por vez, com lista fechada
de comandos e de opções e validação de argumentos. Por isso a atualização do
gerenciador de 0.24 para 0.25 não exigiu nenhuma mudança aqui.

O widget não guarda credencial nem faz login próprio: quem cuida disso é o
gerenciador.

## Limitações conhecidas

- **Só Windows**: empacotamento, atalho de inicialização e detecção de processo
  são específicos da plataforma.
- **Tokens não separam por conta.** Os `.jsonl` do Claude Code não guardam
  identificador de conta, então a contagem de tokens é a soma de todas. O % por
  conta é real e vem do gerenciador.
- **Empacotado longe do repositório**, os painéis de repositórios e de comandos
  ficam vazios: eles precisam dos scripts do capybara. Aponte com a variável
  `CAPYBARA_REPO`.

## Desenvolvimento

```cmd
npm start   roda em modo dev
npm test    parity + leitura + comandos + scripts + pull + smoke
```

| Arquivo | Responsabilidade |
|---|---|
| `main.js` | processo principal, janela, IPC, notificações, ações dos painéis |
| `preload.js` | ponte entre main e renderer (`contextBridge`) |
| `usage.js` | lê os `.jsonl` e calcula tokens, sessão, atividade |
| `swap.js` | lê o estado das contas e executa o CLI do gerenciador |
| `git.js` | varre e atualiza os repositórios |
| `capy.js` | roda os scripts do capybara |
| `autostart.js` | atalho na inicialização do Windows |
| `raiz.js` | acha a raiz do repositório, rodando do código ou empacotado |
| `renderer/` | UI: `index.html`, `pet.js`, `style.css` |

| Teste | O que cobre |
|---|---|
| `test/bridge-parity.js` | todo `window.api.x` usado existe no preload |
| `test/swap-read.js` | leitura do estado das contas, sem escrever nada |
| `test/primeira-conta.js` | sem o gerenciador, sem conta e com a primeira conta |
| `test/actions.js` | o argv que cada botão monta, sem executar comando |
| `test/capy.js` | execução e bloqueios dos scripts, em repositório de mentira |
| `test/git-pull.js` | pull real em repositórios descartáveis, seis cenários |
| `test/smoke/` | preload + renderer reais, cliques e o que aparece na tela |
