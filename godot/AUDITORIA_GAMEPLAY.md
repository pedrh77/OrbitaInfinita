# Órbita Infinita 2.0 — auditoria de gameplay

**Base** · Godot 4.6.3, V2 Alpha no commit `67bb550`. Escopo desta entrega: inventário, prioridades e plano de teste. A futura branch `experimento/feedback-e-treino` fica condicionada ao gate da V2 e ao aceite do proprietário.

## O que já existe

| Área | Estado da V2 | Onde evoluir |
| --- | --- | --- |
| Mira e controle | Entrada por toque, mouse e teclado, dono único do gesto, física a 120 Hz, previsão a cada 50 ms, desaceleração durante a mira e câmera interpolada. | O resultado da previsão depende da cor e a potência carece de indicação explícita. Testar cancelamento, perda de foco e redimensionamento sem remontar a partida. [Entrada e previsão](ui/flight_view.gd#L900), [simulação](core/flight_model.gd#L107) |
| Lançamento e pouso | O lançamento produz rastro, áudio e partículas. Pousos concedem poeira, classificam precisão e acumulam combo. | Lançamento e pouso compartilham o mesmo efeito de partículas. O primeiro pouso perfeito ainda carece de um sinal inequívoco. Corrida, combo e recorde disputam a mesma área de feedback. [Lançamento](ui/flight_view.gd#L970), [feedback de pouso](ui/flight_view.gd#L1095) |
| Derrota e reinício | A derrota mostra pousos e reconhece recorde, empate ou próxima meta. `Jogar novamente` já reinicia em uma ação. | O modelo possui o estado `LOST`, mas descarta a causa. O resumo atual carece do motivo, do melhor combo e da poeira da viagem. Preservar o botão direto, a continuação e o tratamento de escudos. [Perda no modelo](core/flight_model.gd#L130), [tela de resultado](ui/flight_view.gd#L1192) |
| Primeira partida e acessibilidade | O menu e o HUD dão dicas curtas. Há som liga/desliga, perfis gráficos e teto opcional de 30 FPS na Econômica. | Falta uma rota de treino opcional e repetível. Também faltam controles dedicados de intensidade visual, volume e vibração. Usar sinais de risco legíveis sem depender da cor ou do som. [Menu e controles](ui/flight_view.gd#L238), [preferências](ui/flight_view.gd#L591) |
| Mundo procedural | Setores por seed, alvos móveis, ameaças por nível, corredor geométrico, preparação em etapas e reciclagem de entidades. Corrida Estelar já existe. | O corredor é um filtro de posicionamento. A suíte de mil setores mede repetibilidade e limites da geração. Viabilidade de rotas com o integrador precisa de fixtures específicas. Biomas, eventos extras e escolhas de risco ficam para outro incremento. [Gerador](world/sector_generator.gd), [streaming](core/sector_stream.gd), [regressões](tests/run_all.gd#L107) |
| Progressão | Hangar, nove naves, seis rastros, consumíveis, seis missões diárias e save rotativo. | Atlas, histórico, conquistas e maestria ainda são propostas. O treino deverá manter o estado da viagem separado de saldo, missão e recorde. [Progresso e persistência](core/progress.gd) |
| Plataforma | Exportações Web e Android. O plugin contém UMP, anúncio intersticial, poeira premiada e continuação. | Confirmar consentimento, recompensa única, retorno à viagem correta e atualização assinada preservando dados no aparelho. A leitura do save antigo no Android exige a identidade do aplicativo original. [Plugin Android](platform/android/src/main/java/com/orbita/infinita/platform/OrbitaPlatform.java), [resultado e anúncios](ui/flight_view.gd#L814) |

## Gate antes do Experimento A

As **41 verificações headless da V2** passaram em nova execução. Cobrem trajetória amostrada, pousos em diferentes frequências de apresentação simuladas, ownership de entrada, pausa, seed, streaming, persistência e compra. A build otimizada tem APK debug e exportação Web. A evidência de execução no MatePad documenta o protótipo Godot, enquanto a coleta física reproduzível da versão otimizada segue pendente. A rodada Web otimizada disponível teve interrupções e fica fora da baseline de desempenho. [Suíte atual](tests/run_all.gd), [estado da V2](V2.md)

Antes de mudar gameplay:

1. Fazer a baseline da V2 com uma revisão identificada, build e hash, versão da engine, perfil, resolução e seed. Medir menu, mira, voo, pouso, troca de setor e reinício no MatePad. Registrar abertura fria e quente, janela de apresentação, tempo de quadro p95/p99, alocações ou PSS, picos e retorno do background. No navegador, repetir em aba ativa e anotar dispositivo, renderizador, viewport e cache.
2. Cobrir com fixtures o limite de pausa de 250 ms, a corrida no último passo do cronômetro, fase quântica seguida de perigo e pouso, prioridade do escudo, retomada após anúncio e mudança de dimensões na mesma orientação. A previsão e o voo devem concordar para as situações cobertas sem alterar o mundo ao prever.
3. Verificar atualização assinada sobre uma instalação anterior no Android. Conferir saldo, recorde, itens, missões e preferências antes/depois. Em Web, verificar recarga, persistência e leitura apenas na origem esperada. Usar anúncios de teste para consentimento, prêmio, cancelamento e falhas.
4. Registrar o resultado do gate para o proprietário. A meta técnica do plano mestre no aparelho de referência a 60 Hz é p95 de apresentação ≤ 17 ms e p99 ≤ 20 ms em regime estável. As metas de experiência propostas abaixo servem para detectar atrito, com calibração após a primeira rodada.

## Backlog priorizado

| Ordem | Entrega | Critério de aceite |
| --- | --- | --- |
| P0 · Base | Completar o gate da V2. | Build e cenários reproduzíveis, fixtures de estado e baseline física documentadas. |
| P0 · A1 | Feedback de mira, lançamento e pouso. | Força legível, risco e pouso identificáveis também por forma ou texto, e distinção entre saída, pouso normal e perfeito. O jogador consegue lançar de novo durante efeitos decorativos. |
| P0 · A2 | Causa de derrota, resumo e reinício. | Modelo registra o desfecho efetivo. Resumo mostra causa, pousos, melhor combo, poeira da viagem e condição de recorde, mantendo o reinício em uma ação. Uso de escudo recupera a nave; continuação válida retoma a viagem correta uma única vez. |
| P0 · A3 | Treino opcional. | Uma rota fixa com dicas de força, mira, pouso e erro. Entrada fácil pelo menu e saída a qualquer momento. Pode refazer. Em testes automatizados, concluir ou sair do treino conserva saldo, recordes, itens, missões e contagem de viagens. |
| P0 · A4 | Preferências e teste de experiência. | Efeitos essenciais legíveis com som desligado e movimento reduzido. Volume e vibração com controle quando disponível. Em navegador e tablet, gestos e teclado continuam respondendo com efeitos ativos. |
| P1 · B | Rotas e escolhas temporárias. | Rota segura com testemunha de pouso no integrador e caminho alternativo claramente sinalizado. Testar três melhorias temporárias com limites, prioridade sobre consumíveis e reset. Multiplicadores e cadência da proposta entram como hipóteses separadas. |
| P1 · C | Dois biomas e até dois eventos novos. | Biomas visual e funcionalmente distinguíveis, eventos testados isoladamente e Corrida Estelar preservada. Streaming determinístico, recompensas únicas e rota inicial verificável por seed. |
| P2 | Atlas, histórico limitado e experimentos posteriores. | Descobertas por ID sem retroatribuição sem evidência. Histórico limitado por tamanho. Fantasma, desafio diário, modo zen e maestria avaliados separadamente. |

## Plano de teste de experiência

**Amostra inicial proposta** · 5–8 voluntários consentidos com pouca familiaridade com o jogo. Recrutar só com autorização. Usar a V2 atual como referência e, depois do gate, comparar com o Experimento A em ordem alternada entre as pessoas. Registrar resultados localmente por sessão; coletar nomes e telemetria fica fora deste plano.

| Tarefa | Observação |
| --- | --- |
| Abrir e iniciar uma viagem sem instrução externa | Tempo até primeira interação, primeira mira válida, lançamento e primeiro pouso. Anotar onde a pessoa hesita e se reconhece a direção e a força. |
| Reconhecer risco e distinguir pousos | Pedir que indique o que espera da trajetória e diga o que aconteceu após um pouso normal ou perfeito. Repetir sem som e sem depender das cores. |
| Perder, interpretar e decidir o próximo passo | Observar se diferencia colisão, mina e saída da área quando aplicável. Conferir se o resumo ajuda a apontar um ajuste para a próxima tentativa e se o reinício permanece imediato. |
| Encontrar ou refazer o treino | Verificar se treino e partida normal são reconhecidos como caminhos opcionais. Conferir saída durante uma mira e ausência de efeitos no progresso. |
| Usar o jogo em condições reais | Testar toque Android, mouse e teclado no navegador, segundo dedo, mudança de foco, orientação, cap de 30 FPS e qualidade Econômica. |

**Leitura dos resultados** · organizar por tarefa e tipo de controle. Registrar tempos por sessão, erros recorrentes, feedback durante a ação e relatos de injustiça. Separar resultados de pessoas, testes automatizados e benchmark. Uma amostra pequena serve para orientar ajustes, com alcance limitado para retenção ou aprovação do produto.

**Isolamento** · manter o Experimento A em branch própria, com parâmetros visuais e treino desativáveis no build experimental. Usar a mesma física, seed e contabilidade quando houver comparação. A avaliação encerra com aprovação antes de iniciar rotas, melhorias de viagem e biomas.
