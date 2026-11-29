#!/usr/bin/env python3
"""Fetch the upstream MC6809 core and apply this project's local adaptations."""

import argparse
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import quote
from urllib.request import urlopen


REVISION = "5bad24375961418d6591491929aea1f4dc8cb90f"
BASE_URL = f"https://raw.githubusercontent.com/elmerucr/MC6809/{REVISION}/"

# Only the core and its license are needed. Each digest covers the exact upstream
# bytes, also binding the line numbers used by the local adaptations below.
FILES = {
    "src/mc6809.cpp": "e78d472899f937ea193b7cb68a33bd8ec019156543b568b97ef45e2b0a6afc8f",
    "src/mc6809.hpp": "5d85b2d026ec35d8243e8ab6d0c74600060edc65c70dc00acb29e4814774609c",
    "src/mc6809_instructions.cpp": "f5120327cdfa613abcf63a46a9ba2496c28856686783c2496a5dd28bf32f0b15",
    "src/mc6809_addressing_modes.cpp": "1d4c74413968fd54e88d69af28e48bea67a1048737d0373bd2cb1779f3f73820",
    "MIT License.txt": "e6e5e6ab78e1bb6cf0360e976a769122fdb4d44b2539881fa0ba73da09d5a24e",
}


def dispatch(page: int, indent: str) -> str:
    # Separate table lookup from the call for GCC's member-pointer sanitizer.
    lines = [
        f"const auto address_mode = addressing_modes_page{page}[opcode];",
        f"const auto instruction = opcodes_page{page}[opcode];",
        "uint16_t effective_address = (this->*address_mode)(&am_legal);",
        "(this->*instruction)(effective_address);",
    ]
    return "".join(f"{indent}{line}\n" for line in lines)


def adapt(path: str, source: bytes) -> bytes:
    if path == "src/mc6809.cpp":
        registers = ("pc", "dp", "ac", "br", "xr", "yr", "us", "sp")
        edits = [
            (12, 12, "".join(f"\t{register} = 0;\n" for register in registers)),
            (34, 39, ""),  # Remove lifecycle logs from the library.
            (43, 44, ""),
            (49, 50, ""),
            (102, 104, dispatch(1, "\t\t\t")),
        ]
    elif path == "src/mc6809_instructions.cpp":
        edits = [(1099, 1101, dispatch(2, "\t")), (1110, 1112, dispatch(3, "\t"))]
    else:
        return source

    lines = source.splitlines(keepends=True)
    for start, stop, replacement in reversed(edits):
        lines[start - 1 : stop - 1] = replacement.encode().splitlines(keepends=True)
    return b"".join(lines)


def fetch(destination: Path) -> None:
    destination.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=destination) as directory:
        work = Path(directory)
        for path, expected in FILES.items():
            with urlopen(BASE_URL + quote(path), timeout=30) as response:
                source = response.read(1024 * 1024)
            if hashlib.sha256(source).hexdigest() != expected:
                raise ValueError(f"checksum mismatch for upstream {path}")
            filename = "LICENSE" if path == "MIT License.txt" else Path(path).name
            (work / filename).write_bytes(adapt(path, source))

        for file in work.iterdir():
            file.replace(destination / file.name)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    try:
        fetch(args.destination)
    except (OSError, ValueError) as error:
        parser.exit(1, f"Could not prepare the MC6809 core: {error}\n")


if __name__ == "__main__":
    main()
