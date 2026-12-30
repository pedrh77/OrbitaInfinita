# Órbita Infinita 2.0 — Godot

Esta é a versão 2.0 de teste do Órbita Infinita em **Godot 4.6.3 stable**, GDScript tipado e Compatibility. A tela tem proporção lógica 440 × 720, com escala proporcional. Arraste na direção do salto e solte. No teclado, segure espaço, ajuste o ângulo com esquerda/direita e a força com cima/baixo, e solte espaço. Use **Pausar** ou **Esc** para interromper o voo.

## Executar e exportar

Use o editor e os templates da [mesma versão](https://godotengine.org/download/archive/4.6.3-stable/). No Windows, use o binário de console para obter a saída dos testes. Para Android, configure os caminhos do JDK e do SDK nas configurações do editor. O preset compila pelo template Gradle, usa uma chave de depuração e mantém o pacote de teste `com.orbita.infinita.spike`. O Android integra AdMob com IDs de teste e Google UMP.

Da raiz do repositório, com o executável em `$godotExe`:

```powershell
& $godotExe --headless --path godot --editor --import
npm test
& $godotExe --headless --path godot --script res://tests/run_all.gd
& $godotExe --path godot
```

```powershell
New-Item -ItemType Directory -Force godot/artifacts/web,godot/artifacts/android | Out-Null
New-Item -ItemType File -Force godot/artifacts/.gdignore | Out-Null
& $godotExe --headless --path godot --export-release Web artifacts/web/index.html
.\gradlew.bat -p godot/platform/android installOrbitaPlugin
& $godotExe --headless --path godot --install-android-build-template --export-debug Android artifacts/android/orbita-v2-debug.apk
```

Para jogar o Web localmente, execute `python -m http.server 8060 --bind 127.0.0.1 --directory godot/artifacts/web` e abra [localhost:8060](http://127.0.0.1:8060/). Use um navegador com WebGL 2 e WebAssembly. O preset Web usa um único thread. Para testar Android, conecte um aparelho de teste e use `adb devices` e `adb -s SERIAL install -r godot/artifacts/android/orbita-v2-debug.apk`. Abra **Órbita Infinita (V2 teste)** no launcher.

## Arquivos

| Arquivo | Responsabilidade |
| --- | --- |
| [`core/flight_model.gd`](core/flight_model.gd) | Relógios, integrador, forças, colisões, previsão, pouso e interpolação. |
| [`world/sector_generator.gd`](world/sector_generator.gd) | Geração por seed e ID do setor, com janela ativa de tamanho limitado. |
| [`core/sector_stream.gd`](core/sector_stream.gd) | Preparação dos próximos setores e reciclagem de entidades. |
| [`core/progress.gd`](core/progress.gd) | Economia, missões, preferências e migração de progresso. |
| [`ui/flight_view.gd`](ui/flight_view.gd) | Entrada, fluxo de telas, apresentação, câmera interpolada e efeitos. |
| [`tests/run_all.gd`](tests/run_all.gd) | Regressões de equivalência, geração, relógios, gestos e cena. |
| [`tests/export_legacy_fixture.cjs`](tests/export_legacy_fixture.cjs) | Extrai resultados do jogo de referência com seu harness original. |
| [`export_presets.cfg`](export_presets.cfg) | Exportações locais Web sem threads e Android debug. |

Para regenerar as fixtures a partir da implementação JS, execute `node godot/tests/export_legacy_fixture.cjs | Set-Content -Encoding utf8 godot/tests/legacy_flight.json`. O [relatório do spike](SPIKE.md) registra as decisões, a matriz de paridade e os limites da validação.
