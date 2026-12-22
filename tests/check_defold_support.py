#!/usr/bin/env python3
"""Unit tests of the Lua support code of the Defold port (defold/mappy/support/) against C++.

A small C++ program (built here with g++) writes the reference values: the first 10,000 outputs of
std::mt19937 from the game's seed and from the default seed, double-to-text with std::fixed and
setprecision(3) as the trace writer uses it, and the integer conversions and rounding of section 6
of docs/defold-port-plan.md. defold/test/support_test.lua checks them inside dmengine_headless.

    python3 tests/check_defold_support.py            (builds the Defold project first)
    python3 tests/check_defold_support.py --no-build
"""

import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WRAPPER = ROOT / "tools" / "defold" / "mappy-headless"

REFERENCE_CPP = r"""
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <iomanip>
#include <iostream>
#include <random>
#include <sstream>

static void mt(std::uint32_t seed, int count) {
    std::mt19937 rng(seed);
    std::cout << "mt " << seed << " " << count << "\n";
    for (int i = 0; i < count; ++i) std::cout << rng() << "\n";
}

int main() {
    mt(0x4D415050u, 10000);  // the game's seed (reimpl/src/world/mansion_world.cpp)
    mt(5489u, 10000);        // default seed: value 10,000 is 4123659995 by the C++ standard

    const double values[] = {
        0.0, -0.0, 0.5, -0.5, 1.5, -1.5, 2.5, -2.5, 0.49999999999999994, -0.49999999999999994,
        0.0005, 0.0015, -0.0004, -0.0005, 1.0005, 2.675, 1e-7, -1e-7, 123456.7895, 0.1 + 0.2,
        28.0 / 224.0, 1.0 / 3.0, -2.0 / 3.0, 287.99999999999994, 0.0165 * 3.0, 224.0 * 0.125,
        4503599627370495.5, -4503599627370495.5, 1e15 + 0.5, 99.9995, -99.9995, 7.0, -7.0,
        381.0625, -381.0625, 314.5625, 0.0625, -0.0625, 0.1875, 230.8125, 1.9375, -0.0005 * 125.0};
    for (double v : values) {
        std::ostringstream fixed;
        fixed << std::fixed << std::setprecision(3) << v;
        std::printf("fmt %.17g %s\n", v, fixed.str().c_str());
        std::printf("lround %.17g %ld\n", v, std::lround(v));
        std::printf("round %.17g %.17g\n", v, std::round(v));
        if (std::fabs(v) < 2147483647.0) {
            std::printf("trunc %.17g %d\n", v, static_cast<int>(v));
        }
    }
    const int ints[] = {7, -7, 3, -3, 1, 0, 28, -28, 224, 2147483647, -2147483647, 13955, -11765};
    for (int a : ints) {
        for (int b : {1, -1, 2, -2, 3, -3, 8, -8, 24, 410, 65536}) {
            std::printf("idiv %d %d %d\n", a, b, a / b);
            std::printf("imod %d %d %d\n", a, b, a % b);
        }
    }
    const double cl[][3] = {{-1.5, -1.0, 1.0}, {1.5, -1.0, 1.0}, {0.25, -1.0, 1.0}, {3.0, 0.0, 3.0},
                            {-0.0, 0.0, 3.0}, {2.0, 2.0, 2.0}};
    for (const auto& c : cl) {
        std::printf("clamp %.17g %.17g %.17g %.17g\n", c[0], c[1], c[2], std::clamp(c[0], c[1], c[2]));
    }
    return 0;
}
"""


def main():
    if "--no-build" not in sys.argv[1:]:
        subprocess.run(["bash", str(ROOT / "tools" / "defold" / "build.sh")], check=True)

    with tempfile.TemporaryDirectory(prefix="defold-support-") as tmp:
        tmp = Path(tmp)
        src = tmp / "reference.cpp"
        exe = tmp / "reference"
        src.write_text(REFERENCE_CPP)
        subprocess.run(["g++", "-std=c++17", "-O2", "-o", str(exe), str(src)], check=True)
        expect = tmp / "expect.txt"
        expect.write_text(subprocess.run([str(exe)], check=True, capture_output=True, text=True).stdout)
        lines = expect.read_text().splitlines()
        assert lines[1 + 10000 + 1 + 9999] == "4123659995", "C++ reference: std::mt19937 value 10,000"

        out = tmp / "result.txt"
        proc = subprocess.run([str(WRAPPER), "--unit-tests", str(expect), "--unit-out", str(out)],
                              capture_output=True, text=True)
        if proc.returncode != 0 or not out.exists():
            print("FAIL: Lua unit tests did not run")
            print(proc.stderr.strip())
            return 1
        result = out.read_text().splitlines()

    header = result[0].split()
    checks, failures = int(header[1]), int(header[3])
    for line in result[1:]:
        print(f"  - {line}")
    if failures:
        print(f"FAIL: {failures} of {checks} checks of defold/mappy/support failed")
        return 1
    print(f"ok: {checks} checks of defold/mappy/support match C++ (std::mt19937 20,000 values, "
          f"number text, rounding, integer division)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
