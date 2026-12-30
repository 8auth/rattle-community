# Licences in this image

| Part | Licence | Where its text is |
|---|---|---|
| Rattle and AnTT, and the work they adapt | Apache-2.0, with their notices | `/opt/rattle/LICENSE`, `/opt/rattle/NOTICE`, `/opt/rattle/NOTICE-antt.md` and `/opt/rattle/licenses` |
| What is linked into `rattle`: musl, the Rust standard library and other crates | MIT, Apache-2.0 and the others listed there | `/opt/rattle/licenses/rust-crates/README.md` |
| What is linked into `antt` and `antt-core`: mimalloc and other crates | MIT, Apache-2.0 and the others listed there | `/opt/rattle/licenses/antt-crates/README.md` |
| Alpine's packages, such as BusyBox, GCC, Git and Python | each package's own, several of them GPL | `/opt/8auth/packages.tsv` and `/opt/8auth/licences` |
| The layout of the image | Apache-2.0, after the Rattle Foundation's container files | `/opt/8auth/NOTICE` |

Everything in `/opt/rattle` is the Rattle Foundation's release, unchanged. `antt`, `antt-core` and their library come from the same archive. The separate AnTT archive of that release has the same files, byte for byte, so I left it out.

`/opt/8auth/packages.tsv` lists every Alpine package with its exact version, its licence, and a link to the recipe it was made with. The licence is the one Alpine names. For GCC that's GPL-2.0-or-later, while GCC's own files say GPL-3.0-or-later, with an exception for its runtime libraries. Python brings pip along as a wheel in `/usr/lib/python3.14/ensurepip/_bundled`, and the licences of pip and of what it holds are inside that file. Alpine's packages don't bring their licence texts, so the ones here are SPDX's, without each author's copyright line. Those lines are in the sources.

The complete sources of those packages, and of the crates that are linked into `antt`, are in the image with the same tag and `-sources` at its end. To get them, run `docker create` with that image and any command, and then `docker cp CONTAINER:/sources .`. Alpine has them too, at <https://distfiles.alpinelinux.org/distfiles/v3.25/>.
