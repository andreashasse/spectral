defmodule FieldCaseModule do
  @moduledoc false
  use Spectral

  defstruct [:user_id, :display_name]

  spectral(field_case: :camel, field_aliases: %{display_name: "name"})
  @type t :: %__MODULE__{user_id: integer(), display_name: String.t() | nil}

  @type default :: %{user_id: integer()}

  spectral(field_case: :none)
  @type snake :: %{user_id: integer()}

  @type clash :: %{user_id: integer(), userId: integer()}
end
