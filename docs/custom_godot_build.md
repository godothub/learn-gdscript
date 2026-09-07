# Custom Godot 4.7.2 build

Learn GDScript needs access to GDScript parser diagnostics and AST nodes that
Godot does not expose through its public scripting API. The Web workflow builds
Godot 4.7.2 from the official `4.7.2-stable` tag, applies
`.github/godot.patch`, and uses the patched editor
and patched single-threaded Web template to export the project.

The patch is based on GDQuest's custom Godot 4 implementation in
[`Razoric480/godot`](https://github.com/Razoric480/godot/commits/nathan/learn-gdscript-custom-build-40).
It exposes `GDScriptErrorChecker` and the `GD*Node` wrappers used by the
course's AST analyzers. The port keeps the upstream interface but adapts it to
the parser error and reference APIs in Godot 4.7.2.

The Web template disables 3D, XR, 2D navigation, and audio/video decoder
modules that the course does not use. The editor build keeps 3D and 2D
navigation because Godot only supports disabling them in export templates, but
still omits XR and the unused media decoders.

To verify a locally built engine before exporting, run:

```bash
/path/to/patched-godot --headless --path . --editor --quit
/path/to/patched-godot --headless --path . --script res://tests/TestCustomGodotBuild.gd
GODOT_BINARY=/path/to/patched-godot ./export.sh web
```

When upgrading within the 4.7 stable series, update `GODOT_VERSION` and
`GODOT_TAG` in `.github/workflows/web.yml`, rebase the patch onto that exact
tag, and compile both the editor and Web template. `git apply --check` and the
custom-build smoke test intentionally fail the workflow if the internal API has
drifted.
