defmodule AbstractCodeEdgesModule do
  @moduledoc false

  use Spectral

  @type int_key :: %{1 => binary()}
  @type neg_key :: %{-1 => binary()}
  @type optional_int_key :: %{optional(1) => binary(), required(-2) => binary()}
  @type list_key :: %{[] => binary()}
  @type nonempty_maybe_improper :: nonempty_maybe_improper_list(integer(), atom())
  @type nonempty_maybe_improper_any :: nonempty_maybe_improper_list()

  @spec chained([a]) :: %{b: {a, b}} when a: [b], b: integer()
  def chained([a | _]), do: %{b: {a, hd(a)}}

  @spec nothing(a) :: [a] when a: nil
  def nothing(a), do: [a]

  @spec named(a :: a) :: {:ok, a} | Enumerable.t(a) when a: integer()
  def named(a), do: {:ok, a}
end
