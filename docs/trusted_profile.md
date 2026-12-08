# Trusted alpha validation profile (THUD-SEC-002)

TrackerHUD executes trusted Neovim runtimepath Lua adapters and loads native Tree-sitter libraries. Adapter Contract v1 validates the returned table **after** module execution; it is not a sandbox or a signature check. Only install trusted plugins, parsers and external adapter paths. Arbitrary project text is parsed, not executed by TrackerHUD. Do not add an untrusted project directory to runtimepath or enable unreviewed project-local configuration. Parser binaries are native code.

## Reproducible starting profile

The ERIDU CH04 log at ea99500 records nvim-treesitter checkout 5cd21b87, resolved against the upstream Git object to `5cd21b87616e532f40c0dea11ec35b42e3301d17`. Neovim 0.12.2 is the historical validated version; the fresh native gate records the actual executable version, LuaJIT, binary SHA-256 and accepted ABI range. Do not infer actual binary provenance from the manager revision alone.

The following are the exact install_info entries at that manager revision ([source](https://github.com/nvim-treesitter/nvim-treesitter/blob/5cd21b87616e532f40c0dea11ec35b42e3301d17/lua/nvim-treesitter/parsers.lua)).

| Grammar | Upstream | Expected manager revision |
|---|---|---|
| asm | https://github.com/RubixDev/tree-sitter-asm | 839741fef4dab5128952334624905c82b40c7133 |
| c | https://github.com/tree-sitter-grammars/tree-sitter-c | f3202ac4f1041e0b0a2b908147d5dd0e951da7b1 |
| cpp | https://github.com/tree-sitter/tree-sitter-cpp | c009222808634c1014f82438d4883753516a2c24 |
| lua | https://github.com/tree-sitter-grammars/tree-sitter-lua | 10fe0054734eec83049514ea2e718b2a56acd0c9 |
| python | https://github.com/tree-sitter/tree-sitter-python | v0.25.0 (observed tag target 293fdc02038ee2bf0e2e206711b69c90ac0d413f) |

Python's manager entry is a tag, not an immutable hash pin; the observed peeled target is recorded and checked before and after the fresh installation, not a signed attestation or proof against a tag changing between checks. Neovim 0.12.2 also ships bundled C v0.24.1 and Lua v0.5.0 parsers ([upstream dependency declarations](https://github.com/neovim/neovim/blob/v0.12.2/cmake.deps/deps.txt)). A bundled parser or an older installed parser may take precedence in the existing profile; the native probe reports the exact selected file and revision marker if present. A marker alone does not prove the binary was built from that source. Binary hashes identify bytes, not authenticity.

For a fresh trusted Lazy configuration, pin the manager and the exact TrackerHUD candidate under test. The pinned manager uses its newer install API, not the former configs module. Use Neovim 0.12.2, Git, tar, curl, tree-sitter CLI 0.26.1 or later and a working C toolchain as required by the pinned manager. Example dependency spec:

```lua
{
    "nvim-treesitter/nvim-treesitter",
    commit = "5cd21b87616e532f40c0dea11ec35b42e3301d17",
    lazy = false,
}
```

In a disposable trusted profile only, after setting up that exact manager, install all five parsers with `require("nvim-treesitter").install({"asm","c","cpp","lua","python"}):wait(300000)`. Use the normal adapter readiness diagnostic to distinguish missing/incompatible parsers from registration/contract failures. Do not blindly update parser or manager versions in a certified profile; revalidate when any identity changes.

## Evidence gate

The cumulative Windows batch includes `tests/dependency_provenance_smoke.lua`. It records exact source/installed SHA, clean working state, seven Lazy plugin revisions/origins, runtime identity and SHA-256, actual parser candidates/selected paths and binary hashes, grammar markers, ABI and real parser/adapter controls. It also starts a separate no-user-config Neovim process with a disposable cache and parser installation directory, verifies the pinned manager's tracked state and definitions, builds the five pinned grammars using the existing trusted toolchain, and checks that each selected parser comes from that new installation. This requires network access to the grammar origins and a working compiler; failure is reported as failure, not a green install. No parser/compiler installation into the normal user profile is performed by this fixture. Successful disposable files are removed after child exit; failures log the scratch path, which Neovim may remove on exit. The fixture verifies each installed parser file and revision marker, rebuilds the isolated runtimepath after installation, and requires normal runtimepath discovery to select the fresh parser before loading it. The clean profile records available compiler paths and tool versions and runs representative grammar and readiness controls, not a second entire cumulative suite. The existing-profile probe explicitly loads the first parser path in its isolated -u NONE process; it does not attest the actual loaded binary in every other configured test process. The incompatible-ABI error is a controlled diagnostic injection, not a real incompatible binary load. The missing parser probe is real. No binary or third-party parser code is redistributed by TrackerHUD in this change; dependencies retain their upstream licenses. Review actual license/notice obligations before any future bundling. No claim of hermetic builds, compiler reproducibility, verified signatures or arbitrary-runtimepath security.

Native results must supply actual hashes and version evidence before this checkpoint is developer-validated. The final candidate must repeat and reconcile provenance.
