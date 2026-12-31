defmodule ReadmeTest do
  use ExUnit.Case, async: true

  setup_all do
    [_before, code] = File.read!("README.md") |> String.split("defmodule MyIds do", parts: 2)
    [body | _after] = String.split(code, "\n```", parts: 2)

    [{module, _beam}] = Code.compile_string("defmodule ReadmeTest.MyIds do" <> body)
    %{codec: module}
  end

  test "the MyIds codec works in a field of a type in another module" do
    [{user, _beam}] =
      Code.compile_string("""
      defmodule ReadmeTest.User do
        use Spectral
        @type t :: %{id: ReadmeTest.MyIds.user_id()}
      end
      """)

    assert ~s({"id":"user_42"}) ==
             %{id: "42"} |> Spectral.encode!(user, :t) |> IO.iodata_to_binary()

    assert {:ok, %{id: "42"}} == Spectral.decode(~s({"id":"user_42"}), user, :t)
  end

  test "the MyIds codec adds, checks and removes the prefix of each type", %{codec: codec} do
    for {type, json} <- [user_id: ~s("user_42"), org_id: ~s("org_42")] do
      assert json == "42" |> Spectral.encode!(codec, type) |> IO.iodata_to_binary()
      assert {:ok, "42"} == Spectral.decode(json, codec, type)

      assert {:error, [%Spectral.Error{type: :type_mismatch}]} =
               Spectral.decode(~s("other_42"), codec, type)

      assert {:error, [%Spectral.Error{type: :type_mismatch}]} = Spectral.encode(42, codec, type)
    end

    assert %{type: "string", pattern: "^user_"} =
             Spectral.schema(codec, :user_id, :json_schema, [:pre_encoded])
  end
end
