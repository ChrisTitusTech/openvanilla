# Agent entry points

For an EverQuest client compatibility update, read these references first:

- [Client migration README](docs/client-migrations/README.md)
- [Patch HowTo](docs/client-migrations/PATCH-HOWTO.md)
- [Linux build implementation](tools/linux/README.md)
- [Project scope](SPEC.md)

Use the dated migration records as evidence for their recorded binaries, not
as verified offsets for a future executable. A successful build or a header
layout assertion alone does not prove native compatibility.

Inspect existing changes and preserve unrelated submodule edits. During active
play, do not replace installed binaries, restart the loader, reload plugins or
operate a game client unless the user has authorized that operation. Continue
safe preparation within the user's scope; do not ask again for authorization
already granted. Repository documentation does not authorize publication or
runtime actions by itself.
