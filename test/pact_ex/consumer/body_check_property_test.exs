defmodule PactEx.Consumer.BodyCheckPropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias PactEx.BodyGen
  alias PactEx.Consumer.BodyCheck

  property "decode/1 returns what JSON.encode!/1 wrote" do
    check all value <- BodyGen.json() do
      assert BodyCheck.decode(JSON.encode!(value)) == {:ok, value}
    end
  end

  property "decode/1 names the path of an object with a repeated key" do
    # Alphanumeric keys only: `format_path/1` does not escape "." or "[" in a key.
    segment =
      one_of([
        map(string(:alphanumeric, min_length: 1, max_length: 4), &{:key, &1}),
        map(integer(0..3), &{:index, &1})
      ])

    check all path <- list_of(segment, max_length: 4),
              key <- string(:alphanumeric, min_length: 1, max_length: 4) do
      json = wrap(~s({"#{key}":1,"#{key}":2}), path)

      assert {:error, message} = BodyCheck.decode(json)
      assert String.starts_with?(message, ~s(#{format(path)}: the key "#{key}" appears))
    end
  end

  property "validate/2 returns :ok or an error message for any description" do
    check all kind <- member_of([:xml, :form]), body <- BodyGen.description() do
      assert result_shape?(BodyCheck.validate(kind, body))
    end
  end

  property "check/3 returns :ok or an error message for any text" do
    text = one_of([string(:printable), map(BodyGen.description(), &JSON.encode!/1)])

    check all kind <- member_of([:xml, :form]),
              origin <- member_of([:encoded, :text]),
              text <- text do
      assert result_shape?(BodyCheck.check(kind, text, origin))
    end
  end

  defp result_shape?(:ok), do: true
  defp result_shape?({:error, message}), do: is_binary(message)
  defp result_shape?(_other), do: false

  defp wrap(inner, []), do: inner
  defp wrap(inner, [{:key, key} | rest]), do: ~s({"#{key}":#{wrap(inner, rest)}})

  defp wrap(inner, [{:index, index} | rest]),
    do: "[" <> String.duplicate("0,", index) <> wrap(inner, rest) <> "]"

  defp format(path) do
    Enum.reduce(path, "$", fn
      {:key, key}, acc -> acc <> "." <> key
      {:index, index}, acc -> "#{acc}[#{index}]"
    end)
  end
end
