"""Time the staged renderer. Refuse partial instrumentation when its layout changes."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3] / "build/defold-profile"


def instrument(source):
    def replace(anchor, replacement):
        nonlocal source
        if source.count(anchor) != 1:
            raise ValueError(f"D060: expected one renderer anchor {anchor!r}")
        source = source.replace(anchor, replacement)

    def time_call(indent, call, key):
        tab = "\t" * indent
        replace(tab + call + "\n",
                f"{tab}local before = socket.gettime()\n{tab}{call}\n"
                f"{tab}meter.{key} = meter.{key} + (socket.gettime() - before)\n")

    anchor = "Renderer.__index = Renderer"
    replace(anchor, anchor + "\nlocal meter = {}\nRenderer.profile = meter")
    anchor = "function Renderer:frame(draw, fraction)"
    replace(anchor, anchor + "\n\tmeter.actors, meter.doors, meter.send = 0, 0, 0"
            "\n\tlocal started = socket.gettime()")
    for actor in ("player", "goro", "meowky", "gosenzo"):
        time_call(3, f"draw_{actor}(self, cmd)", "actors")
    time_call(1, "self:doors(draw.bg_doors or {}, fraction or 1)", "doors")
    time_call(2, "resource.set_buffer(self.resource, self.buffer)", "send")

    # Measure the complete batch loop once, including unchanged batches. The
    # preceding interval includes label updates and retiring unused cat rigs.
    loop = "\tfor _, batch in pairs(self.batches) do\n\t\tbatch:upload()\n\tend"
    replace(loop, "\tlocal upload = socket.gettime()\n" + loop +
            "\n\tmeter.total = socket.gettime() - started"
            "\n\tmeter.geo = upload - started - meter.actors - meter.doors"
            "\n\tmeter.stream = meter.total - (upload - started) - meter.send")
    return source


if __name__ == "__main__":
    path = Path(sys.argv[1]).resolve()
    project = path.parent.parent
    if (project.parent != ROOT or not project.name.startswith("project.")
            or path != project / "main/drawlist_renderer.lua" or path.stat().st_nlink != 1):
        sys.exit("D060 requires a temporary profile project")
    try:
        path.write_text(instrument(path.read_text()))
    except ValueError as exc:
        sys.exit(str(exc))
