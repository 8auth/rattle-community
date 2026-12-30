# Changes in this fork

This is 8auth's fork of [rattle-foundation/rattle](https://github.com/rattle-foundation/rattle). It isn't affiliated with or endorsed by the Rattle Foundation or by Anthropic, whose [Rattle](https://github.com/anthropics/rattle) theirs continues. It isn't a supported compiler for anybody else either.

- `main` is a copy of their `main`. We only move it forward and never edit it.
- `8auth`, this branch, starts at their release `v0.1.0-preview.4`, commit `9e57822798fe1ee3dd8db771fc9cd88ac631c053`. That is the source of the released compiler we build our own software with. We don't build a compiler from here.

Every commit of ours on this branch is listed below with its reason, and a file of theirs that we change says so at its top. Everything that isn't listed is theirs, unchanged. A newer release of theirs comes in by a merge of its tag, and a fix that we can't wait for comes in as a commit of ours.

## Our commits

- **List our changes in `CHANGES-8auth.md`.** It adds this file and touches nothing else.
- **Add `containers/alpine/`, the recipe of our Alpine image.** `ghcr.io/8auth/rattle:0.1.0-preview.4-alpine.1` takes the Rattle Foundation's released archive of `v0.1.0-preview.4` as it is and adds Alpine with development tools. The layout follows the Rattle Foundation's container files (Apache-2.0). It changes no file of theirs.
- **Add `.github/README.md`, a front page of our own.** GitHub shows it instead of their `README.md`, so nobody takes this fork for their repository. Their file stays as it is.
