# 8auth's fork of Rattle

This is 8auth's fork, and not the Rattle Foundation's repository. Theirs is [rattle-foundation/rattle](https://github.com/rattle-foundation/rattle), and that's where you find Rattle itself, its documentation and the people who make it. We aren't affiliated with them or with Anthropic, and neither of them endorses this.

## The image

We publish one container image from here. It has the compiler the Rattle Foundation released as `v0.1.0-preview.4`, unchanged, on Alpine, with the tools we want around it: Git, Make, GCC, GDB and Python. You can build, run and prove Rattle packages and check AnTT projects in it.

```sh
docker pull ghcr.io/8auth/rattle:0.1.0-preview.4-alpine.1@sha256:5f39972216bdbb14de8b6c4858208e3b8a5ed116ce03e8de1bda2d783a930f43
```

It needs x86-64 with AVX2. If you don't need Alpine or those tools, take [the Rattle Foundation's own images](https://github.com/rattle-foundation/containers).

## Sources and licences

Rattle and AnTT are under the Apache License 2.0. Much of what's around them is under the GPL: BusyBox, Bash, Git, Make, GCC, GDB, the GNU binutils, Alpine's package manager `apk`, `scanelf`, and libraries such as readline and elfutils. Parts of musl's tools and of xz are too.

The full list is in the image, in `/opt/8auth/notices.md` and `/opt/8auth/packages.tsv`. The sources of every Alpine package, with the licences in them, are in the image with `-sources` at the end of its tag:

```sh
docker pull ghcr.io/8auth/rattle:0.1.0-preview.4-alpine.1-sources@sha256:f26b4c250f4ca7d6304d0294a1b31e825fd136ce92b4a63b92d7645672c50bf6
```

## What we haven't tried

We ran our tests as user 10001, with the network cut by a filter. We haven't started the image as its own user 1000, haven't let Docker start it through its entrypoint, and haven't used the exact flag `--network none`. We haven't run the build command of the recipe through Docker either. Nothing is signed, and nobody has audited Rattle or this image... it's an early preview, so use it only on code you trust.

## No support

Nobody promises support for the image or for this fork. If something is wrong with Rattle itself, the Rattle Foundation's repository is the place for it.

## Where things are

- The recipe, its tests and the image's known limits are in [`containers/alpine`](https://github.com/8auth/rattle-community/tree/8auth/containers/alpine).
- Every change of ours is listed in [`CHANGES-8auth.md`](https://github.com/8auth/rattle-community/blob/8auth/CHANGES-8auth.md).
- `main` is a copy of the Rattle Foundation's `main`. Our own commits are on the branch `8auth`.
