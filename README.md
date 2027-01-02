# Spectral

Spectral provides type-safe data serialization and deserialization for Elixir types. Currently the focus is on JSON.

- **Type-safe conversion**: Convert typed Elixir values to/from external formats such as JSON, ensuring data conforms to the type specification
- **Detailed errors**: Get error messages with location information when validation fails
- **Support for complex scenarios**: Handles unions, structs, atoms, nested structures, and more

## Requirements and Installation

**Requires Erlang/OTP 27+** — Spectral uses the native `json` module introduced in OTP 27.

Add `spectral` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:spectral, "~> 0.17.1"}
  ]
end
```

By default, Spectral reads type information from `debug_info` in compiled BEAM files. This is enabled by default in Mix projects and is the recommended setup. See [Running without `debug_info`](#running-without-debug_info) if you need to strip it.

### Running without `debug_info`

Some production release tools strip `debug_info` from BEAM files to reduce binary size. If you cannot keep `debug_info`, you must compensate for every module whose types you encode or decode:

1. **Your own modules** — add `use Spectral` to each module. This injects `__spectra_type_info__/0` at compile time, embedding the type information directly into the module so it survives stripping.

2. **Dependency and OTP modules** — write a [custom codec](#custom-codecs) for every type from those modules that you encode or decode, and register it via `:spectra, :codecs` in your config.

If any type is encountered that has neither `debug_info` nor a registered codec, Spectral will raise a configuration error at runtime.

## Usage

Here's how to use Spectral for JSON serialization and deserialization:

```elixir
defmodule Person do
  use Spectral
  defmodule Address do
    use Spectral
    defstruct [:street, :city]

    @type t :: %Address{
            street: String.t(),
            city: String.t()
          }
  end

  defstruct [:name, :age, :address]

  @type t :: %Person{
          name: String.t(),
          age: non_neg_integer() | nil,
          address: Address.t() | nil
        }
end
```

```elixir
# Encode a struct to JSON
person = %Person{
  name: "Alice",
  age: 30,
  address: %Person.Address{street: "Ystader Straße", city: "Berlin"}
}

with {:ok, json_iodata} <- Spectral.encode(person, Person, :t, :json) do
  IO.iodata_to_binary(json_iodata)
  # Returns: "{\"address\":{\"city\":\"Berlin\",\"street\":\"Ystader Straße\"},\"age\":30,\"name\":\"Alice\"}"
end

# Decode JSON to a struct
json_string = ~s({"name":"Alice","age":30,"address":{"street":"Ystader Straße","city":"Berlin"}})
{:ok, person} = Spectral.decode(json_string, Person, :t, :json)

# Generate a JSON schema
schema_iodata = Spectral.schema(Person, :t)
IO.iodata_to_binary(schema_iodata)
```

Bang variants raise instead of returning error tuples:

```elixir
json =
  person
  |> Spectral.encode!(Person, :t, :json)
  |> IO.iodata_to_binary()

person = Spectral.decode!(json_string, Person, :t, :json)

schema =
  Person
  |> Spectral.schema(:t)
  |> IO.iodata_to_binary()
```

### Data Serialization API

**Parameters** for `encode/3-5`, `decode/3-5`, and `schema/2-4`:

- `data` — The data to encode/decode (Elixir value for encode, binary/iodata for decode)
- `module` — The module where the type is defined (e.g., `Person`)
- `type_ref` — The type reference, typically an atom like `:t` for `@type t`
- `format` — (optional) The data format: `:json` (default), `:binary_string`, or `:string`

The `binary_string` and `string` formats decode a single value from a binary or string — useful for path variables and query parameters:

```elixir
defmodule MyTypes do
  use Spectral

  @type role :: :admin | :user
end

# Decode a role from a query parameter like "?role=admin"
{:ok, :admin} = Spectral.decode("admin", MyTypes, :role, :binary_string)
{:error, _} = Spectral.decode("superuser", MyTypes, :role, :binary_string)

# Encode a role back to a plain string
{:ok, "admin"} = Spectral.encode(:admin, MyTypes, :role, :binary_string)
```

#### Options

`encode/5` and `decode/5` accept an options list as the last argument:

| Option | Function | Effect |
|--------|----------|--------|
| `pre_decoded` | `decode` | Input is already a parsed term — skips JSON decoding |
| `pre_encoded` | `encode`, `schema` | Returns a map/list instead of `iodata()` — skips JSON encoding |
| `nil_fields: :null \| :omit` | `encode` | Writes `nil` fields as `null` or leaves them out (see [Nil values](#nil-values)) |
| `unknown_fields: :ignore \| :reject` | `decode`, `schema` | Ignores or rejects JSON keys that the type does not have (see [Extra fields](#extra-fields)) |
| `float_decoding: :allow_integers \| :strict` | `decode` | Accepts (default) or rejects whole numbers such as `1` for `float()`. In a union, put `integer()` before `float()`, or `1` becomes `1.0` |

```elixir
# Input already decoded by a web framework (e.g. Plug already ran Jason.decode!)
{:ok, person} = Spectral.decode(decoded_map, Person, :t, :json, [:pre_decoded])

# Get a map instead of iodata (e.g. to pass to a framework that does its own encoding)
{:ok, map} = Spectral.encode(person, Person, :t, :json, [:pre_encoded])

# Get the schema as a map instead of iodata
schema_map = Spectral.schema(Person, :t, :json_schema, [:pre_encoded])
```

## Error Handling

`encode/3-5` and `decode/3-5` use a dual error handling strategy:

**Data validation errors** return `{:error, [%Spectral.Error{}]}`:
- Type mismatches (e.g., string when integer expected)
- Missing required fields
- Invalid data structure

**Configuration errors** raise exceptions:
- Module not found, unloaded, or compiled without `debug_info`
- Type not found in the specified module
- Unsupported types (e.g., `pid()`, `port()`, `tuple()`)

Use `with` for clean error handling:

```elixir
bad_json = ~s({"name":"Alice","age":"not a number"})

with {:ok, person} <- Spectral.decode(bad_json, Person, :t, :json) do
  process_person(person)
end
```

Bang functions (`encode!/3-5`, `decode!/3-5`) raise for any error, including data validation errors. Use them when you want to propagate all errors as exceptions.

`schema/2-3` returns `iodata()` directly (no result tuple) but may still raise for configuration errors.

### Error Structure

Each `%Spectral.Error{}` has:
- `location` — path to the failing value, e.g. `["user", "age"]`
- `type` — `:type_mismatch`, `:missing_data`, `:no_match`, `:not_matched_fields`, `:unknown_field`, or `:decode_error`
- `context` — additional context, e.g. `%{type: ..., value: "not a number"}`
- `message` — human-readable error message, e.g. `"type_mismatch at user.age"`. When spectra adds a hint in `context.message`, it is appended.

Encoding and decoding stop at the first error, so the list holds the error for the first invalid value found, not every invalid value in the input. Fix it and run again to find the next one.

`context.value` holds the input that failed and may contain personal data. `inspect/2` (and so `Logger`) shows it as `**redacted**`; read the field directly if you need it. `Exception.message/1` does not include it. Other parts can still carry input data: `location` holds map keys from the input (a map keyed by email addresses gives `"type_mismatch at alice@example.com"`), and a `:decode_error` context keeps a short piece of the input bytes. Redaction only applies through Elixir's `Inspect`; `inspect(error, structs: false)` and Erlang `~p` formatting print the value.

## Nil Values, Extra Fields, and Unsupported Types

### Nil values

Struct fields with `nil` values are omitted when encoding if the type allows `nil`. When decoding, missing fields and explicit JSON `null` both become `nil` if the type allows it:

```elixir
person = %Person{name: "Alice"}  # age and address are nil

with {:ok, json_iodata} <- Spectral.encode(person, Person, :t, :json) do
  IO.iodata_to_binary(json_iodata)
  # Returns: "{\"name\":\"Alice\"}"  (age and address omitted)
end

Spectral.decode(~s({"name":"Alice"}), Person, :t, :json)
# Returns: {:ok, %Person{name: "Alice", age: nil, address: nil}}

Spectral.decode(~s({"name":"Alice","age":null}), Person, :t, :json)
# Returns: {:ok, %Person{name: "Alice", age: nil, address: nil}}
```

spectra's `nil_fields` setting decides how the schema describes a field whose type allows `nil`,
and whether the encoder writes it as `null`:

| `config :spectra, :nil_fields` | Schema | Encoding of a `nil` field |
|---|---|---|
| `:omit_or_null` (default) | not required, allows `null` | left out, or `null` with `nil_fields: :null` |
| `:omit` | not required, does not allow `null` | left out |
| `:null` | required, allows `null` | `null` |

Under the default, the schema of `age` is `"type": ["integer", "null"]`, so clients accept both
forms. Choose `null` for a single call:

```elixir
Spectral.encode(person, Person, :t, :json, nil_fields: :null)
# {"address":null,"age":null,"name":"Alice"}
```

The option applies to nested structs, maps and lists too, and `nil_fields: :omit` leaves `nil`
fields out for that call. It changes only the encoding; the schema and the OpenAPI spec follow
the global setting, so an option that would break that schema raises `ArgumentError`:
`nil_fields: :null` under `:omit`, where the schema does not allow `null`, and
`nil_fields: :omit` under `:null`, where the schema requires the field.

A webhook payload is the one place where the schema can follow the option. If the code that
sends a webhook encodes the payload with `nil_fields: :null`, mark the webhook with
`Spectral.OpenAPI.with_nil_fields(webhook, :null)`. Its payload schema then lists every field
that allows `nil` in `required` and allows `null`. If the same type is also used without the
option, the webhook gets a second schema with `Nullable` added to its name.

To always write `null`, and list the field as required in the schema:

```elixir
# config/config.exs
config :spectra, :nil_fields, :null
```

To keep the schema from Spectral 0.16 and earlier, where a field that allows `nil` does not
allow `null`:

```elixir
# config/config.exs
config :spectra, :nil_fields, :omit
```

Fields whose type does not allow `nil` are unaffected. With `:pre_encoded`, a `null` field is
`nil` in the returned map, so Jason or `JSON` encode it as `null`.

### Struct defaults

When decoding JSON into an Elixir struct, missing fields are filled from the struct's default
values — the same values you get from `%MyStruct{}`. This means a JSON object that omits a
field is decoded as if the struct was constructed normally and the provided fields were patched
in.

Whether a field is **required** or **optional** in the JSON depends on its struct default and
its type:

| Struct default | Type allows `nil`? | JSON field missing → |
|---|---|---|
| any non-`nil` value | either | struct default used |
| `nil` | yes | `nil` |
| `nil` | no | **error** — field is required |

```elixir
defmodule Article do
  use Spectral

  defstruct title: nil, views: 0, published: false

  @type t :: %Article{
          title: String.t(),        # nil default, non-nullable → required in JSON
          views: non_neg_integer(), # non-nil default → optional in JSON
          published: boolean()      # non-nil default → optional in JSON
        }
end

Spectral.decode(~s({"title":"Hello"}), Article, :t)
# {:ok, %Article{title: "Hello", views: 0, published: false}}

Spectral.decode(~s({"title":"Hello","views":42,"published":true}), Article, :t)
# {:ok, %Article{title: "Hello", views: 42, published: true}}

Spectral.decode(~s({"views":42}), Article, :t)
# {:error, [...]}  — title is missing and required
```

Nested struct fields follow the same rules. If a field's type is another struct and that
struct has non-nil defaults, those defaults apply when the nested object is decoded with
missing sub-fields:

```elixir
defmodule Config do
  use Spectral

  defstruct timeout: 30, retries: 3

  @type t :: %Config{timeout: pos_integer(), retries: non_neg_integer()}
end

Spectral.decode(~s({"timeout":60}), Config, :t)
# {:ok, %Config{timeout: 60, retries: 3}}  — retries filled from struct default
```

#### Ecto schemas

Ecto schemas compile to regular Elixir structs with `__struct__/0`, so struct defaults work
automatically. Fields declared without an explicit `:default` option have a `nil` default,
making them required in JSON if their type is non-nullable.

Association fields (`has_many`, `belongs_to`, `has_one`) default to
`%Ecto.Association.NotLoaded{}`, not `nil`. Since `NotLoaded` is non-nil, those fields are
treated as optional and the `NotLoaded` struct would be used if the association is absent from
JSON. In practice you almost always want to **exclude association fields entirely** using
`only` (see below) rather than decode into them.

### Extra fields

Extra JSON fields not present in the type specification are ignored by default:

```elixir
json = ~s({"name":"Alice","age":30,"unknown_field":"ignored"})
Spectral.decode(json, Person, :t, :json)
# Returns: {:ok, %Person{name: "Alice", age: 30, address: nil}}
```

Pass `unknown_fields: :reject` to get an `:unknown_field` error instead. The same option on
`Spectral.schema/4` writes `"additionalProperties": false`:

```elixir
{:error, [%Spectral.Error{type: :unknown_field, location: ["unknown_field"]}]} =
  Spectral.decode(json, Person, :t, :json, unknown_fields: :reject)
```

To reject them everywhere, also in the OpenAPI spec:

```elixir
# config/config.exs
config :spectra, :unknown_fields, :reject
```

### Unvalidated types

`dynamic()`, `term()`, and `any()` pass through without validation. The result may not be valid JSON if encoding such data.

### Unsupported types

The following types cannot be serialized to JSON:
- `pid()`, `port()`, `reference()`
- `tuple()` (generic unstructured tuples)
- Function types

## Custom Codecs

A codec is a module that provides custom encode, decode, and schema logic for a type. Implement the `Spectral.Codec` behaviour and add `use Spectral.Codec` to your module — spectra auto-detects it via the `@behaviour` attribute in the compiled BEAM, so no registration is needed for types defined in your own module.

Here is a codec that serializes a `point` tuple as a two-element JSON array:

```elixir
defmodule MyGeoModule do
  use Spectral.Codec

  @opaque point :: {float(), float()}

  @impl Spectral.Codec
  def encode(_format, _caller_type_info, {:type, :point, 0}, _target_type, {x, y}, _config)
      when is_number(x) and is_number(y) do
    {:ok, [x, y]}
  end

  def encode(_format, _caller_type_info, {:type, :point, 0}, _target_type, data, _config) do
    {:error, [%Spectral.Error{type: :type_mismatch, location: [], context: %{type: {:type, :point, 0}, value: data}}]}
  end

  def encode(_format, _caller_type_info, _type_ref, _target_type, _data, _config), do: :continue

  @impl Spectral.Codec
  def decode(_format, _caller_type_info, {:type, :point, 0}, _target_type, [x, y], _config)
      when is_number(x) and is_number(y) do
    {:ok, {x, y}}
  end

  def decode(_format, _caller_type_info, {:type, :point, 0}, _target_type, data, _config) do
    {:error, [%Spectral.Error{type: :type_mismatch, location: [], context: %{type: {:type, :point, 0}, value: data}}]}
  end

  def decode(_format, _caller_type_info, _type_ref, _target_type, _input, _config), do: :continue

  @impl Spectral.Codec
  def schema(:json_schema, _caller_type_info, {:type, :point, 0}, _target_type, _config) do
    %{type: "array", items: %{type: "number"}, minItems: 2, maxItems: 2}
  end

  def schema(_format, _caller_type_info, _type_ref, _target_type, _config), do: :continue
end
```

Each callback must return `{:ok, result}`, `{:error, errors}`, or `:continue`. Return `{:error, ...}` when the data is invalid for a type your codec *owns*, and `:continue` for types your codec does not handle.

For container types that need to recursively encode or decode their elements, use `Spectral.Codec.encode/5`, `Spectral.Codec.decode/5`, and `Spectral.Codec.schema/4` — these preserve the runtime `config` across the traversal, unlike calling `Spectral.encode/5` directly which would start a fresh traversal.

### Codec errors

Construct `%Spectral.Error{}` structs and always return them in `{:error, [%Spectral.Error{}]}` tuples (as shown above). Spectral collects errors from multiple locations and attaches path information as it traverses nested structures. See existing usages of `%Spectral.Error{}` in the codebase for examples.

### Optional `schema/5` callback

The `schema/5` callback is optional. If a codec module does not export it, calling `Spectral.schema/3` for a type owned by that codec raises `{:schema_not_implemented, Module, TypeRef}`. Once you do export it, it receives every type defined in the codec module, so give it a catch-all clause returning `:continue` for the types the codec does not handle, exactly as with `encode/6` and `decode/6`.

### Codecs for third-party types

To handle types from modules you cannot annotate (stdlib, third-party libraries), register a codec globally in `config/config.exs` (Note: you are configuring the Erlang library `spectra` here, not `spectral`):

```elixir
config :spectra, :codecs, %{
  {SomeLibrary, {:type, :some_type, 0}} => MyCodec
}
```

Avoid `Application.put_env(:spectra, :codecs, ...)` at runtime: it replaces the whole map, including the built-in codecs registered at startup.

## Built-in Codecs

Spectral ships with codecs for Elixir's standard types. They are registered automatically at application startup — no configuration needed.

| Codec | Elixir type | JSON representation |
|---|---|---|
| `Spectral.Codec.DateTime` | `DateTime.t()` | ISO 8601 / RFC 3339 string, e.g. `"2012-04-23T18:25:43.511Z"` |
| `Spectral.Codec.Date` | `Date.t()` | ISO 8601 date string, e.g. `"2023-04-01"` |
| `Spectral.Codec.NaiveDateTime` | `NaiveDateTime.t()` | ISO 8601 string without offset, e.g. `"2023-04-01T12:30:00"` |
| `Spectral.Codec.Time` | `Time.t()` | ISO 8601 time string without offset, e.g. `"12:30:00"` |
| `Spectral.Codec.MapSet` | `MapSet.t()` / `MapSet.t(elem)` | JSON array with `uniqueItems: true` in its schema |
| `Spectral.Codec.String` | `String.t()` | UTF-8 string, optionally validated by `type_parameters` constraints |

The date/time codecs handle `:json` and `:binary_string` formats. A string that fails to parse returns a `type_mismatch` error with `%{reason: :invalid_format}` in the error context. The `NaiveDateTime` and `Time` schemas use a `pattern` rather than `format: "date-time"` or `format: "time"`, because those JSON Schema formats require a UTC offset.

User-configured codecs always take precedence over the built-ins. To override a built-in or register additional codecs, set `:spectra, :codecs` in `config/config.exs` before the application starts:

```elixir
import Config

config :spectra, :codecs, %{
  {DateTime, {:type, :t, 0}} => MyApp.Codec.DateTime  # replaces the built-in
}
```

`Range` and `Stream` do not have built-in codecs. Implement a custom `Spectral.Codec` if needed — PRs welcome.

## Spectral and Ecto

Ecto encodes and decodes `jsonb` values as Elixir maps. To convert those maps to and from
your types, use `:pre_encoded` and `:pre_decoded`:

```elixir
# The map to hand back from Ecto.Type.dump/3 as {:ok, map}
{:ok, map} = Spectral.encode(value, MyApp.Settings, :t, :json, [:pre_encoded])

# The map Ecto.Type.load/3 receives from the database
{:ok, value} = Spectral.decode(map, MyApp.Settings, :t, :json, [:pre_decoded])
```

Packaging that into an `Ecto.ParameterizedType`, so a schema can declare
`field :settings, EctoSpectral.JSONB, module: MyApp.Settings, type: :t`, is the job of the
separate `ecto_spectral` library. It lives there because it needs a real Ecto dependency and
a real Postgres instance to test against. Spectral itself has no Ecto dependency and needs
none.

### When the type varies per row

An `Ecto.ParameterizedType` cannot pick the type from another column: `load/3` receives only
the column value, and `init/1` runs at compile time. Where the discriminator lives decides
how to handle it.

| | Discriminator | Ecto field type |
|---|---|---|
| Self-describing union | inside the document | static |
| Sibling column | its own column | plain `:map` |

#### Self-describing union

Put the tag in the document, pin it to a literal atom in the type, and carry that atom as
the struct default so callers never write it by hand:

```elixir
defmodule MyApp.Shapes do
  use Spectral

  defmodule Circle do
    use Spectral
    defstruct kind: :circle, radius: nil
    @type t :: %Circle{kind: :circle, radius: float()}
  end

  defmodule Square do
    use Spectral
    defstruct kind: :square, side: nil
    @type t :: %Square{kind: :square, side: float()}
  end

  @type shape :: Circle.t() | Square.t()
end

{:ok, %{"kind" => "circle", "radius" => 1.5}} =
  Spectral.encode(%MyApp.Shapes.Circle{radius: 1.5}, MyApp.Shapes, :shape, :json, [:pre_encoded])
```

The field type stays static, so an `Ecto.ParameterizedType` handles the column unchanged.

**The literal `kind` field is not decoration.** Unions are first-match-wins and extra JSON
keys are ignored, so an untagged variant whose fields are a subset of another's will swallow
documents meant for the later variant and silently drop the extra keys. The literal atom is
what makes the alternatives mutually exclusive.

Use this when you control the document shape. It is the only option that survives the value
being copied out of the database, since the payload describes itself.

#### Type chosen by a sibling column

When the row already carries the discriminator in its own column, leave the payload column
as a plain `:map` and pass the type reference at call time. `type_ref` is an ordinary
runtime argument, so naming each type after the discriminator value is enough:

```elixir
defmodule MyApp.Notification do
  use Spectral

  alias MyApp.Notification.Email
  alias MyApp.Notification.Sms

  @type email :: Email.t()
  @type sms :: Sms.t()
end

defmodule MyApp.Message do
  use Ecto.Schema

  schema "messages" do
    field :kind, Ecto.Enum, values: [:email, :sms]
    field :payload, :map
  end

  def decode_payload(%__MODULE__{kind: kind, payload: payload}) do
    Spectral.decode(payload, MyApp.Notification, kind, :json, [:pre_decoded])
  end
end
```

Use this when the discriminator must be queryable or indexable, or when you do not control
the document shape. The tradeoff is that decoding becomes an explicit step the schema does
not enforce for you.

## Type Parameters

The `type_parameters` key in a `spectral` attribute attaches a static value to a type. Codecs read it inside `encode/6`, `decode/6`, and `schema/5` by calling `:spectra_type.parameters/1` on the `target_type` argument. When `type_parameters` is absent, that call returns `:undefined`. It also does so when the type is used inside another type, such as in a struct field. A codec that must work there reads the parameters from its own type info, as [`MyIds`](#codec-specific-configuration) does.

### String and binary constraints

For `String.t()`, `binary()`, `nonempty_binary()`, and `nonempty_string()`, `type_parameters` can enforce structural constraints — **no custom codec required**:

| Key | JSON Schema keyword | Validated at encode/decode? | Notes |
|---|---|---|---|
| `min_length` | `minLength` | yes | Unicode codepoint count, not byte count |
| `max_length` | `maxLength` | yes | Unicode codepoint count, not byte count |
| `pattern` | `pattern` | yes | PCRE regular expression |
| `format` | `format` | no | Schema annotation only |

```elixir
defmodule MyTypes do
  use Spectral

  spectral type_parameters: %{min_length: 2, max_length: 64}
  @type username :: String.t()

  spectral type_parameters: %{pattern: "^[a-z0-9_]+$", format: "hostname"}
  @type slug :: String.t()
end
```

Encoding and decoding both enforce the constraints and return an error on failure. `nonempty_binary()` and `nonempty_string()` already imply `minLength: 1`; a `min_length` parameter overrides this.

### Codec-specific configuration

`type_parameters` also lets you reuse one codec across multiple types with different configuration:

```elixir
defmodule MyIds do
  use Spectral.Codec
  use Spectral

  spectral(type_parameters: "user_")
  @type user_id :: String.t()

  spectral(type_parameters: "org_")
  @type org_id :: String.t()

  @impl Spectral.Codec
  def encode(_format, _caller_type_info, {:type, type, 0}, _target_type, id, _config)
      when type in [:user_id, :org_id] do
    if is_binary(id), do: {:ok, prefix(type) <> id}, else: mismatch(type, id)
  end

  def encode(_format, _caller_type_info, _type_ref, _target_type, _data, _config), do: :continue

  @impl Spectral.Codec
  def decode(_format, _caller_type_info, {:type, type, 0}, _target_type, encoded, _config)
      when type in [:user_id, :org_id] do
    prefix = prefix(type)

    case encoded do
      <<^prefix::binary-size(byte_size(prefix)), id::binary>> -> {:ok, id}
      _ -> mismatch(type, encoded)
    end
  end

  def decode(_format, _caller_type_info, _type_ref, _target_type, _input, _config), do: :continue

  @impl Spectral.Codec
  def schema(_format, _caller_type_info, {:type, type, 0}, _target_type, _config)
      when type in [:user_id, :org_id] do
    %{type: "string", pattern: "^" <> prefix(type)}
  end

  def schema(_format, _caller_type_info, _type_ref, _target_type, _config), do: :continue

  defp prefix(type) do
    __spectra_type_info__() |> Spectral.TypeInfo.get_type(type, 0) |> :spectra_type.parameters()
  end

  defp mismatch(type, value) do
    {:error, [%Spectral.Error{type: :type_mismatch, location: [], context: %{type: {:type, type, 0}, value: value}}]}
  end
end
```

## Documenting Types with `spectral`

You can add JSON Schema documentation to your types using the `spectral` macro. Place the `spectral` call immediately before the `@type` definition it documents:

```elixir
defmodule Person do
  use Spectral

  defstruct [:name, :age]

  spectral title: "Person", description: "A person with name and age"
  @type t :: %Person{
    name: String.t(),
    age: non_neg_integer() | nil
  }
end
```

**Supported fields for types:**
- `title` — short title for the type
- `description` — longer description
- `deprecated` — marks the type as deprecated (boolean); emitted as `"deprecated": true` in the JSON Schema
- `examples` — list of example values
- `examples_function` — `{module, function_name, args}` tuple; the function is called at schema generation time to produce examples. Use this instead of `examples` when constructing values inline is awkward. The function must be exported.
- `type_parameters` — passed as `params` to codec callbacks (see [Custom Codecs](#custom-codecs))
- `only` — list of field name atoms to include; all other fields are excluded from encode, decode, and schema generation (see [Field Filtering with `only`](#field-filtering-with-only))
- `field_aliases` — map of field name atoms to JSON key binaries, e.g. `%{first_name: "firstName"}`; applied after `only` filtering (see [Field Aliases](#field-aliases))
- `field_case` — `:camel` converts all field names to camelCase (see [camelCase Field Names](#camelcase-field-names))
- `discriminator` — the JSON field that tells the members of a union apart (see [Discriminated Unions](#discriminated-unions))
- `component_name` — name of the type in OpenAPI `components/schemas` and JSON Schema `$defs`. A `t/0` type gets the last part of its module name, so `MyApp.User.t()` and `MyApp.Admin.User.t()` both become `User`, and building the OpenAPI spec raises. Set `component_name: "AdminUser"` on one of them.

```elixir
defmodule Person do
  use Spectral

  defstruct [:name, :age]

  spectral title: "Person",
           description: "A person with name and age",
           examples_function: {__MODULE__, :examples, []}
  @type t :: %Person{name: String.t(), age: non_neg_integer()}

  def examples do
    [%Person{name: "Alice", age: 30}, %Person{name: "Bob", age: 25}]
  end
end
```

The generated schema will include the title and description:

```elixir
schema = Spectral.schema(Person, :t) |> IO.iodata_to_binary() |> Jason.decode!()
# %{"title" => "Person", "description" => "A person with name and age", "type" => "object", ...}
```

**Annotations follow the type wherever it is used.** A type annotated with `title`,
`description`, `deprecated`, `examples` or `examples_function` carries that metadata into
every schema it is inlined into — struct and map field values, list and non-empty list
elements, union branches, optional map values, and types referenced from another module:

```elixir
defmodule Payment do
  use Spectral

  spectral title: "Payer", deprecated: true
  @type payer :: String.t()

  @type request :: %{payer: payer(), amount: non_neg_integer()}
end

Spectral.schema(Payment, :request) |> IO.iodata_to_binary() |> Jason.decode!()
# properties.payer is %{"type" => "string", "title" => "Payer", "deprecated" => true}
```

When a type alias and the type it resolves to set the same key, the annotation nearest the
use site wins; keys only one of them sets are kept from both.

Three positions do not carry the annotation: a union whose members all resolve to literals
(it collapses into a single `enum` schema), a type whose schema comes from a custom codec,
and a parameterized type. An annotation on the union type itself, or on a plain type that
aliases a codec-handled type, is still kept.

Because an annotation reaches every position its type appears in, `examples` are validated
at each of them and an `examples_function` is called once per position — keep such functions
cheap and free of side effects. An example that does not encode as its own type raises
`ArgumentError` from schema generation.

**Multiple types in one module** — only types with a `spectral` call will have title/description in their schemas:

```elixir
defmodule MyModule do
  use Spectral

  spectral title: "Public API", description: "The public interface"
  @type public_api :: map()

  # No spectral call — no title/description in schema
  @type internal_type :: atom()
end
```

### Discriminated Unions

Set `discriminator` on a union type to choose the member from one JSON field. Encoding and
decoding then report errors for that member only, and OpenAPI gets `oneOf` with a
`discriminator`:

```elixir
defmodule Payments do
  use Spectral

  spectral discriminator: %{property: "type", source: :struct_name}
  @type payment :: Payments.Card.t() | Payments.Invoice.t()
end

Spectral.encode(%Payments.Card{number: "42"}, Payments, :payment)
# {"number":"42","type":"card"}
```

`source` decides where the tag comes from:

| `source` | Tag | Members |
|---|---|---|
| `:field` | The value of the struct or map field that `property` names, such as `kind: :circle` | Each member has the field, with one atom as its type. `property` is the JSON name, so with `field_case: :camel` the field `kind_of` is `"kindOf"`. For OpenAPI, each member must be a named type |
| `:struct_name` | The last part of the module name in snake case (`Payments.CreditCard` → `"credit_card"`) | Structs without a field that `property` names |
| `%{"card" => Payments.Card, "inv" => Payments.Invoice}` | The key in the map | As for `:struct_name`. Every member must be in the map |

With `:struct_name` and a map, encoding adds the tag and decoding removes it. A type that a
custom codec handles cannot be a member. An invalid union raises `ArgumentError` when it is used.

### Literal booleans from older versions

Spectral 0.17 and earlier wrote the literal types `true` and `false` as the strings `"true"` and
`"false"`. To accept such strings in JSON, give the literals a codec that reads both forms:

```elixir
defmodule QuotedBoolean do
  use Spectral.Codec
  use Spectral

  @type yes :: true
  @type no :: false

  @impl true
  def encode(_format, _type_info, _ref, _type, _data, _config), do: :continue

  @impl true
  def decode(:json, _type_info, {:type, :yes, 0}, _type, "true", _config), do: {:ok, true}
  def decode(:json, _type_info, {:type, :no, 0}, _type, "false", _config), do: {:ok, false}
  def decode(_format, _type_info, _ref, _type, _input, _config), do: :continue

  @impl true
  def schema(_format, _type_info, _ref, _type, _config), do: :continue
end
```

Use `QuotedBoolean.yes()` in place of `true`, and `QuotedBoolean.no()` in place of `false`.
Spectral 0.17 reads both forms, so old and new code can run at the same time. Remove the codec
when no JSON that you read has the strings.

### Field Filtering with `only`

The `only` key restricts which struct fields are included when encoding, decoding, and
generating schemas — similar to `@derive {Jason.Encoder, only: [...]}`. This is useful for
controlling what your API exposes without defining a separate struct.

```elixir
defmodule User do
  use Spectral

  defstruct [:id, :name, :email, :password_hash]

  # Full type — used internally, includes all fields
  @type t :: %User{
          id: pos_integer(),
          name: String.t(),
          email: String.t(),
          password_hash: binary() | nil
        }

  # Public type — password_hash excluded from encode, decode, and schema
  spectral only: [:id, :name, :email]
  @type public_t :: %User{
          id: pos_integer(),
          name: String.t(),
          email: String.t(),
          password_hash: binary() | nil
        }
end
```

```elixir
user = %User{id: 1, name: "Alice", email: "alice@example.com", password_hash: "secret"}

Spectral.encode(user, User, :public_t)
# {:ok, ~s({"email":"alice@example.com","id":1,"name":"Alice"})}
# password_hash is excluded

Spectral.decode(~s({"id":1,"name":"Alice","email":"alice@example.com"}), User, :public_t)
# {:ok, %User{id: 1, name: "Alice", email: "alice@example.com", password_hash: nil}}
# password_hash gets its struct default (nil)
```

Excluded fields present in the incoming JSON are ignored, or rejected with `unknown_fields: :reject`. Fields excluded by `only`
are filled from the struct's default values on decode (see [Struct defaults](#struct-defaults)).

`only` also works on union types such as `MyStruct | nil`, and propagates through type aliases (local or remote):

```elixir
spectral only: [:id, :name]
@type t_or_nil :: %User{...} | nil

spectral only: [:id, :name]
@type public_t :: OtherModule.t()  # only is applied when the reference is resolved
```

#### Ecto schemas and `only`

`only` is particularly useful with Ecto schemas, which typically contain fields you do not
want to expose via an API — timestamps, internal flags, association fields, and sensitive
columns such as `password_hash`:

```elixir
defmodule MyApp.User do
  use Ecto.Schema
  use Spectral

  schema "users" do
    field :name, :string
    field :email, :string
    field :password_hash, :string
    has_many :posts, MyApp.Post
    timestamps()
  end

  # Only expose name and email. Timestamps, password_hash, and the posts
  # association are all excluded. Spectral never tries to decode the
  # %Ecto.Association.NotLoaded{} default for :posts.
  spectral only: [:name, :email]
  @type public_t :: %MyApp.User{
          name: String.t() | nil,
          email: String.t() | nil,
          password_hash: String.t() | nil,
          posts: term(),
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }
end
```

You can define multiple types on the same module for different API contexts — for example a
`create_t` that accepts `name` and `email` on input, and a `response_t` that returns `id`,
`name`, and `email` on output.

#### Keeping timestamps in the type

Rather than excluding `inserted_at` and `updated_at` with `only`, you can include them in the
type as `DateTime.t() | nil`. Because Ecto sets their struct default to `nil`, the standard
nil-default rules apply:

- **Encode**: nil timestamps are omitted from JSON — a pre-insert struct serializes cleanly
  without them.
- **Decode**: timestamps absent from JSON (e.g. a client create or update request) simply
  produce `nil` — no error, because the type allows it.

This means a single type works for both write requests and read responses:

```elixir
defmodule MyApp.User do
  use Ecto.Schema
  use Spectral

  schema "users" do
    field :name, :string
    field :email, :string
    timestamps(type: :utc_datetime)
  end

  # Works for both input (timestamps absent/nil) and output (timestamps set by DB).
  # The DateTime.t() fields use the built-in Spectral.Codec.DateTime codec.
  @type t :: %MyApp.User{
          name: String.t() | nil,
          email: String.t() | nil,
          inserted_at: DateTime.t() | nil,
          updated_at: DateTime.t() | nil
        }
end
```

```elixir
# Decode a client create request — timestamps absent, no error
Spectral.decode(~s({"name":"Alice","email":"alice@example.com"}), MyApp.User, :t)
# {:ok, %MyApp.User{name: "Alice", email: "alice@example.com", inserted_at: nil, updated_at: nil}}

# Encode a struct fetched from the DB — timestamps present in JSON
user = %MyApp.User{name: "Alice", email: "alice@example.com",
                   inserted_at: ~U[2024-01-01 00:00:00Z], updated_at: ~U[2024-06-01 12:00:00Z]}
Spectral.encode(user, MyApp.User, :t)
# {:ok, ~s({"email":"alice@example.com","inserted_at":"2024-01-01T00:00:00Z",...})}

# Encode a pre-insert struct — timestamps nil, omitted from JSON
Spectral.encode(%MyApp.User{name: "Alice", email: "alice@example.com"}, MyApp.User, :t)
# {:ok, ~s({"email":"alice@example.com","name":"Alice"})}
```

`DateTime.t() | nil` is handled by the built-in `Spectral.Codec.DateTime` codec, which is
registered automatically — see [Built-in Codecs](#built-in-codecs).

### Field Aliases

The `field_aliases` key maps Erlang/Elixir field name atoms to custom JSON key binaries. To convert all fields to camelCase, use [`field_case`](#camelcase-field-names).

```elixir
defmodule User do
  use Spectral
  defstruct [:first_name, :last_name, :birth_year]

  spectral field_aliases: %{first_name: "firstName", last_name: "lastName"}
  @type t :: %User{
          first_name: String.t() | nil,
          last_name: String.t() | nil,
          birth_year: non_neg_integer() | nil
        }
end
```

```elixir
Spectral.encode(%User{first_name: "Alice", last_name: "Smith", birth_year: 1990}, User, :t)
# {:ok, ~s({"firstName":"Alice","lastName":"Smith","birth_year":1990})}

Spectral.decode(~s({"firstName":"Bob","lastName":"Jones","birth_year":1985}), User, :t)
# {:ok, %User{first_name: "Bob", last_name: "Jones", birth_year: 1985}}
```

Field aliases apply to both struct types and plain map literal fields. Aliases are also reflected in generated JSON Schemas — the schema property name uses the aliased key.

When combined with `only`, filtering happens first and aliases are applied to the remaining fields:

```elixir
spectral only: [:first_name, :last_name], field_aliases: %{first_name: "firstName"}
@type public_t :: %User{...}
```

`field_aliases` also propagates through type aliases — local references and remote module types:

```elixir
spectral field_aliases: %{first_name: "firstName"}
@type camel_t :: OtherModule.t()  # alias applied when the reference is resolved
```

### camelCase Field Names

`field_case: :camel` converts the field names of a type in JSON, JSON Schema and OpenAPI:

```elixir
defmodule Account do
  use Spectral
  defstruct [:user_id, :display_name]

  spectral field_case: :camel
  @type t :: %Account{user_id: integer(), display_name: String.t() | nil}
end

Spectral.encode(%Account{user_id: 1, display_name: "Al"}, Account, :t)
# {"displayName":"Al","userId":1}
```

It also applies to maps written inside the type. Types that the type refers to by name, such as
`Address.t()`, keep their own setting. `field_aliases` wins for the fields it lists.

To use camelCase for every type, including types from dependencies:

```elixir
# config/config.exs
config :spectra, :field_case, :camel
```

`spectral field_case: :none` keeps the original names of one type. If two fields get the same
JSON name, `ArgumentError` is raised.

### Documenting Functions (Endpoint Metadata)

The `spectral` macro also works before `@spec` definitions to attach OpenAPI endpoint documentation:

```elixir
defmodule MyController do
  use Spectral

  spectral summary: "Get user", description: "Returns a user by ID"
  @spec show(map(), map()) :: map()
  def show(_conn, _params), do: %{}
end
```

**Supported fields for function specs:**
- `summary` — short summary of the endpoint operation
- `description` — longer description
- `deprecated` — boolean

This metadata is used by `Spectral.OpenAPI.endpoint/5` to automatically populate OpenAPI operation fields — see the OpenAPI section below.

## OpenAPI Specification

> **Note:** Most users will not need to use `Spectral.OpenAPI` directly. Web framework integrations such as [phoenix_spec](https://github.com/andreashasse/phoenix_spec) build on top of it and provide a higher-level API. Use `Spectral.OpenAPI` only if you are building such an integration or need direct control over spec generation.

Spectral can generate complete [OpenAPI 3.1](https://spec.openapis.org/oas/v3.1.0) specifications for your REST APIs. This provides interactive documentation, client generation, and API testing tools.

### OpenAPI Builder API

The API uses a fluent builder pattern for constructing endpoints and responses.

#### Building Responses

```elixir
Code.ensure_loaded!(Person)

# Simple response
user_not_found_response =
  Spectral.OpenAPI.response(404, "User not found")

# Response with body
user_found_response =
  Spectral.OpenAPI.response(200, "User found")
  |> Spectral.OpenAPI.response_with_body(Person, :t)

user_created_response =
  Spectral.OpenAPI.response(201, "User created")
  |> Spectral.OpenAPI.response_with_body(Person, {:type, :t, 0})

users_found_response =
  Spectral.OpenAPI.response(200, "Users found")
  |> Spectral.OpenAPI.response_with_body(Person, {:type, :persons, 0})

# Response with response header
response_with_headers =
  Spectral.OpenAPI.response(200, "Success")
  |> Spectral.OpenAPI.response_with_body(Person, :t)
  |> Spectral.OpenAPI.response_with_header(
    "X-Rate-Limit",
    :t,
    %{description: "Requests remaining", required: false, schema: :integer}
  )
```

#### Building Endpoints

Use `endpoint/5` to automatically pull documentation from a function's `spectral` annotation:

```elixir
# Documentation comes from the spectral/1 annotation on MyController.show/2
user_get_endpoint =
  Spectral.OpenAPI.endpoint(:get, "/users/{id}", MyController, :show, 2)
  |> Spectral.OpenAPI.add_response(user_found_response)
```

Or use `endpoint/3` to pass documentation inline:

```elixir
user_get_endpoint =
  Spectral.OpenAPI.endpoint(:get, "/users/{id}", %{summary: "Get user by ID"})
  |> Spectral.OpenAPI.with_parameter(Person, %{
    name: "id",
    in: :path,
    required: true,
    schema: :string,
    description: "The user ID"
  })
  |> Spectral.OpenAPI.add_response(user_found_response)
  |> Spectral.OpenAPI.add_response(user_not_found_response)

# Add request body (for POST, PUT, PATCH)
# Description comes automatically from the spectral attribute on Person.t()
user_create_endpoint =
  Spectral.OpenAPI.endpoint(:post, "/users")
  |> Spectral.OpenAPI.with_request_body(Person, {:type, :t, 0})
  |> Spectral.OpenAPI.add_response(user_created_response)

# Override content type (defaults to "application/json")
user_create_xml_endpoint =
  Spectral.OpenAPI.endpoint(:post, "/users")
  |> Spectral.OpenAPI.with_request_body(Person, {:type, :t, 0}, "application/xml")
  |> Spectral.OpenAPI.add_response(user_created_response)

# Add query parameters
user_search_endpoint =
  Spectral.OpenAPI.endpoint(:get, "/users")
  |> Spectral.OpenAPI.with_parameter(Person, %{
    name: "search",
    in: :query,
    required: false,
    schema: :search
  })
  |> Spectral.OpenAPI.add_response(users_found_response)
```

#### Generating the OpenAPI Specification

Combine all endpoints into a complete OpenAPI spec:

```elixir
metadata = %{
  title: "My API",
  version: "1.0.0",
  # Optional fields:
  summary: "Short summary of the API",
  description: "Longer description of the API",
  terms_of_service: "https://example.com/terms",
  contact: %{name: "Support", url: "https://example.com/support", email: "support@example.com"},
  license: %{name: "MIT", url: "https://opensource.org/licenses/MIT"},
  servers: [%{url: "https://api.example.com", description: "Production"}]
}

endpoints = [
  user_get_endpoint,
  user_create_endpoint,
  user_search_endpoint
]

{:ok, json} = Spectral.OpenAPI.endpoints_to_openapi(metadata, endpoints)
```

`endpoints_to_openapi/2` returns `{:ok, iodata}` — the complete OpenAPI 3.1 spec serialized as JSON, ready to write to a file or serve over HTTP.

`endpoints_to_openapi/3` accepts the same `pre_encoded` option as `encode/5`:

| Options | Return on success |
|---------|------------------|
| (default) | `{:ok, iodata()}` — encoded JSON |
| `[:pre_encoded]` | `{:ok, map()}` — decoded map for further processing |

```elixir
{:ok, spec_map} = Spectral.OpenAPI.endpoints_to_openapi(metadata, endpoints, [:pre_encoded])
```

#### Webhooks

> **Note:** The author of this library has not reviewed the webhook support. Treat it as experimental.

OpenAPI 3.1 [webhooks](https://spec.openapis.org/oas/v3.1.0#oasWebhooks) describe requests your API *sends out*, rather than requests it receives. Build them with `Spectral.OpenAPI.webhook/2,3` and pass them to `to_openapi/4`; they are emitted under the spec's top-level `webhooks` key.

A webhook is keyed by an **event name** instead of a URL path, because the consumer owns the URL your API calls. The direction is inverted relative to an endpoint: the request body is the payload your API *sends*, and the responses describe what the consumer is expected to *return*.

```elixir
user_created_webhook =
  Spectral.OpenAPI.webhook("userCreated", :post, %{summary: "Sent when a user is created"})
  |> Spectral.OpenAPI.with_request_body(Person, {:type, :t, 0})
  |> Spectral.OpenAPI.add_response(Spectral.OpenAPI.response(200, "Acknowledged"))

{:ok, json} = Spectral.OpenAPI.to_openapi(metadata, endpoints, [user_created_webhook], [])
```

Notes:

- Responses, request bodies and parameters use the same `add_response/2`, `with_request_body/3,4` and `with_parameter/3` functions as endpoints.
- Only `:header` and `:cookie` parameters are allowed. `:path` and `:query` raise — the consumer owns the URL, so there is nothing for your API to template into.
- Responses are optional, matching OpenAPI 3.1.
- One event name can carry several methods; a webhook value is a Path Item Object, exactly like a `paths` entry.
- Webhook schemas share `components/schemas` with endpoints, so a type used by both is emitted once.
- A global `:security` requirement in the metadata is emitted at the top level and therefore applies to webhook operations too, per OpenAPI — even though its meaning is inverted there, since it would describe your API authenticating *to* the consumer. Override it with a `:security` key in the webhook's doc map, or `[]` to opt out entirely:

```elixir
# The API authenticates callers with a bearer token; its webhooks are signed
# with an HMAC header instead.
metadata = %{
  title: "My API",
  version: "1.0.0",
  security_schemes: %{
    "bearer_auth" => %{type: "http", scheme: "bearer"},
    "webhook_signature" => %{type: "apiKey", in: "header", name: "x-signature"}
  },
  security: [%{"bearer_auth" => []}]
}

webhook =
  Spectral.OpenAPI.webhook("userCreated", :post, %{
    security: [%{"webhook_signature" => []}]
  })
```

`:security` is a per-operation field, so `Spectral.OpenAPI.endpoint/3` takes it too.

## Configuration

Spectral is configured via the underlying `:spectra` application environment. Put this in `config/config.exs` (or an environment-specific file):

```elixir
import Config

config :spectra,
  # Enable the type-info cache (recommended in production).
  # Type information is read from BEAM abstract code on every encode/decode/schema
  # call by default. The cache stores it in persistent_term, keyed by module
  # version, so it invalidates automatically on code reloads.
  use_module_types_cache: true,

  # Register codecs for third-party types, or override built-in codecs.
  # Built-in codecs (Date, DateTime, NaiveDateTime, Time, MapSet, String) are registered automatically
  # at startup — only set this if you need to add or replace them.
  # See the Built-in Codecs and Custom Codecs sections for details.
  codecs: %{
    {SomeLibrary, {:type, :some_type, 0}} => MyApp.Codec.SomeType
  }
```

## Related Projects

- **[spectra](https://github.com/andreashasse/spectra)** - The underlying Erlang library that powers Spectral

## Development Status

This library is under active development. APIs may change in future versions.

## Contributing

Contributions are welcome! Please feel free to submit issues and pull requests.

## License

See LICENSE.md for details.
