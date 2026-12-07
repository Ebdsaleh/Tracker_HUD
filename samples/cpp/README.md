# C++ adapter validation — structure, standards and source memory observations

Open from the Tracker_HUD repository root:

```bat
git pull --ff-only
nvim samples/cpp/cpp_adapter_validation.cpp
```

The Neovim Tree-sitter `cpp` parser must be installed (for compatible nvim-treesitter setups, `:TSInstall cpp`). Filetype must be `cpp` (check `:set filetype?`). Reopen Neovim after pulling.

## Source-file target directives (same mechanism as ASM)

The validation files begin with **strict comment directives** parsed by the existing Tracker_HUD directive scanner, not by the compiler. The example below includes an optional explicit standard; `cpp_adapter_validation.cpp` itself omits `standard=` and uses the configured/default standard:

```cpp
// arch=x86-64;
// platform=windows;
// abi=win64;
// syntax=cpp;
// mode=compiled;
// standard=cpp17;
```

Each `//` must begin at **column zero**. The exact directive form is
`// key=value;`, with **one space** after `//`, no spaces around `=`,
and a mandatory final `;`. Directives must appear in the first **20 lines**.

The source file's values override `config.targets`; configuration
otherwise overrides the conservative defaults. An incompatible
`syntax` value is diagnosed and **cannot** switch the Tree-sitter parser.
`arch`, `platform`, `abi`, and `mode` are declared source metadata,
not facts inferred from compiled output. Without explicit target data,
architecture/platform/ABI stay `unknown`. No compiler flags or program
behaviour are changed by these comments. `standard` defaults to cpp17; supported selections are cpp98, cpp03, cpp11, cpp14, cpp17, cpp20, cpp23 and aliases. It controls supported semantic availability, not parser syntax or complete compiler compliance. See [target dimensions](../../docs/adapter_target_dimensions.md).

Quick no-parser acceptance test:

```bat
nvim --headless -u NONE -c "luafile tests/c_cpp_source_directives_smoke.lua"
```

## Verify in the HUD

- On `namespace tracker_hud_sample`, **Scope** should show **Namespace**.
- On `class Counter`, **Scope** should show **Class** and preserve its owning range through method bodies.
- On `void add(int amount)` and `int value() const`, watch **Function**, parameters, and lexical blocks.
- On `template <typename T>` and `[](int n) { ... }`, see **Template** and **Lambda** constructs.
- On `for (int item : items)`, see **Range For**.
- On `using`, aliases, `new`, `delete`, and `try` (in your own sources), the corresponding constructs should be recognized.
- Basic C declarations, structs, calls, returns and assignments should still be recognized from the inherited C grammar subset.

This is source-structure inspection, **not** a compiler, debugger or runtime object-state predictor. Supported lexical binding lifetimes and direct source-observed new/delete lineage are implemented; overload resolution, runtime object values, full ownership and pointer-alias analysis are not claimed. `cpp_for_loop_lifetime_validation.cpp` and `cpp_memory_observation_validation.cpp` exercise these source facts. Registers/Stack do not infer compiled machine state. Optional informational source review is disabled by default.

## Schema/registration smoke check

```bat
nvim --headless -u NONE -c "luafile tests/adapter_contract_smoke.lua"
```

The test checks registered shapes but cannot prove actual HUD rendering; please validate in the real Neovim environment.

## Parser-backed source and discovery test

With both `c` and `cpp` Tree-sitter parsers installed in your normal
Neovim configuration, run:

```bat
nvim --headless -c "luafile tests/c_cpp_parser_smoke.lua"
```

This checks real AST nodes (including namespace, class, template, lambda,
range-for and a defaulted parameter), source/member collector output, and
cursor-line discovery. The fixture now includes
`with_default(int current, int fallback = 7)`; on that declaration line,
`fallback` should be discoverable as a parameter without including its
type or default-expression text.

Scope names should appear on declaration, not after the entire class body. Class/namespace discovery is covered; do not infer full compiler name lookup or all parent-scope ownership. Supported nested declarators, standard gates and lexical lifetime/provenance checks passed at CH335.
