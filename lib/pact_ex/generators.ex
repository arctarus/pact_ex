defmodule PactEx.Generators do
  @moduledoc """
  Pact generators (V3 and V4).

  A generator tells pact_ffi to make a new value each time, instead of
  repeating the example. Each function returns a map in the pact_ffi
  "integration JSON" format, like `PactEx.Matchers`: put it where you would put
  a plain value, in a body, header, query value or path. The map holds a matcher
  (so the contract accepts any value of that kind), the example value and the
  generator.

      import PactEx.Generators

      %{
        "id" => uuid(),
        "age" => random_int(18, 99),
        "created" => current_datetime("2026-10-22T10:00:00Z", "yyyy-MM-dd'T'HH:mm:ssX")
      }

  Where a generator runs:

    * In a response, the mock server returns a new value on each call, and the
      provider verification compares the real response against the matcher.
    * In a request, the mock server accepts any value the matcher accepts. The
      verifier makes the value when it replays the request against the
      provider.
    * `from_provider_state/3` runs only in the verifier. See its docs.
    * `mock_server_url/2` runs only in the mock server.

  The pact file records the generators in a `generators` section. A V2 pact has
  no such section: the mock server still generates values, but the file loses the
  generators. Use V3 or V4.

  For a generator without a helper, use `with_generator/3`.
  """

  alias PactEx.Matchers

  @type t :: %{required(String.t()) => term()}

  @uuid_example "e2b490bd-0a15-4e07-a8f8-27d0e0e8bd1a"
  @hyphenated "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}"
  @uuid_formats %{
    simple: {"simple", "^[0-9a-fA-F]{32}$"},
    lower_case_hyphenated: {"lower-case-hyphenated", "^#{@hyphenated}$"},
    upper_case_hyphenated: {"upper-case-hyphenated", "^#{String.upcase(@hyphenated)}$"},
    urn: {"URN", "^urn:uuid:#{@hyphenated}$"}
  }
  @data_types [:string, :integer, :float, :decimal, :boolean, :raw]

  @doc """
  Adds the generator `type` to `matcher`, with its extra `attrs`.

  `type` is a pact generator type name (`"RandomInt"`, `"Uuid"`, ...). `matcher` is
  a map from `PactEx.Matchers` or any map with a `"value"`. Use it for a
  combination the helpers do not cover.

      iex> PactEx.Generators.with_generator(PactEx.Matchers.like("a"), "RandomString", %{"size" => 3})
      %{
        "pact:matcher:type" => "type",
        "value" => "a",
        "pact:generator:type" => "RandomString",
        "size" => 3
      }
  """
  @spec with_generator(map(), String.t(), map()) :: t()
  def with_generator(matcher, type, attrs \\ %{})
      when is_map(matcher) and is_binary(type) and is_map(attrs) do
    matcher |> Map.merge(attrs) |> Map.put("pact:generator:type", type)
  end

  @doc """
  The provider verifier takes the value from the provider state.

  `expression` names a value that the provider state sets, as `"${id}"` or
  `"/users/${id}"`. `example` is the value the consumer test uses. During
  verification the state handler returns the real values with `{:ok, map}`
  (see `PactEx.Verifier`) and the verifier replaces the expression with them:

      # consumer
      get("/users/42")  # path: from_provider_state("/users/${id}", "/users/42")

      # provider
      state_handler: fn "a user exists", _params, :setup ->
        {:ok, %{"id" => MyApp.Users.create!().id}}
      end

  If the state handler returns no value for the expression, the verifier sends the
  example, and the verification fails when the provider has no such data.

  Options:

    * `:data_type`: the type of the generated value, one of `:string`, `:integer`,
      `:float`, `:decimal`, `:boolean` and `:raw` (default). An expression that
      is only `${id}` keeps the JSON type of the value the state handler
      returned. Use `:integer` to turn a string into an integer.

      iex> PactEx.Generators.from_provider_state("${id}", 42, data_type: :integer)
      %{
        "pact:matcher:type" => "type",
        "value" => 42,
        "pact:generator:type" => "ProviderState",
        "expression" => "${id}",
        "dataType" => "INTEGER"
      }
  """
  @spec from_provider_state(String.t(), term(), data_type: atom()) :: t()
  def from_provider_state(expression, example, opts \\ [])
      when is_binary(expression) and is_list(opts) do
    data_type = opts |> Keyword.validate!(data_type: nil) |> Keyword.fetch!(:data_type)
    attrs = %{"expression" => expression}

    attrs =
      case data_type do
        nil -> attrs
        type when type in @data_types -> Map.put(attrs, "dataType", upcase(type))
        other -> raise ArgumentError, "unknown :data_type #{inspect(other)}"
      end

    example |> Matchers.like() |> with_generator("ProviderState", attrs)
  end

  @doc """
  A URL that starts with the address of the mock server.

  `example` is the URL the consumer test would use. `pattern` is a regular
  expression with one capture group, for the part of `example` that stays (the
  mock server puts its own address before it).

      iex> PactEx.Generators.mock_server_url("http://localhost:8080/orders/1", ".*(/orders/\\\\d+)$")
      %{
        "pact:matcher:type" => "type",
        "value" => "http://localhost:8080/orders/1",
        "pact:generator:type" => "MockServerURL",
        "example" => "http://localhost:8080/orders/1",
        "regex" => ".*(/orders/\\\\d+)$"
      }
  """
  @spec mock_server_url(String.t(), String.t()) :: t()
  def mock_server_url(example, pattern) when is_binary(example) and is_binary(pattern) do
    example
    |> Matchers.like()
    |> with_generator("MockServerURL", %{"example" => example, "regex" => pattern})
  end

  @doc """
  A random UUID.

  Options:

    * `:format`: `:lower_case_hyphenated` (default), `:upper_case_hyphenated`,
      `:simple` (no hyphens) or `:urn`.

  The matcher accepts any UUID in that format.

      iex> PactEx.Generators.uuid(format: :simple)["value"]
      "e2b490bd0a154e07a8f827d0e0e8bd1a"
  """
  @spec uuid(format: atom()) :: t()
  def uuid(opts \\ []) when is_list(opts) do
    format = opts |> Keyword.validate!(format: :lower_case_hyphenated) |> Keyword.fetch!(:format)

    case @uuid_formats do
      %{^format => {name, pattern}} ->
        @uuid_example
        |> uuid_example(format)
        |> Matchers.regex(pattern)
        |> with_generator("Uuid", %{"format" => name})

      _ ->
        raise ArgumentError,
              "unknown :format #{inspect(format)}, expected one of #{inspect(Map.keys(@uuid_formats))}"
    end
  end

  defp uuid_example(uuid, :simple), do: String.replace(uuid, "-", "")
  defp uuid_example(uuid, :upper_case_hyphenated), do: String.upcase(uuid)
  defp uuid_example(uuid, :urn), do: "urn:uuid:" <> uuid
  defp uuid_example(uuid, :lower_case_hyphenated), do: uuid

  @doc """
  A random integer from `min` to `max`. The example is `min`.

      iex> PactEx.Generators.random_int(1, 99)["pact:generator:type"]
      "RandomInt"
  """
  @spec random_int(integer(), integer()) :: t()
  def random_int(min, max) when is_integer(min) and is_integer(max) and min <= max do
    min
    |> Matchers.integer()
    |> with_generator("RandomInt", %{"min" => min, "max" => max})
  end

  @doc """
  A random decimal with `digits` digits (default `10`, at least `1`).

  The example is `1.5`, because a decimal matcher needs a float.
  """
  @spec random_decimal(pos_integer()) :: t()
  def random_decimal(digits \\ 10) when is_integer(digits) and digits > 0 do
    1.5 |> Matchers.decimal() |> with_generator("RandomDecimal", %{"digits" => digits})
  end

  @doc """
  A random hexadecimal string with `digits` characters (default `10`, at least `1`).
  """
  @spec random_hex(pos_integer()) :: t()
  def random_hex(digits \\ 10) when is_integer(digits) and digits > 0 do
    String.duplicate("a", digits)
    |> Matchers.regex("^[0-9a-fA-F]{#{digits}}$")
    |> with_generator("RandomHexadecimal", %{"digits" => digits})
  end

  @doc """
  A random string with `size` characters (default `10`, at least `1`). The matcher
  accepts any string.
  """
  @spec random_string(pos_integer()) :: t()
  def random_string(size \\ 10) when is_integer(size) and size > 0 do
    String.duplicate("a", size)
    |> Matchers.like()
    |> with_generator("RandomString", %{"size" => size})
  end

  @doc """
  A random boolean. The example is `true`.
  """
  @spec random_boolean() :: t()
  def random_boolean, do: true |> Matchers.boolean() |> with_generator("RandomBoolean")

  @doc """
  A random string that matches the regular expression `pattern`.

  `example` should match `pattern`. The matcher is `PactEx.Matchers.regex/2` with
  the same pattern.

      iex> PactEx.Generators.from_regex("AB-12", "[A-Z]{2}-\\\\d{2}")["regex"]
      "[A-Z]{2}-\\\\d{2}"
  """
  @spec from_regex(String.t(), String.t()) :: t()
  def from_regex(example, pattern) when is_binary(example) and is_binary(pattern) do
    example |> Matchers.regex(pattern) |> with_generator("Regex")
  end

  @doc """
  The current date, as a string in the Java `DateTimeFormatter` `format`.

  `example` follows `format`. See `current_datetime/3` for `:expression`.
  """
  @spec current_date(String.t(), String.t(), expression: String.t()) :: t()
  def current_date(example, format, opts \\ []), do: temporal("Date", example, format, opts)

  @doc """
  The current time, as a string in the Java `DateTimeFormatter` `format`.

  `example` follows `format`. See `current_datetime/3` for `:expression`.
  """
  @spec current_time(String.t(), String.t(), expression: String.t()) :: t()
  def current_time(example, format, opts \\ []), do: temporal("Time", example, format, opts)

  @doc """
  The current date and time, as a string in the Java `DateTimeFormatter` `format`.

  `example` follows `format`. Option `:expression` moves the value from now, as
  `"+ 1 day"` or `"yesterday"`, `"next week"`, `"last month"`, `"+ 2 hours"`.

      iex> PactEx.Generators.current_datetime("2026-10-22", "yyyy-MM-dd", expression: "+ 1 day")["expression"]
      "+ 1 day"
  """
  @spec current_datetime(String.t(), String.t(), expression: String.t()) :: t()
  def current_datetime(example, format, opts \\ []),
    do: temporal("DateTime", example, format, opts)

  defp temporal(type, example, format, opts)
       when is_binary(example) and is_binary(format) and is_list(opts) do
    expression = opts |> Keyword.validate!(expression: nil) |> Keyword.fetch!(:expression)

    attrs =
      case expression do
        nil -> %{}
        text when is_binary(text) -> %{"expression" => text}
        other -> raise ArgumentError, ":expression must be a string, got: #{inspect(other)}"
      end

    example |> Matchers.datetime(format) |> with_generator(type, attrs)
  end

  defp upcase(atom), do: atom |> Atom.to_string() |> String.upcase()
end
