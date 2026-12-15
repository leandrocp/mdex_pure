# mdex_pure laws

Proofs, with [Lynx](https://hex.pm/packages/lynx) and Lean 4, that mdex_pure's functions keep a property for every input. It is a separate Mix project because Lynx needs Elixir 1.18 or later and [Elan](https://github.com/leanprover/elan) with `lake` on `PATH`.

```sh
cd laws
mix deps.get
mix test --only laws
```

The first run builds Lynx's Lean library in about three minutes. Each file in `test/` holds the laws of one module, and `BLOCKED.md` lists the functions a law could not be proven for. The Laws workflow runs on every push to `main` that changes `lib/`, `priv/` or `laws/`.
