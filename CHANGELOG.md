 # Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- `spectral(discriminator: %{property: "type", source: source})` on a union type chooses the member from one JSON field, and OpenAPI gets `oneOf` with a `discriminator`. `source` is `:field`, `:struct_name`, or a map from tag to struct module.
- `spectral(component_name: "AdminUser")` sets the name of a type in OpenAPI `components/schemas` and JSON Schema `$defs`.
- `Spectral.decode/5` and `Spectral.schema/4` accept `unknown_fields: :ignore | :reject`. With `:reject`, an unknown JSON key gives an `:unknown_field` error and the schema has `"additionalProperties": false`. `config :spectra, :unknown_fields` sets the default.
- `Spectral.decode/5` accepts `float_decoding: :allow_integers | :strict`.
- `spectral(field_case: :camel)` converts the field names of a type to camelCase, such as `user_id` to `"userId"`. `config :spectra, :field_case, :camel` does so for all types.
- `nonempty_maybe_improper_list/0,2` is recognized.

### Changed
- **Breaking**: The JSON Schema of a struct or a map with fixed keys has `"additionalProperties": false` only with `unknown_fields: :reject`.
- **Breaking**: `Spectral.encode/5` and `Spectral.decode/5` on a type that a codec handles now encode to and decode from JSON text, as for other types. Before, they returned the codec output and gave the codec the raw input. Use `:pre_encoded` and `:pre_decoded` for the old behavior.
- **Breaking**: `nil` in codec output and `term()` values encodes as `null`, not `"nil"`.
- **Breaking**: With `:pre_encoded`, `nil` for an `atom()` type encodes as `"nil"`, as in JSON text. Before, it was `nil`. To get `null`, put `nil` first in the type: `nil | atom()`.
- **Breaking**: Decoding `float()` accepts whole numbers such as `1` and gives `1.0`, in all formats. `float() | integer()` now decodes `1` as `1.0`, so put `integer()` first, or set `config :spectra, :float_decoding, :strict` for the old behavior.
- **Breaking**: The literal types `true` and `false` encode as JSON booleans, not strings. Decoding rejects the strings `"true"` and `"false"` that older versions wrote. To read such JSON, see [Literal booleans from older versions](README.md#literal-booleans-from-older-versions).
- **Breaking**: The JSON strings `"nil"` and `"1"` no longer decode as the literals `nil` and `1`. With `nil | String.t()`, `"nil"` stays a string. `null` still decodes as `nil`.
- **Breaking**: A `nil` map key that the type names, as in `%{optional(nil | :a) => integer()}`, encodes as `"nil"`, not `"null"`. Before, decoding dropped the entry.
- **Breaking**: OpenAPI generation raises `ArgumentError` when two different types get the same component name, or when two endpoints have the same path and method. Before, one of them was dropped.
- **Breaking**: `nil` for `only` or `field_aliases` raises, and `type_parameters: nil` reaches the codec as `nil`. Before, `nil` meant not set.
- With `:binary_string` and `:string`, `min_length`, `max_length` and `pattern` are now checked for `binary()` types too. Before, only `String.t()` types were checked.
- **Breaking**: `min_length` and `max_length` count Unicode code points, as documented. Before, they counted visible characters, so an emoji or an accented letter of several code points counted as one. To cut a text to `max_length`, use `String.codepoints/1`, not `String.slice/3`.
- **Breaking**: The schema of `nil` alone is `{"type": "null"}`. Before, it was `{"enum": [null]}`, and `{"enum": ["null"]}` in OpenAPI.
- OpenAPI lists the parameters of an operation in the order in which the code adds them. Before, the order was reversed.
- A type that refers to another type and has its own `title` keeps the other type's `description` in OpenAPI, for example on a request body.
- An invalid `spectral` field raises an `ArgumentError` that names the module and the type or function.

### Fixed
- With `:binary_string` and `:string`, `float()` and `number()` accept an exponent without a decimal point, such as `"1e3"`.
- JSON Schema and OpenAPI generation supports recursive types.
- A type that uses an Erlang module, such as `:calendar.date()`, or a keyword list with two or more keys, such as `[a: integer(), b: atom()]`, no longer stops compilation.
- A type name that starts with an alias or `__MODULE__`, such as `Pay.Card.t()` after `alias My.Pay`, refers to the right module.
- The JSON Schema of a map with integer keys, such as `%{1 => binary()}`, no longer raises.
- Variables in a `when` clause of a `@spec` are replaced also inside other types, such as `[a]`.

## [0.17.1] - 2026-12-07

### Added
- `spectral(tags: ["partner"])` before a `@spec` sets the `tags` of the function's OpenAPI operation. `Spectral.OpenAPI.endpoint/5` picks it up. Requires spectra 0.17.2, which accepts `tags` in a function annotation. A value that is not a list of strings raises `{:invalid_spectra_field, :tags, value}`.

## [0.17.0] - 2026-10-31

### Added
- `Spectral.encode/5` and `encode!/5` accept `nil_fields: :null | :omit`. For that call only, a `nil` field whose type allows `nil` is written as `null` or left out, nested values included. The schema does not change. With `config :spectra, :nil_fields, :omit`, `nil_fields: :null` raises `ArgumentError`.
- `Spectral.OpenAPI.with_nil_fields(webhook, :null)` marks a webhook whose payload is encoded with `nil_fields: :null`. Its payload schema lists every field that allows `nil` in `required` and allows `null`, nested types included. If the same type is also used without the option, the webhook gets a second schema with `Nullable` added to its name.

### Changed
- Requires spectra 0.17. Its `nil_fields` setting has a new default, `:omit_or_null`: the schema of a field whose type allows `nil` now allows `null` (`"type": ["integer", "null"]`), and the field stays optional. Encoding still leaves `nil` fields out. To keep the old schema, set `config :spectra, :nil_fields, :omit`.
- From spectra: a `nil` element in a list (`[integer() | nil]`) encodes as `null`, error `context.message` is always a binary, and a documented OpenAPI parameter or header no longer repeats its description inside its `schema`.

### Fixed
- With `config :spectra, :nil_fields, :null`, `Spectral.encode/5` with `:pre_encoded` returns `nil` for nil fields, also nested ones, instead of the atom `:null`. Jason and `JSON` encoded that atom as the string `"null"`.

## [0.16.0] - 2026-10-31

### Added
- Built-in `Spectral.Codec.NaiveDateTime` and `Spectral.Codec.Time` codecs (ISO 8601, registered automatically). Encoding a struct with such a field used to raise an opaque `ArgumentError`. Their schemas use a `pattern`, since JSON Schema `date-time` and `time` formats require an offset. Decoding accepts only strings that match that pattern, so an offset, a `Z`, a space separator or a leading `T` is rejected with `reason: :invalid_format` rather than silently dropped.

### Fixed
- `Spectral.Codec.String` errors name the alias type (e.g. `{:type, :item_id, 0}`) instead of always `{:type, :t, 0}`, so a failed `pattern` or length check points at the annotated type.
- The codec moduledocs and README no longer tell you to register built-in codecs by hand with `Application.put_env/3`, which would replace the whole codecs map. Built-ins register at startup; override them with `config :spectra, :codecs`.
- The README says that encoding and decoding stop at the first error.

### Changed
- Upgraded spectra dependency to `~> 0.16.0`. Typed map values now appear in the schema as `additionalProperties`, map keys typed `String.t()` no longer crash schema generation, a bad enum value gives one `type_mismatch` error that lists the allowed values instead of `no_match`, `Spectral.OpenAPI.response/2` accepts the status code ranges `"1XX"` to `"5XX"`, and `config :spectra, :nil_fields, :null` encodes `nil` fields as `null` (see the README).
- `inspect/2` on a `Spectral.Error` shows `context.value` as `**redacted**`, also in nested union errors, so logs do not print input values such as personal fields. The field itself is unchanged. Map keys in `location` and the input fragment in a `:decode_error` context are not redacted, and `inspect(error, structs: false)` or Erlang `~p` still print the value.
- `Exception.message/1` on a `Spectral.Error` appends `context.message` when spectra provides one, e.g. `"type_mismatch at root: Struct mismatch"`.

## [0.15.0] - 2026-10-30

### Added
- Per-operation OpenAPI `security`. The doc map given to `Spectral.OpenAPI.endpoint/3` and `Spectral.OpenAPI.webhook/3` now accepts a `:security` key holding a list of Security Requirement Objects, emitted on that operation alone and overriding the global `:security` default; `[]` opts the operation out entirely. This is what lets an API authenticate inbound calls one way and sign its outgoing webhooks another.
- OpenAPI 3.1 webhooks. `Spectral.OpenAPI.webhook/2,3` builds a webhook definition, and `Spectral.OpenAPI.to_openapi/4` generates a spec from both endpoints and webhooks, emitting the latter under the document's top-level [`webhooks`](https://spec.openapis.org/oas/v3.1.0#oasWebhooks) key. A webhook is keyed by an event name rather than a URL path, because the consumer owns the URL; the direction is inverted relative to an endpoint, so the request body is the payload the API sends and the responses describe what the consumer returns. `add_response/2`, `with_request_body/3,4` and `with_parameter/3` accept webhooks as well as endpoints, and webhook schemas share `components/schemas` with endpoints. `:path` and `:query` parameters raise on a webhook, since they can never be satisfied. `endpoints_to_openapi/2,3` are unchanged and emit no `webhooks` key. The author has not reviewed the webhook support yet.

### Fixed
- The docs used the stale names SpectralEcto and spectral_ecto (#44).

### Changed
- Upgraded spectra dependency to `~> 0.15.0`, which adds the webhook support.

## [0.14.0] - 2026-09-14

### Changed
- Upgraded spectra dependency to `~> 0.14.0` (now resolving to `0.14.1`). Doc annotations (`title`, `description`, `deprecated`, `examples`, `examples_function`) set with the `spectral/1` macro now propagate into every schema the type is inlined into — struct and map field values, list and non-empty list elements, union branches, optional map values, and remote types from other modules. Previously only the type that schema generation was entered with kept its annotations, so `deprecated: true` on a type used as a struct field produced nothing in the output. Generated JSON Schema and OpenAPI output changes accordingly for annotated sub-schemas.
- Where a type alias and the type it resolves to set the same key, the annotation nearest the use site wins; keys only one of them sets are kept from both.
- `examples` are now validated at every position the type is inlined into, and `examples_function` is invoked once per position rather than once per schema.

### Fixed
- An `examples` value that does not encode as its own type now raises `ArgumentError` with the offending example and type name instead of a raw `ErlangError`. This error is reachable from many more places now that examples are validated at every inlined position.
- `Spectral.AbstractCode` now handles the Elixir non-empty list shorthand, `[elem_type, ...]` (and bare `[...]`), matching the existing `nonempty_list(elem_type)` support. Previously these types failed to compile with `unsupported type AST`.
- `encode/4-5`, `decode/4-5`, and `schema/3-4` rescue `error in ErlangError` to translate a few known spectra configuration errors into `ArgumentError`, but that rescue clause also binds every other exception Elixir normalizes a raw BEAM error into (e.g. `%BadMapError{}`, `%KeyError{}`), not just literal `%ErlangError{}` structs. Any unrelated crash inside spectra therefore hit `handle_erlang_error/4`'s single `%ErlangError{}` clause and failed with a misleading `FunctionClauseError` pointing at Spectral itself, discarding the original exception and stacktrace. Such crashes now reraise unchanged, with their original stacktrace intact.
- Encoding a struct with data that isn't a map (a string, integer, list, or atom) crashed with a raw `badmap` error instead of returning `{:error, [%Spectral.Error{}]}` (spectra 0.14.1). Only the struct branch of encoding was affected; plain map types, list types, record types, and decoding were unaffected.
- `Spectral.Codec.encode/5`, `Spectral.Codec.decode/5`, and `Spectral.Codec.schema/4` now accept a `{:type, name, arity}` or `{:record, name}` reference, as their `sp_type_or_ref()` specs always claimed. Previously only a resolved `sp_type()` node worked and a reference failed with a `type_mismatch` naming an unexpected type.
- The `schema/5` callback is declared to return `map() | :continue`. Returning `:continue` for types a codec does not handle was already documented and supported, but the callback spec said `map()`.
- The README's custom codec example used the pre-0.12.0 callback signatures (`encode/7`, `decode/7`, `schema/6` with a separate `params` argument). Copying it produced callbacks that did not match the behaviour. The example and the `type_parameters` section now show the current `encode/6`, `decode/6`, and `schema/5`, and read `type_parameters` via `:spectra_type.parameters/1`.

### Added
- A "Spectral and Ecto" README section on storing Spectral-typed values in `jsonb` columns, including two ways to handle a column whose type varies per row: a self-describing tagged union, and a type reference taken from a sibling column. Packaging the `Ecto.ParameterizedType` wrapper itself is left to a separate `ecto_spectral` library, which can depend on Ecto and test against a real database.

## [0.13.0] - 2026-05-07

### Added
- `field_aliases` option in the `spectral/1` macro: map Elixir field name atoms to custom JSON key binaries (e.g. `field_aliases: %{first_name: "firstName"}`). Works for struct types and map literal fields. Applies after `only` filtering and is reflected in generated JSON Schemas.
- `field_aliases` and `only` now propagate through type aliases — both local user-type references and remote module types. Transforms declared on a type alias are applied when the reference is resolved during encode/decode/schema generation.

## [0.12.0] - 2026-04-28

### Added
- `Spectral.Codec.String` — built-in codec for `String.t()` that validates UTF-8 strings and optionally enforces `min_length`, `max_length`, `pattern`, and `format` constraints via `type_parameters`
- Built-in codecs (Date, DateTime, MapSet, String) are automatically registered at application startup; user-configured codecs always take precedence

### Changed
- `use Spectral` now builds type information at compile time, eliminating BEAM abstract code reads on every call to `__spectra_type_info__/0`. No API changes — this is a transparent performance improvement for all modules that `use Spectral`.
- **BREAKING**: Codec callbacks reduced from 7 to 6 arguments. The separate `params` argument has been removed — read `type_parameters` inside your callback via `:spectra_type.parameters(target_type)` instead. The `module` argument is renamed `caller_type_info` and `sp_type` is renamed `target_type`. Update all `encode/7`, `decode/7`, and `schema/6` clauses to the new 6-arg signatures.

## [0.11.0] - 2026-04-14

### Added
- `Spectral.Codec.encode/4`, `decode/4`, and `schema/3` helper functions for codec implementers — allow codecs to recursively encode, decode, and generate schemas for nested types without needing to call the top-level `Spectral` API directly

### Changed
- Upgraded spectra dependency to `~> 0.11.1`

### Fixed
- Callback arities corrected in built-in codecs (`Spectral.Codec.Date`, `Spectral.Codec.DateTime`, `Spectral.Codec.MapSet`)

## [0.10.0] - 2026-04-08

### Added
- **Struct defaults on decode**: missing JSON fields are now filled from the struct's default values (`StructName.__struct__/0`) rather than defaulting to `nil`. Non-nullable fields with a `nil` default still produce a `missing_data` error.
- **`only` field filtering**: new `only` key in `spectral/1` accepts a list of field atoms — restricts which fields participate in encode, decode, and schema generation. Excluded fields are filled from struct defaults on decode and ignored on encode.

### Changed
- Upgraded spectra dependency to `~> 0.10.0`

## [0.9.2] - 2026-04-01

### Changed
- Upgraded spectra dependency to `~> 0.9.3`
- Internal: replaced O(N²) spectral pairing loop with an O(N log N) state machine — no behaviour change, compile times for large modules may improve
- README: added Configuration section documenting `spectra` application environment options

## [0.9.1] - 2026-03-26

### Fixed
- String constraint parameters (`min_length`, `max_length`, `pattern`) are now correctly enforced when the type is defined as an alias for `String.t()` — e.g. `@type slug :: String.t()` with `spectral type_parameters: %{pattern: "^[a-z]+$"}`. `format` remains a schema annotation only (not enforced at encode/decode time) but is now preserved correctly for schema generation. Previously these constraints were silently ignored at encode/decode time and omitted from schema output. Requires spectra `~> 0.9.1`.
- `Spectral.Codec.Date` and `Spectral.Codec.DateTime` now correctly handle the `:binary_string` format. They previously matched on `:binary` (which is not a valid spectra format), causing them to silently return `:continue` when called via `Spectral.encode/decode` with `:binary_string` — the correct format for path variables and query parameters.

### Changed
- Upgraded spectra dependency to `~> 0.9.1`
- README: corrected all encode/decode examples to use explicit `:json` format argument; updated codec callback signatures to 6-arg form; improved section headings and structure

## [0.9.0] - 2026-03-25

### Added
- `Spectral.Type` module with `type_args/1` — extracts concrete type-variable bindings from the `sp_type` argument passed to codec callbacks, enabling codecs to recursively encode/decode generic types
- `deprecated` is now a documented `spectral` field for types — marks a type as deprecated, emitted as `"deprecated": true` in the generated JSON Schema
- `examples_function` added to the `spectral/1` macro `@doc` and `use Spectral` moduledoc

### Changed
- **BREAKING**: `Spectral.Codec` callbacks changed from 5-arg to 6-arg. A new `sp_type` argument is inserted as the 5th argument (before `params`) in `encode/6`, `decode/6`, and `schema/5`. Update all codec implementations by adding a `_sp_type` parameter before `params` in every callback clause.
- `Spectral.Codec.MapSet` for `MapSet.t(elem)` now recursively encodes, decodes, and generates schemas for each element according to its type, using `Spectral.Type.type_args/1`
- `spectral/1` macro `@doc` split into separate `@type` and `@spec` field sections, so function spec fields (`summary`, `description`, `deprecated`) are now documented on the macro itself
- Upgraded spectra dependency to `~> 0.9.0`

## [0.8.1] - 2026-03-21

### Added
- `Spectral.schema/4` — accepts an options list as the last argument, supporting the `:pre_encoded` option to return a map instead of iodata
- `Spectral.OpenAPI.endpoints_to_openapi/3` — accepts an options list, supporting the same `:pre_encoded` option
- `schema_option/0` type for the new options

### Changed
- Upgraded spectra dependency from `~> 0.8.0` to `~> 0.8.1`
- `Spectral.OpenAPI` specs now use precise exported spectra types (`endpoint_spec`, `response_spec`, `openapi_metadata`, etc.) instead of `dynamic()` / `map()`
- README revised: requirements merged into installation, sections reordered, Options table added, string/binary constraints documented, `examples_function` documented

## [0.8.0] - 2026-03-19

### Added
- `Spectral.Codec` behaviour for custom serialization/deserialization — implement `encode/5`, `decode/5`, and optionally `schema/4` to handle any type
- Built-in codecs for common Elixir types: `Spectral.Codec.DateTime`, `Spectral.Codec.Date`, and `Spectral.Codec.MapSet`
- `type_parameters` key in `spectral` attribute — passes a static value to codec callbacks as the `params` argument, enabling one codec to handle multiple type variants

### Changed
- **BREAKING**: `Spectral.OpenAPI.with_request_body/4` — the fourth argument reverted from an opts map back to a `content_type :: binary()` string; description is now sourced automatically from the type's `spectral` attribute. Update calls from `with_request_body(e, mod, schema, %{content_type: "application/xml"})` to `with_request_body(e, mod, schema, "application/xml")`.
- Upgraded spectra dependency to `~> 0.8.0`

### Removed
- **BREAKING**: `Spectral.TypeInfo.new/0` removed — use `new(module, false)` instead

## [0.7.0] - 2026-03-04

### Added
- `Spectral.OpenAPI.with_request_body/4` now accepts an opts map as the fourth argument with optional `content_type` and `description` keys
- `parameter_spec` in `Spectral.OpenAPI.with_parameter/3` now supports `description` and `deprecated` fields
- `header_spec` in `Spectral.OpenAPI.response_with_header/4` now supports a `deprecated` field
- `endpoints_to_openapi/2` metadata now supports additional `info` fields (`summary`, `description`, `terms_of_service`, `contact`, `license`) and a top-level `servers` list

### Changed
- **BREAKING**: `Spectral.OpenAPI.with_request_body/4` — the fourth argument changed from a `content_type :: binary()` string to an `opts :: map()`. Update calls from `with_request_body(e, mod, schema, "application/xml")` to `with_request_body(e, mod, schema, %{content_type: "application/xml"})`.
- Upgraded spectra dependency from `~> 0.6.0` to `~> 0.7.0`

## [0.6.0] - 2026-03-04

### Added
- `spectral/1` macro can now be placed before `@spec` definitions to attach endpoint documentation (`summary`, `description`, `deprecated`) to functions
- `Spectral.TypeInfo.get_function_doc/3` — retrieves endpoint documentation stored in a function's `sp_function_spec` metadata; returns `{:ok, doc}`, `{:error, :no_doc_found}`, or `{:error, :function_not_found}`
- `Spectral.OpenAPI.endpoint/5` — 5-argument overload that reads a function's `spectral/1` metadata from the module's type info and uses it as the OpenAPI operation documentation; raises `ArgumentError` if the function has no `spectral/1` annotation

### Changed
- Upgraded spectra dependency from `~> 0.5.1` to `~> 0.6.0`
- spectra 0.6.0 fixes the `sp_union` record default value (no user-facing impact)

## [0.5.1] - 2026-03-02

### Added
- `opts` parameter to `encode/5`, `decode/5`, `encode!/5`, and `decode!/5` for passing options to the underlying spectra library (backward-compatible: defaults to `[]`)
- `:pre_encoded` option for `encode/5`/`encode!/5`: returns intermediate JSON term (map/list) instead of iodata
- `:pre_decoded` option for `decode/5`/`decode!/5`: accepts an already-decoded JSON term as input, skipping JSON parsing

### Changed
- Upgraded spectra dependency from 0.5.0 to 0.5.1
- spectra 0.5.1 adds performance improvements via `persistent_term` caching for `__spectra_type_info__/0` calls

## [0.5.0] - 2026-02-26

### Added
- `spectral/1` annotation macro for documenting `@type`/`@typep` definitions with JSON Schema metadata (title, description, examples)
- `Spectral.TypeInfo` module for runtime type introspection via `__spectra_type_info__/0`
- OpenAPI endpoint documentation support via type annotations

## [0.4.0] - 2026-01-27

### Changed
- Upgraded spectra dependency from 0.3.2 to 0.4.0
- **BREAKING CHANGE**: `Spectral.schema/3` now returns `iodata()` directly instead of `{:ok, iodata()}` tuple, matching the new spectra 0.4.0 API

### Removed
- **BREAKING CHANGE**: Removed `Spectral.schema!/3` function as it's no longer needed (schema/3 now returns directly)

## [0.3.2] - 2026-01-25

### Changed
- Upgraded spectra dependency from 0.3.1 to 0.3.2
- Added Erlang/OTP 27+ requirement to documentation (required by spectra)
- Added documentation section explaining extra fields handling during JSON decoding

## [0.3.1] - 2026-01-25

### Changed
- Upgraded spectra dependency from 0.3.0 to 0.3.1
- Improved type specifications to use `dynamic()` instead of `term()` for runtime-determined types
- Updated project documentation to remove hardcoded dependency version references

## [0.3.0] - 2026-01-20

### Changed
- Upgraded spectra dependency from 0.2.0 to 0.3.0
- JSON Schema generation now uses JSON Schema 2020-12 (previously draft-07)
- OpenAPI specification generation now produces OpenAPI 3.1 (previously 3.0)
- Improved error messages and handling of remote types in enums and parameterized types
- Better documentation of null/optional field handling

## [0.2.0] - 2025-12-15

### Changed
- Extra fields in JSON objects are now silently ignored during decoding, allowing for forward compatibility

## [0.1.4] - 2025-12-13

### Changed
- Both missing fields and explicit `null` values in JSON now decode to `nil` for optional struct fields

## [0.1.3] - 2025-12-13

### Changed
- Support for Elixir 1.18
- Cleanup hex release configuration
- Exclude person example files from release package

## [0.1.2] - 2025-12-12

### Changed
- Make Spectral more idiomatic
- Improve API to be pipe-friendly
- Better error handling
- Update README documentation

## [0.1.1] - 2025-12-10

### Changed
- Better documentation
- Fix hex docs

## [0.1.0] - 2025-11-08

### Added
- Initial release
- Type-driven JSON encoding/decoding
- JSON Schema generation from Elixir type definitions
- OpenAPI 3.0 specification generation
- Wrapper for Erlang spectra library
- Support for nested structs
- Automatic nil value omission in JSON encoding
