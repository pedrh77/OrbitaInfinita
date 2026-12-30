# Integração visual da V2 Godot

Base local `3734826`, branch `experimento/exploracao-v2`. Todos os testes e as novas capturas foram gerados com Godot 4.6.3 stable em Windows. O laboratório do ZIP orientou a composição e forneceu os PNGs de planetas e naves e a textura de fundo. A V2 usa um atlas compacto para essa arte. A fonte continua sendo a Space Grotesk já licenciada na V2.

## Etapa A · Arte, nave e salto

- Planetas texturizados, anel orbital do sistema no menu, nave equipada em arte própria, destinos com dois arcos e marcadores de perigo legíveis. A paleta continua desvinculada de risco e prêmio.
- Fundo rasterizado compartilhado, partículas reutilizadas, textura de cenário e atlas preparados em etapas. Android usa ResourceLoader assíncrono e a Web carrega um recurso por etapa, com o desenho clássico disponível enquanto a textura chega.
- Mira neutra, cancelamento pelo retorno do gesto, contato previsto no treino e anel no contato real. A ajuda recorrente da mira desaparece após o primeiro pouso normal da sessão. O enquadramento da arte orbital muda a câmera de desenho, preservando a câmera usada na física e nos limites do voo.
- O modo clássico é acessível em **Ajustes → Visual** e também com `--visual-classico` após o separador `--` do executável Godot. Ele restaura o fundo, os planetas, a nave, o destaque e a apresentação de mira anteriores. As novas telas e o progresso continuam disponíveis nos dois estilos.

## Etapa B · Catálogo e resultado

- Hangar com nove naves, seis rastros e os dois itens reais. Selecionar abre a prévia. A compra exige confirmação e permite cancelar. Comprar e equipar são operações distintas. Os consumíveis continuam usando o catálogo original.
- Atlas em regiões, planetas e eventos, com as dez entradas e prévia da seleção. Informações desconhecidas ficam ocultas. Histórico preserva até vinte registros e indica incompatibilidade quando uma trajetória antiga não pode ser reproduzida.
- A melhoria de viagem tem seleção, descrição, confirmação e opção de seguir. O resumo destaca pousos e mostra até cinco chegadas reais mantidas em memória. Os registros históricos mantêm os campos anteriores.
- Fantasma desenhado como contorno tracejado. Missões só mostram a ação de resgate quando atingem a meta. Ajustes agrupam jogo, acessibilidade, áudio, gráficos e privacidade.

## Etapa C · Estudo separado

`experiments/crystal_detour.gd` é um estudo executável fora do fluxo de jogo e excluído dos presets de distribuição. Ele usa sorteio próprio, valida uma rota direta em cada destino e procura um desvio físico para recolher a reserva e pousar sem melhoria. O estudo só propõe a posição de uma reserva. O valor real de 35 e a cadência continuam na implementação da V2. A alteração de mapa e a gravação de replay experimental ficam pendentes se a proposta avançar para partidas reais.

A amostra encontrou 25 desvios válidos em 96 casos. Nos 71 restantes, o resultado foi vazio e a posição original continuou disponível. O estudo não foi conectado ao gerador nem ao streaming. O custo de preparação em aparelho e o comportamento de jogadores ainda precisam ser medidos antes de uma integração.

## Arquivos

| Área | Arquivos |
| --- | --- |
| Mundo e feedback | [flight_view.gd](ui/flight_view.gd), [orbital_theme.gd](ui/orbital_theme.gd), [flight_model.gd](core/flight_model.gd) registra o contato sem alterar o integrador. |
| Recursos | [Atlas orbital](assets/orbital_theme_atlas.png), [céu](assets/orbital_theme_sky.jpg) e metadados de importação. |
| Hangar e Atlas | [hangar_panel.tscn](ui/hangar_panel.tscn), [atlas_panel.tscn](ui/atlas_panel.tscn), [catalog_panel.gd](ui/catalog_panel.gd) e [progress.gd](core/progress.gd). |
| Melhoria e resultado | [upgrade_panel.tscn](ui/upgrade_panel.tscn), [upgrade_panel.gd](ui/upgrade_panel.gd), [trip_result.tscn](ui/trip_result.tscn) e [trip_result.gd](ui/trip_result.gd). |
| Validação | [Suíte principal](tests/run_all.gd), [estudo de cristais](experiments/crystal_detour.gd), [teste do estudo](experiments/check_crystal_detour.gd) e [presets](export_presets.cfg), que excluem o estudo das builds. |

## Validação e pendências

- A etapa A passou pelas 68 verificações da base, incluindo o alcance em 1.120 configurações e a regressão do salto vertical.
- A integração final passou em 77 verificações. Entre as verificações novas estão cancelamento de compra, compra sem equipar, custo de equipar uma nave já adquirida, confirmação de melhoria, histórico antigo, arte clássica, resumo e indisponibilidade da ponte de anúncios.
- O Godot exportou a Web com sucesso no diretório local `artifacts/visual/web`. O aplicativo distribuído, o site previamente servido, a identidade do pacote e as opções de assinatura foram preservados.
- As capturas foram geradas com as mesmas seeds quando aplicável. Compare a versão anterior e a final em `artifacts/visual/antes` e `artifacts/visual/final`. O conjunto da etapa A também está em `artifacts/visual/depois-a`. Uma renderização adicional em 330 × 540 está em `artifacts/visual/tela-pequena` e exercita a escala lógica, com validação física de toque pendente.
- Nenhum aparelho foi detectado pelo ADB. Faltam verificação de área segura e alvos físicos de toque em tela pequena, comparação a frio e na primeira utilização de textura, cadência p95/p99, memória, pausa e retomada, teste de anúncio e consentimento em Android e Safari em iPhone. As capturas do PC e os testes headless não medem essas condições.

```powershell
& $godotExe --headless --path godot --editor --import --quit
& $godotExe --headless --path godot --script res://tests/run_all.gd
& $godotExe --headless --path godot --script res://experiments/check_crystal_detour.gd
& $godotExe --path godot -- --visual-classico
```
