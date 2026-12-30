# Órbita Infinita 2.0 — diagnóstico e decisão do protótipo

**Branch** · `spike/godot-orbita`. **Referência** · `95e4ad88d8511e83e2162ec4446b04eee4a830c8`, Android **1.0.2**, código **3**. A referência previa o APK `com.orbita.infinita.debug` e a distribuição de produção `com.orbita.infinita`. A versão nova é um projeto irmão em `godot/`, com APK experimental `com.orbita.infinita.spike`. A distribuição segue apontada para o código legado.

## ADR-001 · testar Godot no Android e na Web

**Estado** · Godot aprovado para experimentar em uma fatia jogável. Adoção para a versão 2.0 depende do Gate A.

**Motivação** · avaliar se o runtime Android nativo melhora o tempo até a primeira mira, a cadência, a memória e a retomada em aparelhos de entrada. A referência Pixi sincronizada já apresenta cerca de 60 quadros/s no cenário longo do MatePad. Por isso, a decisão exige medidas de abertura, distribuição dos intervalos de quadro e memória total em sessões comparáveis.

**Escolha** · Godot **4.6.3 stable** (`7d41c59c4`) e templates correspondentes, GDScript tipado e Compatibility. O mesmo domínio funciona nos dois alvos. Na Web, usar WebAssembly, WebGL 2 e export sem threads para permitir hospedagem estática sem exigir isolamento entre origens. O Android usa o template oficial pré-compilado, evitando a configuração Gradle customizada nesta fatia. [Versão da engine](https://godotengine.org/download/archive/4.6.3-stable/), [exportação Web](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_web.html), [exportação Android](https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_android.html)

**Riscos** · tamanho inicial WebAssembly, suporte WebGL 2 e driver Android, variação de precisão entre vetores do Godot e valores JS, necessidade de recuperar o save de uma origem WebView legada, integração nativa com AdMob/UMP e divergência de experiência enquanto arte, geração e progressão completas estiverem pendentes.

## Matriz de dependências e paridade

| Frente | Fonte de referência | Entrega nesta branch | Dependência para a fase seguinte |
| --- | --- | --- | --- |
| Simulação | `advanceFlight`, `gravityVector`, `futurePlanetPosition`, `checkCollisions`, `tracePrediction` do [jogo JS](../dist/game.js) | Passo de 120 Hz, limite de 250 ms antes de pausar, gravidade, órbita móvel, nebulosa, vento, fenda, portal, colisão e previsão usando o integrador comum. A previsão respeita o orçamento de 50 ms e simula bônus sem consumir o portal real. | Aumentar as fixtures com casos tangenciais, extremos, colisões, campos combinados e transições de fase/escudo. |
| Entrada, câmera e apresentação | [Jogo JS](../dist/game.js), [interpolação](../dist/presentation.js), [Pixi](../dist/pixi-renderer.js) | Gesto com dono, mouse, teclado, pausa, retomada, mundo a 18% enquanto mira e câmera em tempo real. Pouso atualiza a tela e inicia outro setor. Ícone original e formas procedurais representativas, com trilha visual de 34 pontos e um efeito de 16 partículas por evento. | Atingir equivalência visual e responsiva, validar toque em aparelhos e medir tempo de GPU, pools e preparação. |
| Mundo | `spawnTargets` do [jogo JS](../dist/game.js) | Setores determinísticos com 3–4 alvos e ameaças por nível. A cada pouso, o conjunto anterior sai e os novos dados entram de forma síncrona, com número limitado de tentativas e entidades. | Replicar RNG e regras de geração do legado em fixtures. Os setores com a mesma seed ainda diferem entre engines. Medir antes de acrescentar prefetch/streaming e manter influências físicas fora da câmera. |
| Pontuação, economia e áudio | [Jogo JS](../dist/game.js) | Pontuação da viagem, limiar de pouso perfeito e recompensa calculada no domínio. | Portar saldo, recorde, inventário, itens, missões e eventos. A fatia está silenciosa. O áudio original e o catálogo ficam para a paridade funcional. |
| Save e plataformas | [JS de anúncios](../dist/admob.js), [Activity](../app/src/main/java/com/orbita/infinita/MainActivity.java), [release](../PLAY_STORE_RELEASE.md) | Exportações Web e Android com identidade de teste própria. | Validar leitura de `orbita-infinita-v1` e `orbita-infinita-performance-v1` na origem original, migrar para schema versionado e testar atualização assinada. Portar AdMob/UMP após validar o contrato e pacotes. |
| Automação e QA | [Suíte JS](../package.json), [workflow Pages](../.github/workflows/pages.yml) | Testes locais headless e presets versionados. | CI de importação, teste e export em PR, preservando o workflow de produção durante a comparação. |

O integrador e as fixtures definem o contrato usado pela cena. Depois desse contrato, trabalho de UI e estudo da migração de save são independentes. Geração e streaming precisam de acordo sobre quando preparar e reter entidades. Integração de plataforma e export requerem validação conjunta com o save e com o ciclo de vida. A implementação do spike foi conduzida em um único fluxo, sem revisão independente.

## Benchmark e Gate A

### Verificações novas

| Verificação | Resultado |
| --- | --- |
| Legado | 70 grupos de `npm test` passaram. `assembleDebug lintDebug --offline` passaram. |
| Godot headless | 29 verificações passaram. Duas fixtures do JS tiveram o mesmo passo de colisão/desfecho, com desvio máximo de **0,000123 px** nas posições amostradas e tolerância de **0,03 px**. Os passes de 20–120 Hz alimentam deltas simulados. A suíte também repetiu mil setores por seed e testou gesto, cancelamento, pausa e pouso. |
| Web real | Export release executado por HTTP local em Edge 159.0.4402.78 headless, Compatibility/WebGL 2 com SwiftShader. Capturas confirmaram menu, partida, mira e voo com mouse e toque emulado, além da tela de pausa por Esc. Nenhum erro JavaScript não tratado nessas execuções. |
| Android | Export debug assinado e verificado com `apksigner`. APK de 85.444.079 bytes com ARM64, ARMv7 e x86-64, SDK mínimo 24 e alvo/compilação 36. Este arquivo reúne três ABIs e não corresponde ao tamanho de download de um futuro AAB. |

No HTTP local, com cache desabilitado e sem compressão, o Resource Timing do spike registrou **38.732.739 bytes** de corpos de respostas, dos quais **37.700.666 bytes** eram o WebAssembly. A checagem da referência Pixi registrou **1.013.577 bytes**. Isso identifica um custo inicial importante. Os marcos observados foram a remoção do carregador Web no Godot (1,73 s e 2,55 s) e a aparição do canvas Pixi (1,33 s). Tratam-se de marcos diferentes, com poucas amostras em loopback e SwiftShader. Medir compressão real e cache frio/quente antes de decidir a distribuição Web.

O APK instalou e iniciou no emulador Android 17/API 37, mas a cena ficou em branco. As tentativas com `swiftshader_indirect`, `host` e `swangle` acabaram usando SwiftShader no processo do app. O log registrou falha de link por limite de uniformes, incluindo o shader do Canvas. A falha é reproduzida no rastreador do Godot. A validação visual e o benchmark do Android seguem pendentes em aparelho físico. [Godot #109550](https://github.com/godotengine/godot/issues/109550)

### Referência Android arquivada

O teste de 06/11/2026 usou Pixi 1.0.2 com sincronização nativa, Huawei MatePad AGS6-W09, Android 10, Mali-G51, tela 60 Hz, paisagem, perfil Balanceada renderizando 1386 × 866, seed 12345 e sessão de 600 s com ida ao background. [Relatório e protocolo da versão 1.0.2](../docs/PERFORMANCE_2026-11-06.md)

| Métrica | Pixi sincronizado, coleta histórica | Godot, nesta fase |
| --- | ---: | --- |
| FPS de desenho JavaScript | 59,42 | Usar cadência nativa para comparação. |
| p95 / p99 da apresentação nativa amostrada | 16,69 / 16,73 ms | A medir no mesmo dispositivo. |
| Maior p99 JS de uma janela, na abertura | 166,63 ms | A medir abertura a frio e primeira mira utilizável com os mesmos marcos. |
| PSS do processo pai, início e fim | 98.324 → 273.037 KiB | Medir séries e processos atribuíveis nas duas versões. |

### Próxima coleta comparável

Usar o [runner da versão Pixi](../scripts/benchmark-tablet.py) para a nova baseline e coleta ADB/SurfaceFlinger equivalente para a janela Godot. Preparar uma cena de benchmark com o mesmo layout, entidades, trajetória, efeitos ativos e pixels internos nos dois apps. Separar abertura de jogo aquecido. Registrar dez aberturas frias e dez mornas por variante e três sessões de 600 s com ordem alternada, background e retorno. Repetir a mesma orientação, frequência da tela, condições térmicas e tempo de amostragem. Separar debug de release e comparar os mesmos tipos de build. Guardar JSON bruto com início, primeiro quadro, menu, primeira mira, percentis de apresentação, picos e série de PSS total.

**Critério de avanço** · resolução e carga visual equivalentes, p95 de apresentação ≤ 17 ms e p99 ≤ 20 ms em regime de 60 Hz, sem regressão material. Meta de p95 de menu utilizável em até 3 s na abertura a frio e evidência de ganho em abertura, estabilidade ou memória. Na Web, medir cache frio e quente, download, carga e primeira entrada em conexão controlada.

**Recomendação** · continuar a avaliação do Godot em dispositivo e reduzir o custo da exportação Web antes de decidir sobre o porte integral. A equivalência observada cobre apenas as fixtures e a fatia descrita. O Gate A exige benchmark físico novo e carga equivalente.
