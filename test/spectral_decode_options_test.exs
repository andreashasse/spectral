defmodule SpectralDecodeOptionsTest do
  use ExUnit.Case, async: true

  @json ~s({"name":"Alice","address":{"street":"Main","city":"Berlin"},"zip":"1"})

  test "unknown_fields: :reject reports the unknown key" do
    assert {:ok, %Person{}} = Spectral.decode(@json, Person, :t)

    assert {:error, [error]} =
             Spectral.decode(@json, Person, :t, :json, unknown_fields: :reject)

    assert %Spectral.Error{type: :unknown_field, location: ["zip"]} = error
    assert "unknown_field at zip" == Exception.message(error)
  end

  test "unknown_fields: :reject closes the schema" do
    schema = Spectral.schema(Person, :t, :json_schema, [:pre_encoded, unknown_fields: :reject])

    assert false == schema[:additionalProperties]
  end

  test "an invalid unknown_fields value raises" do
    assert_raise ArgumentError, ~r/unknown_fields option must be ignore or reject/, fn ->
      Spectral.decode(@json, Person, :t, :json, unknown_fields: :nope)
    end
  end

  test "float_decoding: :strict rejects whole numbers" do
    assert {:ok, 1.0} == Spectral.decode("1", AllTypesModule, :t_float)

    assert {:error, [%Spectral.Error{type: :type_mismatch}]} =
             Spectral.decode("1", AllTypesModule, :t_float, :json, float_decoding: :strict)
  end
end
