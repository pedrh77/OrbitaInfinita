# Órbita Infinita 2.0 — protótipo Godot

Este projeto separado implementa uma viagem básica do Órbita Infinita em **Godot 4.6.3 stable**, GDScript tipado e Compatibility. A tela tem proporção lógica 440 × 720, com escala proporcional. Arraste na direção do salto e solte. No teclado, segure espaço, ajuste o ângulo com esquerda/direita e a força com cima/baixo, e solte espaço. Use **Pausar** ou **Esc** para interromper o voo.

## Executar e exportar

Use o editor e os templates da [mesma versão](https://godotengine.org/download/archive/4.6.3-stable/). No Windows, use o binário de console para obter a saída dos testes. Para a exportação Android, configure os caminhos do JDK e do SDK nas configurações do editor. O preset Android usa o template oficial pré-compilado e assina com uma chave de depuração. O pacote de teste é `com.orbita.infinita.spike`.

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
& $godotExe --headless --path godot --export-debug Android artifacts/android/orbita-debug.apk
```

Para jogar o Web localmente, execute `python -m http.server 8060 --bind 127.0.0.1 --directory godot/artifacts/web` e abra [localhost:8060](http://127.0.0.1:8060/). Use um navegador com WebGL 2 e WebAssembly. O preset Web usa um único thread. Para testar Android, conecte um aparelho de teste e use `adb devices` e `adb -s SERIAL install -r godot/artifacts/android/orbita-debug.apk`. Abra **Órbita Infinita (Protótipo)** no launcher.

## Arquivos

| Arquivo | Responsabilidade |
| --- | --- |
| [`core/flight_model.gd`](core/flight_model.gd) | Relógios, integrador, forças, colisões, previsão, pouso e interpolação. |
| [`world/sector_generator.gd`](world/sector_generator.gd) | Geração por seed e ID do setor, com janela ativa de tamanho limitado. |
| [`ui/flight_view.gd`](ui/flight_view.gd) | Entrada, fluxo de telas, apresentação, câmera interpolada e efeitos. |
| [`tests/run_all.gd`](tests/run_all.gd) | Regressões de equivalência, geração, relógios, gestos e cena. |
| [`tests/export_legacy_fixture.cjs`](tests/export_legacy_fixture.cjs) | Extrai resultados do jogo de referência com seu harness original. |
| [`export_presets.cfg`](export_presets.cfg) | Exportações locais Web sem threads e Android debug. |

Para regenerar as fixtures a partir da implementação JS, execute `node godot/tests/export_legacy_fixture.cjs | Set-Content -Encoding utf8 godot/tests/legacy_flight.json`. O [relatório do spike](SPIKE.md) registra as decisões, a matriz de paridade e os limites da validação.
