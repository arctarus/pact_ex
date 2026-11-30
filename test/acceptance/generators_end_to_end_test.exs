defmodule PactEx.Acceptance.GeneratorsEndToEndTest do
  # Every generator in PactEx.Generators against a real mock server. A response
  # generator makes a new value on each call. A request generator keeps the
  # matcher rule and the mock server accepts any value that satisfies it. In both
  # cases the pact file records the generator.
  use ExUnit.Case, async: true

  import PactEx.Generators
  alias PactEx.{Consumer, HTTP}

  @moduletag :tmp_dir

  # {name, generator, shape of the generated value, the generator in the pact file}
  @response_cases [
    {"uuid/0", uuid(), {:match, "^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$"},
     %{"type" => "Uuid", "format" => "lower-case-hyphenated"}},
    {"uuid/1 simple", uuid(format: :simple), {:match, "^[0-9a-f]{32}$"},
     %{"type" => "Uuid", "format" => "simple"}},
    {"uuid/1 upper case", uuid(format: :upper_case_hyphenated), {:match, "^[0-9A-F-]{36}$"},
     %{"type" => "Uuid", "format" => "upper-case-hyphenated"}},
    {"uuid/1 urn", uuid(format: :urn), {:match, "^urn:uuid:[0-9a-f-]{36}$"},
     %{"type" => "Uuid", "format" => "URN"}},
    {"random_int/2", random_int(5, 9), {:range, 5..9},
     %{"type" => "RandomInt", "min" => 5, "max" => 9}},
    {"random_decimal/1", random_decimal(4), :float, %{"type" => "RandomDecimal", "digits" => 4}},
    {"random_hex/1", random_hex(6), {:match, "^[0-9a-fA-F]{6}$"},
     %{"type" => "RandomHexadecimal", "digits" => 6}},
    {"random_string/1", random_string(5), {:size, 5}, %{"type" => "RandomString", "size" => 5}},
    {"random_boolean/0", random_boolean(), :boolean, %{"type" => "RandomBoolean"}},
    {"from_regex/2", from_regex("AB-12", "^[A-Z]{2}-\\d{2}$"), {:match, "^[A-Z]{2}-\\d{2}$"},
     %{"type" => "Regex", "regex" => "^[A-Z]{2}-\\d{2}$"}},
    {"current_date/2", current_date("2026-10-22", "yyyy-MM-dd"),
     {:match, "^\\d{4}-\\d\\d-\\d\\d$"}, %{"type" => "Date", "format" => "yyyy-MM-dd"}},
    {"current_time/2", current_time("10:00:00", "HH:mm:ss"), {:match, "^\\d\\d:\\d\\d:\\d\\d$"},
     %{"type" => "Time", "format" => "HH:mm:ss"}},
    {"current_datetime/3 with expression",
     current_datetime("2026-10-22", "yyyy-MM-dd", expression: "+ 1 day"),
     {:match, "^\\d{4}-\\d\\d-\\d\\d$"},
     %{"type" => "DateTime", "format" => "yyyy-MM-dd", "expression" => "+ 1 day"}}
  ]

  defp valid?(value, {:match, pattern}), do: is_binary(value) and value =~ Regex.compile!(pattern)
  defp valid?(value, {:range, range}), do: value in range
  defp valid?(value, {:size, size}), do: is_binary(value) and byte_size(value) == size
  defp valid?(value, :float), do: is_float(value)
  defp valid?(value, :boolean), do: is_boolean(value)

  defp pact(dir), do: PactEx.new("generators-consumer", "generators-provider", pact_dir: dir)

  defp written(dir) do
    [interaction] =
      PactFile.read!(dir, {"generators-consumer", "generators-provider"})["interactions"]

    interaction
  end

  describe "response-side generators make a new value" do
    for {name, generator, shape, recorded} <- @response_cases do
      test name, %{tmp_dir: dir} do
        interaction =
          HTTP.interaction("generator in response body")
          |> HTTP.with_request(:get, "/things")
          |> HTTP.will_respond_with(200, body: %{"v" => unquote(Macro.escape(generator))})

        assert :ok =
                 Consumer.run(pact(dir), [interaction], fn mock ->
                   %{"v" => value} = Req.get!(mock.url <> "/things", retry: false).body

                   assert valid?(value, unquote(Macro.escape(shape))),
                          "generated #{inspect(value)}"
                 end)

        assert written(dir)["response"]["generators"]["body"]["$.v"] ==
                 unquote(Macro.escape(recorded))
      end
    end
  end

  test "a response generator returns a different value on each call", %{tmp_dir: dir} do
    interaction =
      HTTP.interaction("uuid twice")
      |> HTTP.with_request(:get, "/things")
      |> HTTP.will_respond_with(200, body: %{"v" => uuid()})

    assert :ok =
             Consumer.run(pact(dir), [interaction], fn mock ->
               get = fn -> Req.get!(mock.url <> "/things", retry: false).body["v"] end
               refute get.() == get.()
             end)
  end

  test "a request generator accepts any value the matcher accepts", %{tmp_dir: dir} do
    interaction =
      HTTP.interaction("generator in request body")
      |> HTTP.with_request(:post, "/things", body: %{"id" => uuid(), "n" => random_int(5, 9)})
      |> HTTP.will_respond_with(201)

    other = "11111111-2222-3333-4444-555555555555"

    assert :ok =
             Consumer.run(pact(dir), [interaction], fn mock ->
               Req.post!(mock.url <> "/things", json: %{"id" => other, "n" => 77}, retry: false)
             end)

    assert %{"$.id" => %{"type" => "Uuid"}, "$.n" => %{"type" => "RandomInt"}} =
             written(dir)["request"]["generators"]["body"]
  end

  describe "from_provider_state/3" do
    test "in the request path, query, header and body", %{tmp_dir: dir} do
      interaction =
        HTTP.interaction("provider state values")
        |> HTTP.with_request(
          :post,
          from_provider_state("/users/${id}", "/users/42"),
          query: %{"q" => from_provider_state("${q}", "abc")},
          headers: %{"x-token" => from_provider_state("Bearer ${token}", "Bearer t")},
          body: %{"id" => from_provider_state("${id}", 42, data_type: :integer)}
        )
        |> HTTP.will_respond_with(200)

      assert :ok =
               Consumer.run(pact(dir), [interaction], fn mock ->
                 Req.post!(mock.url <> "/users/42?q=abc",
                   headers: [{"x-token", "Bearer t"}],
                   json: %{"id" => 42},
                   retry: false
                 )
               end)

      generators = written(dir)["request"]["generators"]

      assert generators["path"] == %{"type" => "ProviderState", "expression" => "/users/${id}"}
      assert generators["query"]["q"]["expression"] == "${q}"
      assert generators["header"]["x-token"]["expression"] == "Bearer ${token}"

      assert generators["body"]["$.id"] ==
               %{"type" => "ProviderState", "expression" => "${id}", "dataType" => "INTEGER"}
    end
  end

  test "mock_server_url/2 builds the URL on the address of the mock server", %{tmp_dir: dir} do
    interaction =
      HTTP.interaction("mock server url")
      |> HTTP.with_request(:get, "/orders")
      |> HTTP.will_respond_with(200,
        body: %{"next" => mock_server_url("http://localhost:1/orders/1", ".*(/orders/\\d+)$")}
      )

    assert :ok =
             Consumer.run(pact(dir), [interaction], fn mock ->
               next = Req.get!(mock.url <> "/orders", retry: false).body["next"]
               assert next == mock.url <> "/orders/1"
             end)

    assert %{"type" => "MockServerURL"} = written(dir)["response"]["generators"]["body"]["$.next"]
  end

  test "a V2 pact file has no generators", %{tmp_dir: dir} do
    interaction =
      HTTP.interaction("v2")
      |> HTTP.with_request(:get, "/things")
      |> HTTP.will_respond_with(200, body: %{"v" => uuid()})

    v2 = PactEx.new("v2c", "v2p", pact_dir: dir, spec: :v2)

    assert :ok =
             Consumer.run(v2, [interaction], fn mock ->
               Req.get!(mock.url <> "/things", retry: false)
             end)

    assert [%{"response" => response}] = PactFile.read!(dir, {"v2c", "v2p"})["interactions"]
    refute response["generators"]
  end
end
