"""Enable a standalone Godot Web export to run silently over LAN HTTP."""

import argparse
from pathlib import Path


def prepare(html_path: Path) -> None:
    html = html_path.read_text(encoding="utf-8")
    if "const GODOT_THREADS_ENABLED = false;" not in html:
        raise ValueError("A prévia HTTP precisa de um export Web sem threads.")
    if "// LAN preview audio fallback" in html:
        return

    engine = "const engine = new Engine(GODOT_CONFIG);"
    bootstrap = """	const missing = Engine.getMissingFeatures({
		threads: GODOT_THREADS_ENABLED,
	});"""
    if engine not in html or bootstrap not in html:
        raise ValueError("O HTML exportado não tem a estrutura esperada do Godot.")

    fallback = """	let missing = Engine.getMissingFeatures({
		threads: GODOT_THREADS_ENABLED,
	});
	if (!window.isSecureContext && !GODOT_THREADS_ENABLED) {
		// LAN preview audio fallback
		missing = missing.filter(feature => !feature.startsWith('Secure Context - '));
		GODOT_CONFIG.args.push('--audio-driver', 'Dummy');
	}
	const engine = new Engine(GODOT_CONFIG);"""
    html_path.write_text(html.replace(engine, "", 1).replace(bootstrap, fallback, 1), encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("html", type=Path, help="HTML do export Web do Godot")
    prepare(parser.parse_args().html)
