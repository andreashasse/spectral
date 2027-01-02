defmodule DiscriminatorModule do
  @moduledoc false

  use Spectral

  defmodule Circle do
    @moduledoc false
    use Spectral
    defstruct [:radius, kind: :circle]
    @type t :: %__MODULE__{kind: :circle, radius: number()}
  end

  defmodule Square do
    @moduledoc false
    use Spectral
    defstruct [:side, kind: :square]
    @type t :: %__MODULE__{kind: :square, side: number()}
  end

  defmodule CardPayment do
    @moduledoc false
    use Spectral
    defstruct [:number]
    @type t :: %__MODULE__{number: String.t()}
  end

  defmodule Invoice do
    @moduledoc false
    use Spectral
    defstruct [:due]
    @type t :: %__MODULE__{due: Date.t()}
  end

  spectral(discriminator: %{property: "kind", source: :field})
  @type shape :: Circle.t() | Square.t()

  spectral(discriminator: %{property: "type", source: :struct_name})
  @type payment :: CardPayment.t() | Invoice.t()

  spectral(
    discriminator: %{
      property: "type",
      source: %{"card" => CardPayment, "invoice" => {Invoice, :t}}
    }
  )

  @type routed_payment :: CardPayment.t() | Invoice.t()

  spectral(discriminator: %{property: "type", source: %{"card" => CardPayment}})
  @type incomplete :: CardPayment.t() | Invoice.t()
end
