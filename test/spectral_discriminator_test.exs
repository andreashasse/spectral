defmodule SpectralDiscriminatorTest do
  use ExUnit.Case, async: true

  alias DiscriminatorModule.CardPayment
  alias DiscriminatorModule.Circle
  alias DiscriminatorModule.Invoice
  alias DiscriminatorModule.Square

  defp encode!(data, type) do
    data |> Spectral.encode!(DiscriminatorModule, type) |> IO.iodata_to_binary()
  end

  test "field: decodes on the tag and reports the allowed tags" do
    assert {:ok, %Square{side: 2}} ==
             Spectral.decode(~s({"kind":"square","side":2}), DiscriminatorModule, :shape)

    assert {:error, [error]} =
             Spectral.decode(~s({"kind":"line"}), DiscriminatorModule, :shape)

    assert %Spectral.Error{
             type: :type_mismatch,
             location: ["kind"],
             context: %{allowed_values: ["circle", "square"]}
           } = error

    assert ~s({"kind":"circle","radius":1}) == encode!(%Circle{radius: 1}, :shape)
  end

  test "struct_name: adds the tag on encode and removes it on decode" do
    json = encode!(%CardPayment{number: "42"}, :payment)

    assert ~s({"number":"42","type":"card_payment"}) == json

    assert {:ok, %CardPayment{number: "42"}} ==
             Spectral.decode(json, DiscriminatorModule, :payment, :json, unknown_fields: :reject)
  end

  test "router map: uses the chosen tags" do
    for {tag, data} <- [
          {"card", %CardPayment{number: "42"}},
          {"invoice", %Invoice{due: ~D[2026-12-31]}}
        ] do
      json = encode!(data, :routed_payment)
      assert %{"type" => ^tag} = Jason.decode!(json)
      assert {:ok, data} == Spectral.decode(json, DiscriminatorModule, :routed_payment)
    end
  end

  test "OpenAPI: emits oneOf with a discriminator" do
    response =
      Spectral.OpenAPI.response(200, "ok")
      |> Spectral.OpenAPI.response_with_body(DiscriminatorModule, {:type, :shape, 0})

    endpoint =
      Spectral.OpenAPI.endpoint(:get, "/shape") |> Spectral.OpenAPI.add_response(response)

    {:ok, json} =
      Spectral.OpenAPI.endpoints_to_openapi(%{title: "API", version: "1"}, [endpoint])

    schemas =
      json |> IO.iodata_to_binary() |> Jason.decode!() |> get_in(["components", "schemas"])

    assert %{
             "oneOf" => [
               %{"$ref" => "#/components/schemas/Circle"},
               %{"$ref" => "#/components/schemas/Square"}
             ],
             "discriminator" => %{
               "propertyName" => "kind",
               "mapping" => %{
                 "circle" => "#/components/schemas/Circle",
                 "square" => "#/components/schemas/Square"
               }
             }
           } == schemas["Shape0"]
  end

  test "an invalid union raises a readable ArgumentError" do
    message = ~r/router map for property type has no tag mapping for member/
    module = DiscriminatorModule

    assert_raise ArgumentError, message, fn ->
      Spectral.encode(%CardPayment{number: "42"}, module, :incomplete)
    end

    assert_raise ArgumentError, message, fn ->
      Spectral.decode(~s({"type":"card"}), module, :incomplete)
    end

    assert_raise ArgumentError, message, fn -> Spectral.schema(module, :incomplete) end
  end
end
