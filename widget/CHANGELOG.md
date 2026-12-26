# Mudanças

Formato: o que muda pra quem usa, do mais novo pro mais antigo. A versão segue
em `1.0.0` de propósito — o widget é distribuído junto do repositório, então o
que vale é o commit.

## Sem versão ainda (main)

### Corrigido: comandos que paravam no meio

- `status.cmd` e `doctor.cmd` em uma pasta baixada como ZIP agora vão até o fim e
  avisam que ela não recebe versão nova.
- `settings.json` vazio não impede mais de instalar as skills e o hook.
- `renew.cmd` não para mais quando o `cswap` ou o `claude` escrevem um aviso.

### Corrigido: a sessão de quem usa muitas horas seguidas

- Depois de mais de 12 horas sem uma pausa de 5, os tokens da sessão e a hora do
  reset saíam errados. As porcentagens das suas contas não mudam: elas vêm da
  Anthropic.

### Corrigido: acentos no painel de comandos

- A saída aparecia com letras quebradas, como em "configura��o". Agora chega
  inteira.

### Corrigido: o atalho com OneDrive

- Com o Windows em português e a área de trabalho no OneDrive, o atalho ia para uma
  pasta que ninguém vê. Agora ele vai para a que aparece na tela.

### Segurança: a trava que segura senhas antes do commit

- Pega também o token novo do GitHub, que começa com `github_pat_`, e o segredo de
  um arquivo que você já apagou do disco mas ainda ia no commit.

### Corrigido: capybara em pasta com acento, `&`, `^`, `!` ou `%` no nome

- Com acento, `^` ou `%`, os comandos não rodavam fora da pasta dele.
- Com `&` ou `^`, o envio ao fechar a sessão e a skill do começo falhavam sem
  aviso. Com `!`, o `capybara.cmd` não abria.
- Quem já instalou em uma pasta assim roda uma vez `.\skills.cmd install` e, se usa
  as memórias, `.\install-hook.cmd`. Depois abre outro terminal.

### Corrigido: instalar e tirar as skills e os hooks

- `skills.cmd install` apagava skill sua com nome igual ao de uma do capybara sem o
  prefixo, como `brainstorming`. Agora ele só mexe nas `capybara-*`.
- Comando de outro programa que estivesse no mesmo grupo do hook, no
  `settings.json`, sumia ao instalar ou tirar. Agora fica.

### Corrigido: voltar a pedir permissão

- `permissions.cmd revoke` dizia que o Claude Code tinha voltado a perguntar, mas
  as regras do `grant-all` continuavam liberando tudo. Agora elas saem, e as que
  você criou ficam.

### Corrigido: memórias em mais de um PC

- Uma anotação que não subiu na primeira tentativa passava a valer como antiga: o
  envio seguinte pulava ela, e o `update.cmd` trocava pela versão velha.
- Conversa guardada não volta mais para uma cópia mais curta vinda de outro PC.
- Apagar a última skill, agente ou comando de uma pasta também tira da cópia.
- Memória em subpasta ia para a cópia e nunca voltava. Agora volta.
- No Linux e no macOS, skill baixada com `git clone` e pasta em link entram na
  cópia.
- Quando o Git recusa os arquivos, o envio avisa em vez de dizer que deu certo.

### Corrigido: atualizar projeto não passa por cima de arquivo seu

- Um arquivo do `.gitignore`, como o `.env`, era trocado pelo que chegava com o
  mesmo nome, sem aviso. Agora o seu vai para `.git/capybara-nao-rastreados/` e a
  tela diz onde ficou, também em **Atualizar atrasados**.
- Submódulo com commit que só existia no computador voltava para trás. Agora ele
  fica como está, e a tela diz qual.
- Projeto que recomeçou do zero no servidor não é mais mexido.
- Um segundo remoto fora do ar não impede mais de atualizar.

### Corrigido: o menu da conta logo depois de mudar de slot

- Por alguns segundos a tela ficava com a numeração antiga, e **remover** podia
  apagar o login de outra conta. Agora ela atualiza na hora, e um pedido feito
  com a lista velha é recusado.

### Corrigido: importar com "Sobrescrever contas que já existem"

- Conta que você tinha tirado da rotação voltava para ela, e o limite e a
  prioridade sumiam. Agora do arquivo só vêm o login e o apelido.

### Corrigido: Salvar do auto-switch gravava valores que não eram os seus

- Aberto logo que o widget iniciava, o painel mostrava os valores de fábrica, e
  salvar gravava eles por cima dos seus. Depois do ↺, o valor antigo voltava.

### Corrigido: Checar agora, Simular, Exportar e Ativar auto-switch

- **Checar agora** e **Simular** diziam que a conta estava tranquila mesmo durante
  a espera entre trocas ou sem leitura de uso. Agora dizem o motivo.
- **Exportar todas as contas** avisa quando alguma ficou de fora por não ter login
  guardado.
- Sem o gerenciador de contas instalado, o widget dizia que a troca automática
  tinha sido ligada, sem nada rodando.

### Corrigido: Verificar dizia "tudo em dia" sem internet

- Agora ele diz quais projetos não responderam, e eles ficam no grupo **sem
  resposta** em vez de **em dia**.

### Segurança: nome de branch, de pasta e apelido entram na tela como texto

- Um projeto com HTML no nome da branch podia rodar código dentro do widget. A
  janela também passou a recusar qualquer script que não seja dela.

### Corrigido: a mensagem de aquecer contas

- As contas fora de uso apareciam como "já quente", mesmo paradas, e a simulação
  dizia que tinha aquecido. Agora a mensagem fala só da conta em uso, e clicar em
  outra explica que é preciso entrar nela antes.

### Corrigido: gerenciador de contas instalado pelo Python da Microsoft Store

- O widget não olhava a pasta onde esse Python guarda os programas, e as contas
  ficavam sem leitura. Agora ele acha.

### Corrigido: os botões de trocar dizem o que aconteceu

- **Ir para a conta com mais folga**, **Rotacionar para a próxima** e **Próxima
  disponível** diziam que tinham trocado mesmo quando a conta era a mesma. Agora
  mostram em qual conta ficou, ou por que não trocou.
- Depois de um `/login` em outra conta guardada, rotacionar não saía do lugar.

### Corrigido: importar contas

- A tela dizia "contas importadas" mesmo quando nenhuma tinha entrado. Agora ela
  diz quantas entraram, quantas já estavam aqui e o que fazer em seguida.

### Corrigido: compactar com um painel aberto

- O painel ficava espremido na janela pequena. Agora ele some e volta igual
  quando você expande, com o que você já tinha digitado.
- O botão de compactar também aparece nas configurações.

### Corrigido: um painel por vez

- Abrir repositórios, contas ou configurações com o painel de comandos aberto
  mostrava os dois, um embaixo do outro.

### Corrigido: o botão das skills

- **Sincronizar skills** pedia ao script um comando que não existe, e a resposta
  era o texto de ajuda. Agora o botão é **Instalar skills** e faz o mesmo que
  `skills.cmd install`.
- **Listar** deixava a primeira skill de fora.

### Corrigido: cadastrar token com apelido

- Com um apelido preenchido, **Registrar token** sempre dava erro. Agora a conta
  é guardada e o apelido é gravado em seguida. Se o apelido já for de outra
  conta, a tela diz que o token entrou e o apelido não.
- O token não aparece mais na tela enquanto você digita, nem na lista de
  processos do computador.

### Corrigido: adicionar conta em um slot que já tem dono

- A tela dizia "conta adicionada" mesmo quando nada tinha sido adicionado. Agora
  ela diz de quem é o slot, em vermelho, e mantém o que você digitou. O mesmo
  vale para o token.
- Também diz quando a conta já estava guardada e só o login foi atualizado,
  quando o apelido é de outra conta e quando o Claude Code está sem login.
- Mover para um slot com dono troca as duas de lugar. Agora a tela avisa.

### Corrigido: a conta marcada é a que está no Claude Code

- O widget marcava a conta que o `cswap` anotou por último, e ela podia não ser
  a que está logada: acontece depois de importar contas em um PC novo ou de usar
  `/login`. Agora vale o login de verdade.
- Clicar na conta marcada não fazia nada. Agora o clique entra com ela quando o
  login dela sumiu do Claude Code, ou quando você importou um mais novo. Se ela
  já está em uso, nada muda.
- Sem conta em uso, a tela diz para clicar no nome de uma. Se o login do Claude
  Code não está na lista, oferece adicionar antes de trocar.
- "Checar agora", "Simular" e o aquecimento avisam quando não há conta em uso.
  Antes respondiam que estava tudo certo.

### Corrigido: a primeira conta entra pelo widget

- Sem conta nenhuma, o painel ⇄ dizia "não encontrado" mesmo com o gerenciador
  instalado, e não havia como adicionar a primeira. Agora ele mostra o botão
  **Adicionar conta**, e a tela inicial também.
- "Não encontrado" só aparece quando o programa falta mesmo. Instalou com o
  widget aberto? O painel aparece sozinho, sem reabrir.
- Sem conta, a troca automática não sobe mais à toa.
- Tirar a última conta limpa o e-mail e as porcentagens dela da tela.
- Quando não dá para ler as contas, o motivo aparece. Antes ele ficava escondido.

### Corrigido: contas no Linux

- O widget lê as contas na mesma pasta que o `cswap` usa em cada sistema. No
  Linux elas só apareciam abrindo com `XDG_DATA_HOME` definido.

### Corrigido: envio de memórias desligado ou parado

- Com o envio desligado neste PC, o `capybara-memory` sai da lista de projetos e
  do "Atualizar atrasados".
- Quando o sync falha ou não roda, o painel mostra "envio parado" e há quanto
  tempo foi o último envio que deu certo. Antes aparecia "último sync agora", em
  verde.

### Corrigido: uso, contas e painel de projetos

- Apagar a pasta de conversas com o widget aberto não prende mais o processador.
- Relógio do Windows adiantado não apaga mais o histórico de uso.
- Conta por chave de API não faz mais o `cswap` rodar a cada minuto.
- A troca automática sobe logo na abertura, mesmo se a primeira consulta de
  processos falhar.
- O painel de projetos abre na hora, mesmo com a varredura automática rodando.
- Mordida interrompida por outra cena não fica mais presa na memória.

### Corrigido: o cofre não perde mais a credencial da conta

- O resync de 20 min copiava o login vivo pro cofre sem conferir nada. Quando o
  Claude apaga os tokens do login (depois de o servidor recusar a renovação),
  essa cópia vazia ia pro cofre por cima da boa — e a conta morria na próxima
  troca, mesmo parecendo viva no painel.
- Agora o resync só grava se o login vivo é da mesma conta e organização, tem
  token, não tem menos token que o cofre e não é de uma geração mais velha que a
  do cofre. Quando o cofre já está em dia, nem chama o `cswap add`. Quando pula,
  avisa na atividade o que houve e como recuperar (`/login` + `cswap add --slot N`).
- Conta desativada da rotação não é mais religada pelo resync.
- Conta com o cofre vazio aparece como **sem credencial**, em vez de "leitura
  antiga".

### Corrigido: só uma troca automática rodando

- Ao acordar o PC, a listagem de processos às vezes estoura o tempo e o widget
  achava que a troca automática tinha caído — subia outra. Na abertura, duas
  verificações ao mesmo tempo subiam duas. Chegaram a rodar quatro juntas,
  disputando o mesmo token.
- Agora listagem que falha conta como "não sei" e nada sobe (confere de novo em
  1 min; se continuar falhando por 5 min e o auto salvo não estiver vivo, sobe
  um). Vigia, botão de ligar e botão de parar passam pela mesma fila, e o parar
  derruba o loop inteiro, não só o primeiro processo.

### Corrigido: aquecer só a conta ativa

- A primeira versão aquecia **todas** as contas via `cswap run`. Isso **derruba
  o login** delas: o `cswap run` roda o Claude num `CLAUDE_CONFIG_DIR` isolado,
  o Claude rotaciona a família de tokens lá dentro e nada sincroniza de volta
  pro cofre. O `cswap switch` passa a gravar uma geração já consumida e o
  servidor responde 401 pra sempre — a conta parece viva na lista (o uso vem do
  perfil de sessão) e morre quando você troca pra ela.
- Agora só a conta **ativa** é aquecida, falando com o `claude` direto. Nela a
  chamada vai pro login vivo, que o cswap mantém em dia. As outras são puladas
  de propósito, mesmo com forçar.
- `renew.cmd --diagnostico` lista contas com o cofre desatualizado e imprime o
  comando de recuperação (`CLAUDE_CONFIG_DIR=<perfil> cswap add --slot N`).

### Aquecer contas

- Tela nova em `contas > aquecer contas`. Faz uma chamada mínima em cada conta
  só pra iniciar a janela de 5h e renovar o login — o ciclo de 5h só começa a
  contar na primeira interação, então chegar no PC com todas frias custa a
  primeira janela inteira.
- Roda sozinho quando o widget abre, e só nas contas com a janela parada. Dá pra
  desligar em `aquecer sozinho ao abrir o widget`.
- A conta ativa nunca muda: tudo passa por `cswap run`, que isola a sessão num
  `CLAUDE_CONFIG_DIR` próprio.
- Cada conta mostra o próprio estado — `no ar`, `fria` ou `sem acesso`. Quem
  falha exibe o motivo real no tooltip (login vencido, org sem acesso) e só é
  tentada de novo depois de 12h, pra não martelar conta morta a cada abertura.
- Clicar numa conta da lista aquece só ela.
- Fora do widget: `renew.cmd` na raiz do repositório faz o mesmo pelo terminal.

### Interface

- Tema igual ao `[data-theme="dark"]` do lucas-lima.xyz: fundo `#121212`, borda
  `#27272a`, branco como cor de marca. Sem laranja.
- Topo com `capybara` no canto (abre o site) e o e-mail da conta na linha
  seguinte, inteiro.
- Cada conta virou um bloco: apelido, plano (Pro / Max 5x) e uma linha por
  limite — 5h, 7d e os limites por modelo — com barra, porcentagem e a hora em
  que zera.
- `por modelo · 7 dias` mostra também quanto já foi do limite semanal daquele
  modelo, inclusive de modelos sem gasto no período.
- Bloco `atividade` com o que a troca automática e o próprio widget fazem, em
  tempo real, expansível.
- Modo compacto mostra plano, os dois limites e em qual conta você está.
- Estado vazio explicando o que fazer quando não há gerenciador de contas.
- Nenhum nome de ferramenta interna aparece na interface.

### A capivara

- O mascote do Claude saiu; entraram as capivaras de pixel art, extraídas dos
  PNGs originais por código — nada desenhado à mão.
- Ocioso alterna entre quatro: de perfil, de frente, deitada e de óculos
  escuros. Executando, a capivara aparece com a varinha e a estrela cintilando.
  Trabalhando, no laptop. Dormindo, soltando zzz. Minimizado, a paisagem da
  hora — sol de dia, lua e estrelas de noite.
- Cada peça do desenho tem animação própria: estrelas piscam fora de compasso,
  nuvens passeiam, a água corre, a varinha balança e o reflexo atravessa os
  óculos escuros.
- Os olhos seguem o cursor e piscam sozinhos — os dois, quando a capivara está
  de frente. A boca mastiga cada token que chega.
- Aperto tem cara própria: 90% emburrada de pálpebra pesada, 100% chorando com
  as lágrimas escorrendo, e uma quarta pra quando acabou tudo — semana no teto
  ou nenhuma conta com folga — de olhos rodopiando.
- No teto, se ainda faltar mais de uma hora pra zerar, ela senta debaixo do
  guarda-chuva e a chuva cai gota a gota.
- O rodízio de ocioso acompanha o consumo: até 10% entra a de chapéu de festa
  com balão flutuando, entre 25% e 60% entra a boiando na água.

### Painéis

- **Contas**: ligar/desligar a troca automática, limite, estratégia, ajustes
  avançados, adicionar conta, pastas fixas, backup, valores padrão e
  diagnóstico. Tudo que dava pra fazer no terminal.
- **Repositórios**: varre os projetos git, agrupa por situação e atualiza. O
  update segue o roteiro do `/capybara-pull` e guarda arquivos soltos que
  colidiriam, em vez de falhar.
- **Capybara**: sincronizar memória, drift, saúde, diff e restauração, skills,
  busca, pastas do sync, diagnóstico, snapshot, permissões e testes.

### Comportamento

- **A atividade estava fora de ordem.** A saída da troca automática só traz
  hora, sem data, e o arquivo atravessa a virada do dia. Tudo era carimbado com
  hoje, então as linhas da noite anterior iam pro fim da lista e escondiam as de
  agora. A data agora é reconstruída de trás pra frente, e linha que não é de
  hoje mostra o dia.
- **Atividade é o agora.** Abrindo o widget ela começa limpa, e o arquivo é
  zerado de verdade quando ninguém está escrevendo nele. A primeira linha diz em
  que pé está a troca automática: em que % troca e com qual estratégia — ou que
  está desligada.
- **Status do token em cada conta**: vivo, token morto, erro, em espera (com
  quanto falta) ou leitura antiga. Sai do mesmo cache que o painel do
  gerenciador lê, sem chamar nada.
- **A troca automática sobe com o intervalo que está gravado** (`--interval`,
  mínimo 15s), não mais no padrão de 60s. Menos tempo entre a leitura nova
  chegar e a troca acontecer.
- **Manter o uso fresco passou a vir ligado.** O gerenciador só consulta a API a
  cada 180–270s; ligado, o widget dispara essa consulta no instante em que ela é
  liberada, em vez de esperar o próximo tick da troca automática.
- **A troca automática tem vigia.** Subir ela só na abertura não bastava: se
  caísse no meio do dia, ninguém percebia até o limite estourar. Agora é
  conferida a cada minuto e sobe de novo se tiver caído.
- **Levar contas pra outro PC ficou na mão.** A tela de backup separou o
  exportar todas do exportar uma só, e o botão direito de qualquer conta ganhou
  **exportar esta conta**. O arquivo passou a sair como `contas.capybara`, e o
  `.cswap` de antes continua abrindo.
- **O × agora esconde na bandeja** em vez de encerrar, e o mesmo vale pro
  alt+F4. Um clique errado ali derrubava a troca automática junto. Sair de
  verdade é pelo menu da bandeja. Dá pra voltar ao comportamento antigo
  desmarcando a opção em ⚙.
- **Só uma janela por vez.** Abrir de novo traz a que já está aberta pra frente,
  em vez de subir um segundo widget brigando pelos mesmos arquivos de estado.
- Atalho na área de trabalho, além do de inicialização. Os dois saem do mesmo
  lugar e podem ser desligados separados em ⚙.
- A janela tem ícone próprio: sem ele o Windows mostrava o do Electron no
  alt-tab e ao minimizar.
- Começa junto com o Windows e liga a troca automática junto.
- A janela fica onde você deixou, em qualquer monitor.
- Erros do processo principal vão pra `~/.capybara/erros.log`.
- O alerta de limite usa o mesmo número que a tela mostra.

### Fora

- Removido o login próprio do widget e o escopo `org:create_api_key` junto.
  Quem cuida de conta é o gerenciador.
