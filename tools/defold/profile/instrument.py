"""Insert D019 timers into the staged renderer only. Fail on changed anchors."""
from pathlib import Path
import sys

path = Path(sys.argv[1]).resolve()
stage_root = Path(__file__).resolve().parents[3] / "build/defold-profile"
if path.parents[2] != stage_root or not path.parents[1].name.startswith("project."):
    sys.exit("D019 requires a temporary profile project")
source = path.read_text()
for anchor, addition in [
    ("function Batch:upload()", "\n\tlocal started = socket.gettime()"),
    ("\tif changed or self.stale then", None),
    ("\t\tresource.set_buffer(self.resource, self.buffer)",
     "\n\t\tRenderer.submit = Renderer.submit + (socket.gettime() - started)"),
    ("function Renderer:frame(draw, fraction)", "\n\tlocal started = socket.gettime()"),
    ("\tself:texts(\"overlay_text\", draw.overlay_texts or {})",
     "\n\tRenderer.geometry = socket.gettime() - started\n\tRenderer.stream, Renderer.submit = 0, 0"),
]:
    if source.count(anchor) != 1:
        sys.exit(f"D019: expected one renderer anchor {anchor!r}")
    if addition is None:
        replacement = ("\tRenderer.stream = Renderer.stream + (socket.gettime() - started)\n"
                       + anchor + "\n\t\tstarted = socket.gettime()")
    else:
        replacement = anchor + addition
    source = source.replace(anchor, replacement)
path.write_text(source)
