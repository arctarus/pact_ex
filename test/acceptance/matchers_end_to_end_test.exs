defmodule PactEx.Acceptance.MatchersEndToEndTest do
  # Every matcher in PactEx.Matchers against a real mock server. Request-side
  # cases let the client send a value that differs from the example, so the
  # mock server enforces the rule. Response-side cases check the example
  # comes back and that the pact records the rule.
  use ExUnit.Case, async: true

  import PactEx.Matchers
  alias PactEx.{Consumer, HTTP, MismatchError}

  @moduletag :tmp_dir

  @iso "yyyy-MM-dd'T'HH:mm:ssXXX"

  # {name, matcher, client value that differs from the example, expected rule}
  @request_cases [
    {"like/1", like("Ann"), "Bob", [%{"match" => "type"}]},
    {"each_like/2 with min", each_like("x", min: 2), ["a", "b", "c"],
     [%{"match" => "type", "min" => 2}]},
    {"regex/2", regex("abc-123", "^abc-\\d+$"), "abc-999",
     [%{"match" => "regex", "regex" => "^abc-\\d+$"}]},
    {"each_key/2", each_key(%{"k1" => 1}, "^k\\d$"), %{"k9" => 2},
     [
       %{
         "match" => "eachKey",
         "rules" => [%{"match" => "regex", "regex" => "^k\\d$"}],
         "value" => ~s({"k1":1})
       }
     ]},
    {"integer/1", integer(1), 42, [%{"match" => "integer"}]},
    {"decimal/1", decimal(1.5), 9.75, [%{"match" => "decimal"}]},
    {"boolean/1", boolean(true), false, [%{"match" => "boolean"}]},
    {"datetime/2", datetime("2026-10-22T10:00:00+00:00", @iso), "2025-01-02T03:04:05+01:00",
     [%{"match" => "datetime", "format" => @iso}]},
    {"include/1", include("ell"), "say hello there", [%{"match" => "include", "value" => "ell"}]},
    {"each_like/2 with max", each_like("x", min: 1, max: 2), ["a", "b"],
     [%{"match" => "type", "min" => 1, "max" => 2}]},
    {"number/1", number(1), 2.5, [%{"match" => "number"}]},
    {"equality/1", equality("a"), "a", [%{"match" => "equality"}]},
    {"null/0", null(), nil, [%{"match" => "null"}]},
    {"date/2", date("2026-10-22", "yyyy-MM-dd"), "2025-01-02",
     [%{"match" => "date", "format" => "yyyy-MM-dd"}]},
    {"time/2", time("10:30:00", "HH:mm:ss"), "11:12:13",
     [%{"match" => "time", "format" => "HH:mm:ss"}]},
    {"values/1", values(%{"a" => 1}), %{"zz" => 1, "y" => 1}, [%{"match" => "values"}]},
    {"each_value/2", each_value(%{"a" => "xay"}, include("a")), %{"k" => "bab", "j" => "aa"},
     [
       %{
         "match" => "eachValue",
         "rules" => [%{"match" => "include", "value" => "a"}],
         "value" => ~s({"a":"xay"})
       }
     ]},
    {"array_contains/1", array_contains([%{"id" => integer(1)}, "b"]),
     ["q", %{"id" => 9}, "b", 7],
     [
       %{
         "match" => "arrayContains",
         "variants" => [
           %{
             "index" => 0,
             "rules" => %{
               "$.id" => %{"combine" => "AND", "matchers" => [%{"match" => "integer"}]}
             }
           },
           %{"index" => 1, "rules" => %{}}
         ]
       }
     ]},
    {"not_empty/1", not_empty("a"), "zzz", [%{"match" => "notEmpty"}]},
    {"semver/1", semver("1.2.3"), "4.5.6", [%{"match" => "semver"}]}
  ]

  # {name, matcher, the example the mock server returns}. The recorded rule is
  # the one of the request case with the same name.
  @response_cases [
    {"like/1", like("Ann"), "Ann"},
    {"each_like/2 with min", each_like("x", min: 2), ["x", "x"]},
    {"regex/2", regex("abc-123", "^abc-\\d+$"), "abc-123"},
    {"each_key/2", each_key(%{"k1" => 1}, "^k\\d$"), %{"k1" => 1}},
    {"integer/1", integer(1), 1},
    {"decimal/1", decimal(1.5), 1.5},
    {"boolean/1", boolean(true), true},
    {"datetime/2", datetime("2026-10-22T10:00:00+00:00", @iso), "2026-10-22T10:00:00+00:00"},
    {"include/1", include("ell"), "ell"},
    {"each_like/2 with max", each_like("x", min: 1, max: 2), ["x"]},
    {"number/1", number(1), 1},
    {"equality/1", equality("a"), "a"},
    {"null/0", null(), nil},
    {"date/2", date("2026-10-22", "yyyy-MM-dd"), "2026-10-22"},
    {"time/2", time("10:30:00", "HH:mm:ss"), "10:30:00"},
    {"values/1", values(%{"a" => 1}), %{"a" => 1}},
    {"each_value/2", each_value(%{"a" => "xay"}, include("a")), %{"a" => "xay"}},
    {"array_contains/1", array_contains([%{"id" => integer(1)}, "b"]), [%{"id" => 1}, "b"]},
    {"not_empty/1", not_empty("a"), "a"},
    {"semver/1", semver("1.2.3"), "1.2.3"}
  ]

  @expected_rules Map.new(@request_cases, fn {name, _matcher, _value, rules} -> {name, rules} end)

  defp pact(dir), do: PactEx.new("matchers-consumer", "matchers-provider", pact_dir: dir)

  defp read_pact(dir), do: PactFile.read!(dir, {"matchers-consumer", "matchers-provider"})

  defp request_interaction(matcher) do
    HTTP.interaction("matcher in request body")
    |> HTTP.with_request(:post, "/things", body: %{"v" => matcher})
    |> HTTP.will_respond_with(201)
  end

  defp post(mock, value) do
    Req.post!(mock.url <> "/things", json: %{"v" => value}, retry: false)
  end

  defp run_request(dir, matcher, value) do
    Consumer.run(pact(dir), [request_interaction(matcher)], fn mock -> post(mock, value) end)
  end

  defp rules(dir, side, path) do
    [written] = read_pact(dir)["interactions"]
    get_in(written, [side, "matchingRules", "body", path, "matchers"])
  end

  describe "request-side matchers accept a different value that satisfies the rule" do
    for {name, matcher, value, expected} <- @request_cases do
      test name, %{tmp_dir: dir} do
        assert :ok =
                 run_request(dir, unquote(Macro.escape(matcher)), unquote(Macro.escape(value)))

        assert rules(dir, "request", "$.v") == unquote(Macro.escape(expected))
      end
    end
  end

  describe "response-side matchers return the example" do
    for {name, matcher, example} <- @response_cases do
      test name, %{tmp_dir: dir} do
        interaction =
          HTTP.interaction("matcher in response body")
          |> HTTP.with_request(:get, "/things")
          |> HTTP.will_respond_with(200, body: %{"v" => unquote(Macro.escape(matcher))})

        assert :ok =
                 Consumer.run(pact(dir), [interaction], fn mock ->
                   resp = Req.get!(mock.url <> "/things", retry: false)
                   assert resp.body == %{"v" => unquote(Macro.escape(example))}
                 end)

        assert rules(dir, "response", "$.v") ==
                 unquote(Macro.escape(Map.fetch!(@expected_rules, name)))
      end
    end
  end

  # The mock server names the body path and the rule it enforced.
  # `path` is where the rule failed: `$.v`, or `$.v.key` for a rule on each value.
  # arrayContains reports one mismatch per variant that is missing, so more than
  # one is fine, and the first one is checked.
  defp assert_body_mismatch(result, text, path \\ "$.v") do
    assert {:error, %MismatchError{mismatches: [mismatch]}} = result
    assert %{"type" => "request-mismatch", "mismatches" => [detail | _]} = mismatch
    assert %{"type" => "BodyMismatch", "path" => ^path, "mismatch" => message} = detail
    assert message =~ text
  end

  describe "request-side matchers reject a value that breaks the rule" do
    test "regex/2 with a non-matching string", %{tmp_dir: dir} do
      dir
      |> run_request(regex("abc-123", "^abc-\\d+$"), "nope")
      |> assert_body_mismatch("to match")

      refute File.exists?(Path.join(dir, "matchers-consumer-matchers-provider.json"))
    end

    test "integer/1 with a string", %{tmp_dir: dir} do
      dir |> run_request(integer(1), "42") |> assert_body_mismatch("integer")
    end

    test "each_like/2 with fewer elements than min", %{tmp_dir: dir} do
      dir
      |> run_request(each_like("x", min: 2), ["only-one"])
      |> assert_body_mismatch("minimum size of 2")
    end

    test "each_like/2 with more elements than max", %{tmp_dir: dir} do
      dir
      |> run_request(each_like("x", min: 1, max: 2), ["a", "b", "c"])
      |> assert_body_mismatch("maximum size of 2")
    end

    # {name, matcher, client value that breaks the rule, text of the mismatch, path}
    for {name, matcher, value, text, path} <- [
          {"number/1", number(1), "1", "number", "$.v"},
          {"equality/1", equality("a"), "b", "to be equal", "$.v"},
          {"null/0", null(), "x", "null", "$.v"},
          {"date/2", date("2026-10-22", "yyyy-MM-dd"), "nope", "date", "$.v"},
          {"time/2", time("10:30:00", "HH:mm:ss"), "nope", "time", "$.v"},
          {"values/1", values(%{"a" => 1}), %{"zz" => 5}, "to be equal", "$.v.zz"},
          {"each_value/2", each_value(%{"a" => "xay"}, include("a")), %{"k" => "zzz"},
           "to include", "$.v.k"},
          {"array_contains/1", array_contains([%{"id" => integer(1)}, "b"]), ["q"],
           "was not found in the actual list", "$.v"},
          {"not_empty/1", not_empty("a"), "", "empty", "$.v"},
          {"semver/1", semver("1.2.3"), "nope", "semantic version", "$.v"}
        ] do
      test name, %{tmp_dir: dir} do
        dir
        |> run_request(unquote(Macro.escape(matcher)), unquote(Macro.escape(value)))
        |> assert_body_mismatch(unquote(text), unquote(path))
      end
    end
  end

  # pact_ffi does not check the spec version of a rule: a V4 rule goes into a V3
  # pact file as it is. A reader that only knows V3 may ignore or reject it.
  describe "V4 rules in a V3 pact" do
    for {name, matcher, value, rule} <- [
          {"array_contains/1", array_contains(["b"]), ["b"], "arrayContains"},
          {"not_empty/1", not_empty("a"), "a", "notEmpty"},
          {"semver/1", semver("1.2.3"), "1.2.3", "semver"}
        ] do
      test "#{name} is written to the file", %{tmp_dir: dir} do
        pact = PactEx.new("matchers-consumer", "matchers-provider", pact_dir: dir, spec: :v3)

        assert :ok =
                 Consumer.run(
                   pact,
                   [request_interaction(unquote(Macro.escape(matcher)))],
                   fn mock ->
                     post(mock, unquote(Macro.escape(value)))
                   end
                 )

        assert [%{"match" => unquote(rule)} | _] = rules(dir, "request", "$.v")
      end
    end
  end
end
