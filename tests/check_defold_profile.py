"""D060: exercise staging, timing and reporting without a GPU or a wall-time threshold."""
import csv
from pathlib import Path
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
PROFILE = ROOT / "tools/defold/profile"
sys.path.insert(0, str(PROFILE))
import renderer_runs  # noqa: E402


def main():
    out = ROOT / "build/defold-profile"
    out.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=out, prefix="project.") as folder:
        project = Path(folder)
        subprocess.run(["bash", "-ec", '. tools/defold/env.sh; stage_defold_project "$PWD" "$1"',
                        "profile-test", folder], cwd=ROOT, check=True)
        for kind in ("b", "d"):
            for suffix in ("factory", "go", "model", "glb"):
                assert (project / "doors" / f"{kind}.{suffix}").is_file()
        assert not (project / "test").exists()
        # This uses the game path, even when the full suite has installed boot sprites.
        layout = (project / "generated/atlas_map.lua").read_text()
        assert 'render_scale = 4,' in layout
        assert '["ui/namco_logo"]' in layout and '["ui/neon"]' in layout
        assert '["ui/mappy_logo"]' not in layout and '["sprites/mappy"]' not in layout
        assert '["sprites/goro_signs"]' in layout and '["sprites/goro"]' not in layout
        # Timers wrap the renderer modules in memory. The staged game code must
        # stay byte-for-byte identical, including on a failed probe.
        files = [Path("main/drawlist_renderer.lua")]
        files.extend(f.relative_to(ROOT / "defold") for f in (ROOT / "defold/main/renderer").glob("*.lua"))
        probe = ["luajit", "tests/defold_profile_check.lua", folder]
        with (PROFILE / "d060-linux.csv").open() as f:
            reference = {(int(r["hz"]), r["scene"]): [int(r["draws"]), int(r["extra"])]
                         for r in csv.DictReader(f) if r["scale"] == "4"}
        for hz in (60, 120):
            text = subprocess.check_output([*probe, str(hz)], cwd=ROOT, text=True)
            rows = renderer_runs.parse(text, hz)
            for scene, row in rows.items():
                assert row[:2] == reference[hz, scene], (hz, scene, row[:2])
                assert all(v > 0 for v in row[2:7]), (hz, scene, "missing timing", row)
        bad = subprocess.run([*probe, "120", "missing-actor"], cwd=ROOT, capture_output=True, text=True)
        assert bad.returncode != 0 and "D060 missing renderer function: draw_gosenzo" in bad.stderr
        for path in files:
            assert (project / path).read_bytes() == (ROOT / "defold" / path).read_bytes(), path
    print("ok: D060 stages both doors at 4x, validates 4 scenes at 60/120 Hz and rejects missing timers")


if __name__ == "__main__":
    main()
