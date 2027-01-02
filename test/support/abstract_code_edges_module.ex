defmodule AbstractCodeEdgesModule do
  @moduledoc false

  use Spectral

  alias DiscriminatorModule, as: Disc

  defmodule Sub do
    @moduledoc false
    use Spectral
    @type t :: integer()
  end

  @type erlang_remote :: :calendar.date()
  @type erlang_remote_args :: :queue.queue(integer())
  @type keyword_one :: [a: integer()]
  @type keyword_many :: [a: integer(), b: atom() | nil, c: Disc.Circle.t()]
  @type alias_prefix :: Disc.Circle.t() | nil
  @type alias_prefix_struct :: %Disc.Circle{kind: :circle, radius: integer()}
  @type module_prefix :: __MODULE__.Sub.t()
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

  @spec remote(:calendar.date()) :: [a: Disc.Circle.t(), b: __MODULE__.Sub.t()]
  def remote(_date), do: []

  @spec named(a :: a) :: {:ok, a} | Enumerable.t(a) when a: integer()
  def named(a), do: {:ok, a}
end
