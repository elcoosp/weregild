# weregild

`weregild` — billing / invoicing (the blood-price) — for the Blood language (toolchain 0.0.25).

**Status:** commissioned, design phase. The full design lives in [ARCHITECTURE.md](ARCHITECTURE.md):
thesis, juice ledger (what we steal and what we avoid), architecture, 10x performance plan,
correctness oracles, roadmap by phases and gates.

## Workspace layout

```
workspace.blood   workspace manifest (Blood toolchain 0.0.25)
weregild/         library package (pure, caps: [])
docs/             status and phase notes
ARCHITECTURE.md   the design contract
```

## Build

```sh
export PATH="$HOME/.blood/bin:$PATH"
blood check && blood lint && blood test
```

License: MIT OR Apache-2.0.
