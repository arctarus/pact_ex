defmodule PactEx.GeneratorsTest do
  use ExUnit.Case, async: true

  import PactEx.Generators

  doctest PactEx.Generators

  test "every helper puts the generator type next to a matcher and an example" do
    for {gen, type} <- [
          {from_provider_state("${a}", 1), "ProviderState"},
          {mock_server_url("http://x/1", "(/1)"), "MockServerURL"},
          {uuid(), "Uuid"},
          {random_int(1, 2), "RandomInt"},
          {random_decimal(), "RandomDecimal"},
          {random_hex(), "RandomHexadecimal"},
          {random_string(), "RandomString"},
          {random_boolean(), "RandomBoolean"},
          {from_regex("a", "a"), "Regex"},
          {current_date("2026-01-01", "yyyy-MM-dd"), "Date"},
          {current_time("10:00:00", "HH:mm:ss"), "Time"},
          {current_datetime("2026-01-01", "yyyy-MM-dd"), "DateTime"}
        ] do
      assert %{"pact:generator:type" => ^type, "pact:matcher:type" => _, "value" => _} = gen
    end
  end

  describe "uuid/1" do
    test "the example matches the pattern of its format" do
      for format <- [:simple, :lower_case_hyphenated, :upper_case_hyphenated, :urn] do
        %{"value" => value, "regex" => pattern} = uuid(format: format)
        assert value =~ Regex.compile!(pattern)
      end
    end

    test "names the format as pact_models does" do
      assert %{"format" => "URN"} = uuid(format: :urn)
      assert %{"format" => "lower-case-hyphenated"} = uuid()
    end

    test "rejects an unknown format or option" do
      assert_raise ArgumentError, ~r/unknown :format :nope/, fn -> uuid(format: :nope) end
      assert_raise ArgumentError, fn -> uuid(other: 1) end
    end
  end

  test "random_hex/1 example matches its own pattern" do
    %{"value" => value, "regex" => pattern} = random_hex(6)
    assert value =~ Regex.compile!(pattern)
  end

  describe "from_provider_state/3" do
    test "data type is optional and upcased" do
      refute Map.has_key?(from_provider_state("${a}", 1), "dataType")
      assert %{"dataType" => "FLOAT"} = from_provider_state("${a}", 1.0, data_type: :float)
    end

    test "rejects an unknown data type" do
      assert_raise ArgumentError, ~r/unknown :data_type/, fn ->
        from_provider_state("${a}", 1, data_type: :bigint)
      end
    end
  end

  describe "current_datetime/3" do
    test "expression is optional" do
      refute Map.has_key?(current_datetime("2026-01-01", "yyyy-MM-dd"), "expression")

      assert %{"expression" => "+ 1 day"} =
               current_date("2026-01-01", "yyyy-MM-dd", expression: "+ 1 day")
    end

    test "rejects a non-string expression" do
      assert_raise ArgumentError, ~r/:expression must be a string/, fn ->
        current_date("2026-01-01", "yyyy-MM-dd", expression: 1)
      end
    end
  end

  test "argument guards" do
    assert_raise FunctionClauseError, fn -> random_int(5, 1) end
    assert_raise FunctionClauseError, fn -> random_string(0) end
    assert_raise FunctionClauseError, fn -> random_decimal(-1) end
  end
end
