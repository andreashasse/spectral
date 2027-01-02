defmodule SpectralFieldCaseTest do
  # Not async: some tests change the application environment of spectra
  use ExUnit.Case, async: false

  defp encode!(data, type) do
    data |> Spectral.encode!(FieldCaseModule, type) |> IO.iodata_to_binary()
  end

  defp use_camel(_context) do
    Application.put_env(:spectra, :field_case, :camel)
    on_exit(fn -> Application.delete_env(:spectra, :field_case) end)
  end

  test "field_case: :camel names the fields, and field_aliases wins" do
    user = %FieldCaseModule{user_id: 1, display_name: "Al"}

    assert ~s({"name":"Al","userId":1}) == encode!(user, :t)
    assert {:ok, user} == Spectral.decode(~s({"userId":1,"name":"Al"}), FieldCaseModule, :t)

    assert %{properties: %{"userId" => _, "name" => _}} =
             Spectral.schema(FieldCaseModule, :t, :json_schema, [:pre_encoded])
  end

  describe "config :spectra, :field_case, :camel" do
    setup :use_camel

    test "applies to all types except those with field_case: :none" do
      assert ~s({"userId":1}) == encode!(%{user_id: 1}, :default)
      assert ~s({"user_id":1}) == encode!(%{user_id: 1}, :snake)
    end

    test "two fields with the same JSON name raise an ArgumentError" do
      message = ~r/invalid spectral :field_case for :clash in FieldCaseModule: .*"userId"/
      json = ~s({"userId":1})

      assert_raise ArgumentError, message, fn -> encode!(%{user_id: 1, userId: 2}, :clash) end
      assert_raise ArgumentError, message, fn -> Spectral.schema(FieldCaseModule, :clash) end

      assert_raise ArgumentError, message, fn ->
        Spectral.decode(json, FieldCaseModule, :clash)
      end

      assert_raise ArgumentError, ~r/invalid spectral :field_case for :clash: /, fn ->
        Spectral.decode(json, FieldCaseModule.__spectra_type_info__(), :clash)
      end
    end
  end
end
