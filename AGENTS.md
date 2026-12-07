# AGENTS.md

Guidance for agentic coding agents working in this repository.

## Project Overview

Spectral is a thin Elixir wrapper around the Erlang `:spectra` library. It provides:
- **Type-safe JSON encoding/decoding** via `Spectral.encode/4` and `Spectral.decode/4`
- **JSON Schema generation** via `Spectral.schema/3`
- **OpenAPI 3.1 spec generation** via `Spectral.OpenAPI`
- **Type documentation** via the `spectral/1` macro (`use Spectral`)

Most implementation complexity lives in `:spectra`/`:spectra_openapi`. Spectral's job is idiomatic Elixir delegation.

## Module Structure

| File | Purpose |
|---|---|
| `lib/spectral.ex` | Main API + `spectral/1` macro + `use Spectral` |
| `lib/spectral/openapi.ex` | OpenAPI builder API |
| `lib/spectral/error.ex` | `Spectral.Error` exception/struct |
| `lib/spectral/type_info.ex` | Type introspection helpers (wraps `:spectra_type_info`) |
| `lib/spectral/codec.ex` | `Spectral.Codec` behaviour for custom codecs |
| `test/support/` | Fixture modules compiled only in test env |

## Reading spectra source code

`spectra` is a dependency of this project. When you need to read its source code, read from `deps/spectra/` — do not navigate to directories outside this project or fetch from GitHub.

```
deps/spectra/src/        # Erlang source files
deps/spectra/include/    # Header files (.hrl)
deps/spectra/test/       # spectra's own tests
```

## Architecture

Spectral is a thin wrapper — implementation complexity lives in the Erlang `spectra` library. Each Spectral module wraps a corresponding Erlang module:

| Elixir | Erlang |
|---|---|
| `Spectral` | `:spectra` |
| `Spectral.OpenAPI` | `:spectra_openapi` |
| `Spectral.TypeInfo` | `:spectra_type_info` |
| `Spectral.Codec` | `:spectra_codec` (behaviour only) |
| `Spectral.Error` | `:sp_error` record conversion |

### `Spectral` (lib/spectral.ex)

Main API: `encode/4-5`, `decode/4-5`, `schema/3`, and bang variants. Also contains the `spectral/1` macro and `use Spectral` hook.

**`use Spectral`** injects `__spectra_type_info__/0` at compile time. This function reads the module's BEAM abstract code and enriches types and function specs with documentation from `@spectral` attributes. The pairing is by line number — each `spectral` call matches the next `@type` or `@spec` after it.

**`spectral/1` macro** accepts:
- For types: `title`, `description`, `examples`, `examples_function`, `type_parameters`
- For function specs: `summary`, `description`, `deprecated`, `tags` (list of strings)

`type_parameters` is stripped before calling `:spectra_type.add_doc_to_type/2` (which would reject it) and applied separately to `meta.parameters` — this value is forwarded as the `params` argument to `Spectral.Codec` callbacks.

### `Spectral.Codec` (lib/spectral/codec.ex)

Behaviour for custom codec modules. Implement `encode/5`, `decode/5`, and optionally `schema/4`. The 2nd argument is the module that owns the type; the 5th argument (`params`) is the `type_parameters` value from the `spectral` attribute on the type, or `:undefined`.

`use Spectral.Codec` injects `@behaviour Spectral.Codec`. The Erlang library auto-detects codec modules by checking for `'Elixir.Spectral.Codec'` in the BEAM's `behaviour` attribute — no manual registration needed.

Return `:continue` for types the codec does not handle; `{:error, errors}` for bad data on types it owns.

### `Spectral.TypeInfo` (lib/spectral/type_info.ex)

Wraps `:spectra_type_info`. Key functions: `new/2`, `get_module/1`, `find_type/3`, `get_type/3`, `find_record/2`, `find_function/3`, `get_function_doc/3`.

### `Spectral.OpenAPI` (lib/spectral/openapi.ex)

Builder pattern for OpenAPI specs. Use `endpoint/2-5` (`endpoint/3` takes an operation doc map, e.g. with `tags`, for endpoints that don't come from a module) then pipe through `add_response/2`, `with_request_body/3-4`, `with_parameter/3`, then `endpoints_to_openapi/2`.

`endpoint/5` reads function metadata from `module.__spectra_type_info__()` — the module must `use Spectral` and have a `spectral` annotation before the relevant `@spec`.

`with_request_body/4` — 4th argument is a `content_type` binary (e.g. `"application/xml"`). Description is sourced automatically from the type's `spectral` attribute.

## Commands

Tasks live in `mise.toml`; `mise tasks` lists them. **Always run `mise run format` then `mise run ci` after any change.** Both must pass cleanly.

## Code Style

### Types and Specs
- Use `@type`, `@typep`, and `@typedoc` for all significant types.
- Prefer `dynamic()` (Erlang gradual typing convention) for runtime-determined return types.
- Use `iodata()` for encoded output types, not `binary()`.
- Spec public functions with full `@spec` before the `def`.
- Optional struct fields should be typed as `SomeType.t() | nil`.

### Error Handling
- Data validation errors: return `{:error, [%Spectral.Error{}]}` — never raise.
- Configuration/programming errors (bad module, missing type, unsupported type): raise `ArgumentError`.
- Use `with` for chaining operations that return `{:ok, _} | {:error, _}`.
- Convert Erlang errors via `Spectral.Error.from_erlang/1` or `from_erlang_list/1`.

### Imports and Dependencies
- Use `require Record` + `Record.extract(..., from_lib: "spectra/include/...")` — never hard-coded relative paths (`deps/...`).
- `from_lib:` resolves via `:code.lib_dir/1`; use it consistently in both lib and test files.
- Test fixtures that need Erlang records must also use `from_lib:`.

### Macros
- The `spectral/1` macro captures `__CALLER__.line` to pair documentation with the next `@type`.
- Place `spectral(...)` before (not necessarily immediately before) the `@type` it documents.
- `use Spectral` registers `@spectral` (accumulating), imports `spectral/1`, and injects `__spectra_type_info__/0`.
- `__before_compile__` pairs `@spectral` attributes with `@type`/`@typep` by line number.

### OpenAPI Builder Pattern
- Always use the fluent pipe-based builder: `endpoint/2` → `with_*` → `add_response/2`.
- For OpenAPI schema generation, type refs must be `{:type, :t, 0}` tuples, not plain atoms.
- For encode/decode/schema, plain atoms like `:t` are fine as `type_ref`.

## Testing Conventions

- Test files live in `test/` and are named `*_test.exs`.
- Support/fixture modules live in `test/support/` and are compiled via `elixirc_paths(:test)`.
- Fixture modules must have `@moduledoc false`.
- Use `doctest Spectral` in `SpectralTest` — keep doctest examples accurate.
- Prefer `assert {:ok, expected} == actual` style assertions.

## Other Conventions

- `Spectral.TypeInfo.new(:nomodule, false)` produces a blank type_info for use in tests.

## Performance Benchmarks

`mise run perf`, then append the results to `perf.md` under the current version (from `mix.exs`) as the section header.

## Coverage

`mise run cover_diff` checks that the lines added against `main` are covered. Uncovered lines in a diff mean either add tests or remove dead code.
