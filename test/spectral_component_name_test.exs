defmodule SpectralComponentNameTest do
  use ExUnit.Case, async: true

  alias Spectral.OpenAPI

  defp openapi(modules) do
    endpoints =
      for module <- modules do
        response =
          OpenAPI.response(200, "ok") |> OpenAPI.response_with_body(module, {:type, :t, 0})

        OpenAPI.endpoint(:get, "/#{inspect(module)}") |> OpenAPI.add_response(response)
      end

    OpenAPI.endpoints_to_openapi(%{title: "API", version: "1"}, endpoints, [:pre_encoded])
  end

  test "component_name separates two types with the same default name" do
    {:ok, spec} = openapi([ComponentNameModule.User, ComponentNameModule.Admin.User])

    assert ["AdminUser", "User"] == spec["components"]["schemas"] |> Map.keys() |> Enum.sort()
  end

  test "two types with the same name raise" do
    assert_raise ArgumentError, ~r/schema name User is used by both/, fn ->
      openapi([ComponentNameModule.User, ComponentNameModule.Guest.User])
    end
  end
end
