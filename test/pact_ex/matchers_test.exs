defmodule PactEx.MatchersTest do
  use ExUnit.Case, async: true
  import PactEx.Matchers

  doctest PactEx.Matchers

  # Hides the value from the compile-time type checker, which would
  # otherwise warn about the deliberately invalid calls below.
  defp bad(value), do: Function.identity(value)

  describe "like/1" do
    test "wraps any value in a type matcher" do
      assert like(1) == %{"pact:matcher:type" => "type", "value" => 1}
      assert like(nil) == %{"pact:matcher:type" => "type", "value" => nil}
    end
  end

  describe "each_like/2" do
    test "wraps the example in a list with a minimum" do
      assert each_like(%{"a" => 1}) == %{
               "pact:matcher:type" => "type",
               "value" => [%{"a" => 1}],
               "min" => 1
             }

      assert each_like("x", min: 2)["min"] == 2
    end

    test "default min gives a single-element example" do
      assert each_like("x")["value"] == ["x"]
      assert each_like("x", min: 1)["value"] == ["x"]
    end

    test "repeats the example min times so it satisfies its own rule" do
      assert each_like("x", min: 3)["value"] == ["x", "x", "x"]
      assert each_like(like(1), min: 2)["value"] == List.duplicate(like(1), 2)
    end

    test "rejects a min below 1" do
      for min <- [0, -1] do
        assert_raise ArgumentError, ~r/min/, fn -> each_like("x", min: bad(min)) end
      end
    end

    test "rejects a non-integer min" do
      for min <- [1.5, "2", nil, :one] do
        assert_raise ArgumentError, ~r/min/, fn -> each_like("x", min: bad(min)) end
      end
    end

    test "adds a maximum" do
      assert each_like("x", min: 2, max: 4) == %{
               "pact:matcher:type" => "type",
               "value" => ["x", "x"],
               "min" => 2,
               "max" => 4
             }

      assert each_like("x", max: 1)["max"] == 1
      refute Map.has_key?(each_like("x", min: 2), "max")
    end

    test "rejects a max that is not a positive integer or is below min" do
      for max <- [0, -1, 1.5, "2", :two] do
        assert_raise ArgumentError, ~r/:max/, fn -> each_like("x", max: bad(max)) end
      end

      assert_raise ArgumentError, ~r/at least :min \(3\)/, fn ->
        each_like("x", min: 3, max: 2)
      end
    end

    test "rejects unknown options" do
      assert_raise ArgumentError, ~r/unknown keys \[:other\]/, fn ->
        each_like("x", other: 3)
      end
    end

    test "rejects options that are not a list" do
      assert_raise FunctionClauseError, fn -> each_like("x", bad(%{min: 1})) end
    end
  end

  describe "regex/2" do
    test "builds a regex matcher" do
      assert regex("male", "(male|female)") ==
               %{"pact:matcher:type" => "regex", "value" => "male", "regex" => "(male|female)"}
    end

    test "rejects a non-binary pattern" do
      for pattern <- [:male, 1, nil, ~r/male/] do
        assert_raise FunctionClauseError, fn -> regex("male", bad(pattern)) end
      end
    end
  end

  describe "each_key/2" do
    test "builds an eachKey matcher with a regex rule" do
      assert each_key(%{"happy" => true}, "(happy|ferocious)") == %{
               "pact:matcher:type" => "eachKey",
               "value" => %{"happy" => true},
               "rules" => [%{"pact:matcher:type" => "regex", "regex" => "(happy|ferocious)"}]
             }
    end

    test "rejects a non-binary pattern" do
      for pattern <- [:happy, 1, nil, ~r/happy/] do
        assert_raise FunctionClauseError, fn -> each_key(%{"a" => 1}, bad(pattern)) end
      end
    end

    test "rejects a non-map value" do
      for value <- ["happy", 1, nil, [{"happy", true}]] do
        assert_raise FunctionClauseError, fn -> each_key(bad(value), "happy") end
      end
    end
  end

  describe "integer/1" do
    test "builds an integer matcher" do
      assert integer(1) == %{"pact:matcher:type" => "integer", "value" => 1}
    end

    test "rejects a non-integer" do
      for value <- [1.5, "1", nil, :one] do
        assert_raise FunctionClauseError, fn -> integer(bad(value)) end
      end
    end
  end

  describe "decimal/1" do
    test "builds a decimal matcher from a float" do
      assert decimal(1.5) == %{"pact:matcher:type" => "decimal", "value" => 1.5}
    end

    test "rejects an integer, which would encode as 2 and fail the decimal rule" do
      assert_raise FunctionClauseError, fn -> decimal(bad(2)) end
    end

    test "rejects a non-number" do
      for value <- ["1.5", nil, :one] do
        assert_raise FunctionClauseError, fn -> decimal(bad(value)) end
      end
    end
  end

  describe "boolean/1" do
    test "builds a boolean matcher" do
      assert boolean(true) == %{"pact:matcher:type" => "boolean", "value" => true}
      assert boolean(false) == %{"pact:matcher:type" => "boolean", "value" => false}
    end

    test "rejects a non-boolean" do
      for value <- [nil, 1, 0, "true", :true_ish] do
        assert_raise FunctionClauseError, fn -> boolean(bad(value)) end
      end
    end
  end

  describe "datetime/2" do
    test "builds a datetime matcher" do
      assert datetime("2026-10-22T10:00:00Z", "yyyy-MM-dd'T'HH:mm:ssX") == %{
               "pact:matcher:type" => "datetime",
               "value" => "2026-10-22T10:00:00Z",
               "format" => "yyyy-MM-dd'T'HH:mm:ssX"
             }
    end

    test "rejects a non-binary value or format" do
      assert_raise FunctionClauseError, fn -> datetime(bad(1), "yyyy") end
      assert_raise FunctionClauseError, fn -> datetime("2026", bad(:yyyy)) end
      assert_raise FunctionClauseError, fn -> datetime(bad(nil), bad(nil)) end
    end
  end

  describe "include/1" do
    test "builds an include matcher" do
      assert include("ell") == %{"pact:matcher:type" => "include", "value" => "ell"}
    end

    test "rejects a non-binary substring" do
      for value <- [:ell, 1, nil] do
        assert_raise FunctionClauseError, fn -> include(bad(value)) end
      end
    end
  end

  describe "number/1" do
    test "builds a number matcher from an integer or a float" do
      assert number(1) == %{"pact:matcher:type" => "number", "value" => 1}
      assert number(1.5)["value"] == 1.5
    end

    test "rejects a non-number" do
      for value <- ["1", nil, :one] do
        assert_raise FunctionClauseError, fn -> number(bad(value)) end
      end
    end
  end

  describe "equality/1 and null/0" do
    test "build their matchers" do
      assert equality("a") == %{"pact:matcher:type" => "equality", "value" => "a"}
      assert equality(nil)["value"] == nil
      assert null() == %{"pact:matcher:type" => "null", "value" => nil}
    end
  end

  describe "date/2 and time/2" do
    test "build their matchers" do
      assert date("2026-10-22", "yyyy-MM-dd") ==
               %{"pact:matcher:type" => "date", "value" => "2026-10-22", "format" => "yyyy-MM-dd"}

      assert time("10:30:00", "HH:mm:ss") ==
               %{"pact:matcher:type" => "time", "value" => "10:30:00", "format" => "HH:mm:ss"}
    end

    test "reject a non-binary value or format" do
      for fun <- [&date/2, &time/2] do
        assert_raise FunctionClauseError, fn -> fun.(bad(1), "yyyy") end
        assert_raise FunctionClauseError, fn -> fun.("2026", bad(:yyyy)) end
      end
    end
  end

  describe "values/1" do
    test "builds a values matcher" do
      assert values(%{"a" => 1}) == %{"pact:matcher:type" => "values", "value" => %{"a" => 1}}
    end

    test "rejects a non-map" do
      for value <- [[a: 1], "a", nil] do
        assert_raise FunctionClauseError, fn -> values(bad(value)) end
      end
    end
  end

  describe "each_value/2" do
    test "takes one matcher or a list of them" do
      assert each_value(%{"a" => "x"}, include("x")) == %{
               "pact:matcher:type" => "eachValue",
               "value" => %{"a" => "x"},
               "rules" => [%{"pact:matcher:type" => "include", "value" => "x"}]
             }

      assert each_value(%{"a" => 1}, [integer(1), number(1)])["rules"] == [integer(1), number(1)]
    end

    test "rejects rules that are not matchers" do
      for rules <- [[], "x", [1], [%{"a" => 1}], nil] do
        assert_raise ArgumentError, ~r/matcher or a non-empty list/, fn ->
          each_value(%{"a" => 1}, bad(rules))
        end
      end
    end

    test "rejects a non-map value" do
      assert_raise FunctionClauseError, fn -> each_value(bad([1]), integer(1)) end
    end
  end

  describe "array_contains/1" do
    test "keeps the variants as they are" do
      variants = [%{"id" => integer(1)}, "b"]

      assert array_contains(variants) ==
               %{"pact:matcher:type" => "arrayContains", "variants" => variants}
    end

    test "rejects anything but a non-empty list" do
      for value <- [[], "a", nil, %{}] do
        assert_raise FunctionClauseError, fn -> array_contains(bad(value)) end
      end
    end
  end

  describe "not_empty/1" do
    test "builds a notEmpty matcher" do
      assert not_empty("a") == %{"pact:matcher:type" => "notEmpty", "value" => "a"}
      assert not_empty([1])["value"] == [1]
      assert not_empty(0)["value"] == 0
      assert not_empty(false)["value"] == false
    end

    test "rejects an empty example, which would fail its own rule" do
      for value <- [nil, "", [], %{}] do
        assert_raise ArgumentError, ~r/must not be empty/, fn -> not_empty(bad(value)) end
      end
    end
  end

  describe "semver/1" do
    test "builds a semver matcher" do
      assert semver("1.2.3") == %{"pact:matcher:type" => "semver", "value" => "1.2.3"}
      assert semver("2.0.0-rc.1+build.5")["value"] == "2.0.0-rc.1+build.5"
    end

    test "rejects a string that is not a semantic version" do
      for value <- ["1.2", "v1.2.3", "", "latest"] do
        assert_raise ArgumentError, ~r/semantic version/, fn -> semver(bad(value)) end
      end

      assert_raise FunctionClauseError, fn -> semver(bad(1)) end
    end
  end

  describe "nesting" do
    test "matchers nest inside matchers" do
      assert like(%{"a" => integer(1)}) == %{
               "pact:matcher:type" => "type",
               "value" => %{"a" => %{"pact:matcher:type" => "integer", "value" => 1}}
             }

      assert each_like(like("x")) == %{
               "pact:matcher:type" => "type",
               "value" => [%{"pact:matcher:type" => "type", "value" => "x"}],
               "min" => 1
             }

      assert each_key(%{"id" => regex("a1", "[a-z]\\d")}, "id")["value"] ==
               %{
                 "id" => %{"pact:matcher:type" => "regex", "value" => "a1", "regex" => "[a-z]\\d"}
               }
    end

    test "results survive JSON encoding" do
      body =
        each_like(%{
          "id" => integer(1),
          "price" => decimal(9.5),
          "active" => boolean(true),
          "name" => regex("bob", "[a-z]+"),
          "tags" => each_like(like("x"), min: 2),
          "created" => datetime("2026-10-22", "yyyy-MM-dd"),
          "email" => include("@"),
          "attrs" => each_key(%{"happy" => true}, "(happy|ferocious)"),
          "n" => number(1),
          "state" => equality("on"),
          "gone" => null(),
          "day" => date("2026-10-22", "yyyy-MM-dd"),
          "at" => time("10:30:00", "HH:mm:ss"),
          "any" => values(%{"a" => 1}),
          "scores" => each_value(%{"a" => 1}, [integer(1), number(1)]),
          "items" => array_contains([%{"id" => integer(1)}, "b"]),
          "name2" => not_empty("Ada"),
          "version" => semver("1.2.3"),
          "capped" => each_like("x", min: 1, max: 3)
        })

      assert body |> JSON.encode!() |> JSON.decode!() == body
    end
  end
end
