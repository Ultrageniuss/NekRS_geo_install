#!/usr/bin/env python3
"""Build a curved HEX20 mesh from sinusoidal_pipe.geo with Gmsh 4."""

import argparse
import json
import math
from pathlib import Path
import re
import struct
import subprocess
import tempfile


def straight_pipe_geo(parameters, across, radial, per_wave):
    """Mesh a square core and four annular sectors by axial extrusion."""
    return f"""
{parameters}
a = 0.45*R0;
b = R0/Sqrt(2);
Point(1) = {{0,-a,-a}};
Point(2) = {{0, a,-a}};
Point(3) = {{0, a, a}};
Point(4) = {{0,-a, a}};
Point(5) = {{0,-b,-b}};
Point(6) = {{0, b,-b}};
Point(7) = {{0, b, b}};
Point(8) = {{0,-b, b}};
Point(9) = {{0, 0, 0}};
For i In {{1:4}}
  j = i%4 + 1;
  Line(i) = {{i,j}};
  Circle(i+4) = {{i+4,9,j+4}};
  Line(i+8) = {{i,i+4}};
EndFor
For i In {{1:4}}
  j = i%4 + 1;
  Curve Loop(i+1) = {{-i,i+8,i+4,-(j+8)}};
  Plane Surface(i+1) = {{i+1}};
EndFor
Curve Loop(1) = {{1,2,3,4}};
Plane Surface(1) = {{1}};
Transfinite Curve {{1:8}} = {across} + 1;
Transfinite Curve {{9:12}} = {radial} + 1 Using Progression 0.8;
Transfinite Surface {{1:5}};
Recombine Surface {{1:5}};
For section In {{1:5}}
  sweep() = Extrude {{L,0,0}} {{
    Surface{{section}}; Layers{{Ceil(Nw*{per_wave})}}; Recombine;
  }};
  outlets() += {{sweep(0)}};
  volumes() += {{sweep(1)}};
  If (section > 1)
    walls() += {{sweep(4)}};
  EndIf
EndFor
Physical Volume("fluid", 1) = {{volumes()}};
Physical Surface("inlet", 11) = {{1:5}};
Physical Surface("outlet", 12) = {{outlets()}};
Physical Surface("wall", 13) = {{walls()}};
Mesh.ElementOrder = 2;
Mesh.SecondOrderIncomplete = 1;
Mesh.MshFileVersion = 2.2;
Mesh.Binary = 0;
"""


def curve_mesh(source, target, radius, reynolds, womersley, beta):
    """Apply the radius law from the geometry to corner and edge midpoint nodes."""
    with source.open() as straight, target.open("w") as curved:
        for line in straight:
            curved.write(line)
            if line.strip() != "$Nodes":
                continue
            count = next(straight)
            curved.write(count)
            for _ in range(int(count)):
                tag, x, y, z = next(straight).split()
                phase = 2 * womersley**2 * float(x) / (reynolds * radius)
                scale = 1 / math.sqrt(1 + beta * math.sin(phase))
                curved.write(f"{tag} {x} {float(y)*scale:.17g} {float(z)*scale:.17g}\n")


def write_re2(mesh, target):
    """Write the fluid mesh and original sideset IDs in Nek's #v003 format."""
    nodes = {}
    elements = []
    boundary = {}
    with mesh.open() as msh:
        for line in msh:
            if line.strip() == "$Nodes":
                for _ in range(int(next(msh))):
                    tag, *xyz = next(msh).split()
                    nodes[int(tag)] = tuple(map(float, xyz))
            if line.strip() == "$Elements":
                for _ in range(int(next(msh))):
                    _, kind, tag_count, group, *fields = map(int, next(msh).split())
                    connectivity = fields[tag_count - 1:]
                    if kind == 17 and group == 1 and len(connectivity) == 20:
                        elements.append(connectivity)
                    elif kind == 16 and group in (11, 12, 13) and len(connectivity) == 8:
                        boundary[frozenset(connectivity[:4])] = group
                    else:
                        raise ValueError(f"Unexpected element type {kind} in group {group}.")

    # Gmsh and Nek share the corner order but number edge midpoints differently.
    midpoint_indices = (8, 11, 13, 9, 16, 18, 19, 17, 10, 12, 14, 15)
    face_corners = ((0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6),
                    (3, 0, 4, 7), (0, 1, 2, 3), (4, 5, 6, 7))
    exposed = {}
    for element, connectivity in enumerate(elements, 1):
        for face, corners in enumerate(face_corners, 1):
            key = frozenset(connectivity[i] for i in corners)
            if key in exposed:
                exposed.pop(key)
            else:
                exposed[key] = (element, face)
    if exposed.keys() != boundary.keys():
        raise ValueError("Gmsh sidesets do not match the exposed element faces.")

    count = len(elements)
    with target.open("wb") as out:
        out.write(f"#v003{count:9d}{3:3d}{count:9d} hdr".ljust(80).encode("ascii"))
        out.write(struct.pack("<f", 6.54321))
        for connectivity in elements:
            corners = [nodes[tag] for tag in connectivity[:8]]
            xyz = [value for axis in zip(*corners) for value in axis]
            out.write(struct.pack("<25d", 0, *xyz))
        out.write(struct.pack("<d", count * len(midpoint_indices)))
        for element, connectivity in enumerate(elements, 1):
            for edge, index in enumerate(midpoint_indices, 1):
                xyz = nodes[connectivity[index]]
                out.write(struct.pack("<7d8s", element, edge, *xyz, 0, 0, b"m       "))
        out.write(struct.pack("<d", len(boundary)))
        for corners, group in boundary.items():
            element, face = exposed[corners]
            out.write(struct.pack("<7d8s", element, face, 0, 0, 0, 0, group, b"MSH     "))


def run_gmsh(*arguments):
    result = subprocess.run(["gmsh", *arguments], capture_output=True, text=True)
    if result.returncode or re.search(r"(?m)^Error\s*:", result.stdout + result.stderr):
        raise SystemExit(result.stdout + result.stderr)
    return result.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--geometry", type=Path, default=Path(__file__).with_name("sinusoidal_pipe.geo"))
    parser.add_argument("--output", type=Path, default=Path("sinusoidal_nekrs.msh"))
    parser.add_argument("--across", type=int, default=6)
    parser.add_argument("--radial", type=int, default=6)
    parser.add_argument("--per-wave", type=int, default=20)
    parser.add_argument("--beta", type=float, help="Override the beta value in the geometry.")
    args = parser.parse_args()
    if min(args.across, args.radial, args.per_wave) < 1:
        parser.error("Element counts must be positive.")
    if args.output.suffix != ".msh":
        parser.error("--output must have the .msh suffix.")
    if args.beta is not None and not -1 < args.beta < 1:
        parser.error("--beta must be between -1 and 1.")
    with tempfile.TemporaryDirectory() as directory:
        temporary = Path(directory)
        probe = temporary / "parameters.geo"
        probe.write_text(
            f"Include {json.dumps(str(args.geometry.resolve()), ensure_ascii=False)};\n"
            'Printf("PIPE %.17g %.17g %.17g %.17g %.17g %.17g", L, R0, Nw, Re, WoEff, beta);\n'
        )
        override = ["-setnumber", "beta", str(args.beta)] if args.beta is not None else []
        output = run_gmsh(str(probe), "-parse_and_exit", "-v", "4", *override)
        details = re.search(r"(?m)^PIPE (.+)$", output)
        if details is None:
            raise SystemExit("Gmsh did not return geometry parameters.\n" + output)
        length, radius, waves, reynolds, womersley, beta = map(float, details.group(1).split())
        if not -1 < beta < 1:
            parser.error("beta in the geometry must be between -1 and 1.")
        parameters = f"L = {length:.17g}; R0 = {radius:.17g}; Nw = {waves:.17g};"
        geo = temporary / "blocks.geo"
        straight = temporary / "blocks.msh"
        geo.write_text(straight_pipe_geo(parameters, args.across, args.radial, args.per_wave))
        run_gmsh(str(geo), "-3", "-format", "msh2", "-o", str(straight), "-v", "4")
        curve_mesh(straight, args.output, radius, reynolds, womersley, beta)
    write_re2(args.output, args.output.with_suffix(".re2"))
    run_gmsh(str(args.output), "-save", "-format", "vtk",
             "-o", str(args.output.with_suffix(".vtk")), "-v", "4")


if __name__ == "__main__":
    main()
