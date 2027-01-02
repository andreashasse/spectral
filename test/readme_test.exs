defmodule ReadmeTest do
  use ExUnit.Case, async: true

  setup_all do
    compile("QuotedBoolean")
    %{codec: compile("MyIds")}
  end

  defp compile(name) do
    [_before, code] = File.read!("README.md") |> String.split("defmodule #{name} do", parts: 2)
    [body | _after] = String.split(code, "\n```", parts: 2)

    [{module, _beam}] = Code.compile_string("defmodule ReadmeTest.#{name} do" <> body)
    module
  end

  test "the QuotedBoolean codec reads both forms of a literal boolean and writes a boolean" do
    [{user, _beam}] =
      Code.compile_string("""
      defmodule ReadmeTest.Consent do
        use Spectral
        @type yes :: %{v: ReadmeTest.QuotedBoolean.yes() | nil}
        @type no :: %{v: ReadmeTest.QuotedBoolean.no() | nil}
        @type plain_yes :: %{v: true | nil}
        @type plain_no :: %{v: false | nil}
      end
      """)

    for {type, plain, value, other} <- [
          {:yes, :plain_yes, true, false},
          {:no, :plain_no, false, true}
        ] do
      json = ~s({"v":#{value}})
      quoted = ~s({"v":"#{value}"})

      assert {:ok, %{v: value}} == Spectral.decode(json, user, type)
      assert {:ok, %{v: value}} == Spectral.decode(quoted, user, type)
      assert {:ok, %{v: nil}} == Spectral.decode("{}", user, type)
      assert {:error, _} = Spectral.decode(~s({"v":"#{other}"}), user, type)
      assert {:error, _} = Spectral.decode(quoted, user, plain)

      assert json == %{v: value} |> Spectral.encode!(user, type) |> IO.iodata_to_binary()
      assert Spectral.schema(user, plain) == Spectral.schema(user, type)
    end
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
