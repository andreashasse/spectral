defmodule ComponentNameModule do
  @moduledoc false

  defmodule User do
    @moduledoc false
    use Spectral
    defstruct [:id]
    @type t :: %__MODULE__{id: integer()}
  end

  defmodule Admin.User do
    @moduledoc false
    use Spectral
    defstruct [:name]

    spectral(component_name: "AdminUser")
    @type t :: %__MODULE__{name: String.t()}
  end

  defmodule Guest.User do
    @moduledoc false
    use Spectral
    defstruct [:token]
    @type t :: %__MODULE__{token: String.t()}
  end
end
