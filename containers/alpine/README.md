# Rattle on Alpine

`ghcr.io/8auth/rattle` is 8auth's Alpine packaging of the compiler the Rattle Foundation released as [`v0.1.0-preview.4`](https://github.com/rattle-foundation/rattle/releases/tag/v0.1.0-preview.4), with the tools you need to work on Rattle and AnTT code. The binaries are theirs, unchanged. This isn't an official image: neither the Rattle Foundation nor Anthropic made it or endorses it, and there's no support for it.

```sh
docker run --rm -it --network none -v "$PWD:/work" ghcr.io/8auth/rattle:0.1.0-preview.4-alpine.1 bash
cargo-rattle new hello && cd hello && cargo-rattle run && cargo-rattle prove
```

The last command prints ``Proved `hello` `` and a few notes about what that means. If your user number isn't 1000, add `--user "$(id -u):$(id -g)"`. `cargo-rattle new` also writes `AGENTS.md`, `CLAUDE.md` and `GEMINI.md` into the project, and `--no-agents` leaves them out. Give a proof 12 GiB of memory. The image is a 789 MB download and takes 3.8 GB unpacked.

## Theirs or ours?

**Take [the Rattle Foundation's own image](https://github.com/rattle-foundation/containers) unless you need something it doesn't have.** It comes from the people who make Rattle, on Debian, where the release was made to run, and it comes with a build provenance. If you only build and run, their `-light` image is a fifth of the size.

Ours adds Git, Make, GCC with musl's headers and a linker, GDB, and a list and the sources of every Alpine package. Take it if you want those in one place, if your programs call C, or if you need Alpine.

## Known limits

- Rattle is an early preview and nobody has audited it, nor this image. Use it only on code you trust.
- You need x86-64 with AVX2. On another processor the image says so and stops.
- `rattle` and `rattle_format` are static programs. `antt` and `antt-core` were built for glibc, and Alpine has musl, so they run through Alpine's compatibility package `gcompat`. They check their own library here with the same result as on Debian.
- `antt` marks what it keeps in its cache with the identity of the program file, and through `gcompat` it sees Alpine's loader there instead of itself. So the image keeps that cache in a folder named after its own version. If you set `ANTT_CACHE_DIR` yourself or mount a cache, use it with this one image only, and take `antt check --no-cache` where the answer counts. `cargo-rattle prove` doesn't use that cache.
- We tested it on x86-64 as user 10001, with the network cut by a filter that refuses every connection, and ran the steps above through the image's own start script. We haven't started it as its own user 1000, haven't let Docker start it through its entrypoint, and haven't run it with the exact flag `--network none`.
- No Rust toolchain is inside, because no Rattle project needs one to build.
- Nothing is signed. A tag can move and a digest can't, so for anything you keep, name the image by its digest.

## Build it yourself

The recipe is in the folder `containers/alpine` of the branch `8auth`.

```sh
git clone --branch 8auth https://github.com/8auth/rattle-community && cd rattle-community/containers/alpine
docker run --rm -v "$PWD:/recipe:ro" --platform linux/amd64 docker.io/library/buildpack-deps:bookworm@sha256:7b33840603e93b1a5ce7bcca1ea536e8bfcc2c2916f176a361641678fb125e4a bash /recipe/build.sh
```

The last line is the image's digest, and it should be the one you pull. Our own two builds in another Debian 12 image gave the same digest, and so did a third one with this script as root in the image named above. That one didn't go through Docker either, so this exact command is untested. It's a script and not a Dockerfile, because the machine that builds it gives its jobs no Docker and no root rights, and because this way two builds give the same bytes. The script takes the base by its digest and the release and each package by its SHA-256. It unpacks Alpine's packages without running their install scripts, and `tests/compare.sh` shows what differs from a normal install. If Alpine has replaced a package since, take the old ones from `/sources/apks` in the sources image, and add `-v "$FOLDER:/apks:ro" -e APKS=/apks` to the command.

## Licences

Rattle and AnTT are under the Apache License 2.0. The other parts are under their own licences, the GPL among them. `/opt/8auth/notices.md` in the image lists them, and the sources of Alpine's packages and of the crates in `antt` are in `ghcr.io/8auth/rattle:0.1.0-preview.4-alpine.1-sources`.
