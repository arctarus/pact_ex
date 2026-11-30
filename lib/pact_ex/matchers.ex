defmodule PactEx.Matchers do
  @moduledoc """
  Pact matchers.

  Each function returns a map in the pact_ffi "integration JSON" format. Put
  the map where you would put a plain value, in a body, header, query value or
  path. The mock server matches by rule instead of by equality, and the
  example value is what it returns to the consumer.

      import PactEx.Matchers

      %{
        "id" => integer(1),
        "name" => like("Ada"),
        "email" => regex("ada@example.com", ".+@.+"),
        "tags" => each_like(like("admin"), min: 1)
      }

  Matchers nest, and the results are plain maps that encode to JSON. For values
  that change on each call, see `PactEx.Generators`.

  `array_contains/1`, `not_empty/1` and `semver/1` are V4 rules. pact_ffi writes
  them into a V2 or V3 pact file as well, and a reader that only knows that
  version may ignore or reject them. Use a V4 pact with them.
  """

  @type t :: %{required(String.t()) => term()}

  @doc """
  Matches any value of the same type as `value`.

      iex> PactEx.Matchers.like(1)
      %{"pact:matcher:type" => "type", "value" => 1}
  """
  @spec like(term()) :: t()
  def like(value), do: %{"pact:matcher:type" => "type", "value" => value}

  @doc """
  Matches a list in which every element looks like `value`.

  `value` is the example element. The list needs at least `:min` elements
  (default `1`) and, with `:max`, at most `:max`. The example list repeats
  `value` `:min` times, because the mock server does not pad it and would
  reject a shorter example.

  Raises `ArgumentError` if `:min` or `:max` is not a positive integer, if
  `:max` is below `:min`, or if `opts` has any other key. Raises
  `FunctionClauseError` if `opts` is not a list.

      iex> PactEx.Matchers.each_like("x", min: 2)
      %{"pact:matcher:type" => "type", "value" => ["x", "x"], "min" => 2}

      iex> PactEx.Matchers.each_like("x", min: 1, max: 3)
      %{"pact:matcher:type" => "type", "value" => ["x"], "min" => 1, "max" => 3}
  """
  @spec each_like(term(), min: pos_integer(), max: pos_integer()) :: t()
  def each_like(value, opts \\ [min: 1]) when is_list(opts) do
    opts = Keyword.validate!(opts, min: 1, max: nil)
    min = Keyword.fetch!(opts, :min)
    max = Keyword.fetch!(opts, :max)

    check_positive!(:min, min)
    if max != nil, do: check_max!(min, max)

    rule = %{"pact:matcher:type" => "type", "value" => List.duplicate(value, min), "min" => min}
    if max == nil, do: rule, else: Map.put(rule, "max", max)
  end

  defp check_positive!(key, value) do
    if not (is_integer(value) and value > 0) do
      raise ArgumentError, "expected :#{key} to be a positive integer, got: #{inspect(value)}"
    end
  end

  defp check_max!(min, max) do
    check_positive!(:max, max)

    if max < min do
      raise ArgumentError, "expected :max to be at least :min (#{min}), got: #{max}"
    end
  end

  @doc """
  Matches a value against the regular expression `pattern`. The value is
  usually a string.

  `value` is the example value. It should match `pattern`.

  `value` is typed `term()` and not guarded, because a regex rule also applies
  to values that are not strings. In a JSON body, `pact_matching` matches the
  pattern against the string form of a number, a boolean or `null` (the text it
  has in JSON: `42`, `1.5`, `true`, `null`), so `regex(42, "\\d+")` is valid.
  For a list or a map example, the pattern applies to each scalar inside it,
  not to the JSON text of the whole list or map. Path and query values are
  matched as strings.

      iex> PactEx.Matchers.regex("male", "(male|female)")
      %{"pact:matcher:type" => "regex", "value" => "male", "regex" => "(male|female)"}
  """
  @spec regex(term(), String.t()) :: t()
  def regex(value, pattern) when is_binary(pattern) do
    %{"pact:matcher:type" => "regex", "value" => value, "regex" => pattern}
  end

  @doc """
  Matches a map whose keys all match the regular expression `pattern`.

  `value` is the example map. Raises `FunctionClauseError` if it is not a map.

      iex> PactEx.Matchers.each_key(%{"happy" => true}, "(happy|ferocious)")
      %{
        "pact:matcher:type" => "eachKey",
        "value" => %{"happy" => true},
        "rules" => [%{"pact:matcher:type" => "regex", "regex" => "(happy|ferocious)"}]
      }
  """
  @spec each_key(map(), String.t()) :: t()
  def each_key(value, pattern) when is_map(value) and is_binary(pattern) do
    %{
      "pact:matcher:type" => "eachKey",
      "value" => value,
      "rules" => [%{"pact:matcher:type" => "regex", "regex" => pattern}]
    }
  end

  @doc """
  Matches any integer. `value` is the example.

      iex> PactEx.Matchers.integer(1)
      %{"pact:matcher:type" => "integer", "value" => 1}
  """
  @spec integer(integer()) :: t()
  def integer(value) when is_integer(value) do
    %{"pact:matcher:type" => "integer", "value" => value}
  end

  @doc """
  Matches any decimal number. `value` is the example and must be a float.

  Integers are rejected: pact_matching checks decimals with a float test, and
  an integer such as `2` encodes as `2`, which fails its own rule. Use
  `2.0`.

      iex> PactEx.Matchers.decimal(1.5)
      %{"pact:matcher:type" => "decimal", "value" => 1.5}
  """
  @spec decimal(float()) :: t()
  def decimal(value) when is_float(value) do
    %{"pact:matcher:type" => "decimal", "value" => value}
  end

  @doc """
  Matches any boolean. `value` is the example.

      iex> PactEx.Matchers.boolean(true)
      %{"pact:matcher:type" => "boolean", "value" => true}
  """
  @spec boolean(boolean()) :: t()
  def boolean(value) when is_boolean(value) do
    %{"pact:matcher:type" => "boolean", "value" => value}
  end

  @doc """
  Matches a date or time string in the given Java `DateTimeFormatter` `format`.

  `value` is the example string. It should follow `format`.

      iex> PactEx.Matchers.datetime("2026-10-22", "yyyy-MM-dd")
      %{"pact:matcher:type" => "datetime", "value" => "2026-10-22", "format" => "yyyy-MM-dd"}
  """
  @spec datetime(String.t(), String.t()) :: t()
  def datetime(value, format) when is_binary(value) and is_binary(format) do
    %{"pact:matcher:type" => "datetime", "value" => value, "format" => format}
  end

  @doc """
  Matches any string that contains `substring`. `substring` is also the example.

      iex> PactEx.Matchers.include("ell")
      %{"pact:matcher:type" => "include", "value" => "ell"}
  """
  @spec include(String.t()) :: t()
  def include(substring) when is_binary(substring) do
    %{"pact:matcher:type" => "include", "value" => substring}
  end

  @doc """
  Matches any number, integer or decimal. `value` is the example.

      iex> PactEx.Matchers.number(1.5)
      %{"pact:matcher:type" => "number", "value" => 1.5}
  """
  @spec number(number()) :: t()
  def number(value) when is_number(value) do
    %{"pact:matcher:type" => "number", "value" => value}
  end

  @doc """
  Matches only a value equal to `value`.

  Use it inside `like/1` or `each_like/2` to fix one field while the rest only
  needs the right type.

      iex> PactEx.Matchers.equality("active")
      %{"pact:matcher:type" => "equality", "value" => "active"}
  """
  @spec equality(term()) :: t()
  def equality(value), do: %{"pact:matcher:type" => "equality", "value" => value}

  @doc """
  Matches `null`.

      iex> PactEx.Matchers.null()
      %{"pact:matcher:type" => "null", "value" => nil}
  """
  @spec null() :: t()
  def null, do: %{"pact:matcher:type" => "null", "value" => nil}

  @doc """
  Matches a date string in the given Java `DateTimeFormatter` `format`.

  `value` is the example string. It should follow `format`.

      iex> PactEx.Matchers.date("2026-10-22", "yyyy-MM-dd")
      %{"pact:matcher:type" => "date", "value" => "2026-10-22", "format" => "yyyy-MM-dd"}
  """
  @spec date(String.t(), String.t()) :: t()
  def date(value, format) when is_binary(value) and is_binary(format) do
    %{"pact:matcher:type" => "date", "value" => value, "format" => format}
  end

  @doc """
  Matches a time string in the given Java `DateTimeFormatter` `format`.

  `value` is the example string. It should follow `format`.

      iex> PactEx.Matchers.time("10:30:00", "HH:mm:ss")
      %{"pact:matcher:type" => "time", "value" => "10:30:00", "format" => "HH:mm:ss"}
  """
  @spec time(String.t(), String.t()) :: t()
  def time(value, format) when is_binary(value) and is_binary(format) do
    %{"pact:matcher:type" => "time", "value" => value, "format" => format}
  end

  @doc """
  Matches a map with any keys.

  The example map is returned to the consumer. Its keys do not matter, but
  each value of the real map must be equal to the example value. For values
  that only need a type or a pattern, use `each_value/2`.

  `value` is the example map. Raises `FunctionClauseError` if it is not a map.

      iex> PactEx.Matchers.values(%{"a" => 1})
      %{"pact:matcher:type" => "values", "value" => %{"a" => 1}}
  """
  @spec values(map()) :: t()
  def values(value) when is_map(value) do
    %{"pact:matcher:type" => "values", "value" => value}
  end

  @doc """
  Matches a map in which every value matches `rules`. The keys can be anything.

  `value` is the example map. `rules` is one matcher or a non-empty list of
  them (all apply to each value). Only the rule of each matcher counts, its
  example does not, except for `include/1`, whose substring is the rule.

  Raises `FunctionClauseError` if `value` is not a map, and `ArgumentError` if
  `rules` is not a matcher or a non-empty list of matchers.

      iex> PactEx.Matchers.each_value(%{"a" => 1}, PactEx.Matchers.integer(1))
      %{
        "pact:matcher:type" => "eachValue",
        "value" => %{"a" => 1},
        "rules" => [%{"pact:matcher:type" => "integer", "value" => 1}]
      }
  """
  @spec each_value(map(), t() | [t(), ...]) :: t()
  def each_value(value, rules) when is_map(value) do
    rules = List.wrap(rules)

    if rules == [] or not Enum.all?(rules, &matcher?/1) do
      raise ArgumentError,
            "expected rules to be a matcher or a non-empty list of matchers, got: #{inspect(rules)}"
    end

    %{"pact:matcher:type" => "eachValue", "value" => value, "rules" => rules}
  end

  defp matcher?(%{"pact:matcher:type" => type}) when is_binary(type), do: true
  defp matcher?(_other), do: false

  @doc """
  Matches a list that contains, in any position, one element for each of the
  `variants`. The list can have other elements too. Needs a V4 pact.

  A variant is a plain value, which must be equal, or a value with matchers
  inside. The example list is the variants in order. Raises
  `FunctionClauseError` if `variants` is not a non-empty list.

      iex> PactEx.Matchers.array_contains([%{"id" => PactEx.Matchers.integer(1)}, "b"])
      %{
        "pact:matcher:type" => "arrayContains",
        "variants" => [%{"id" => %{"pact:matcher:type" => "integer", "value" => 1}}, "b"]
      }
  """
  @spec array_contains([term(), ...]) :: t()
  def array_contains([_ | _] = variants) do
    %{"pact:matcher:type" => "arrayContains", "variants" => variants}
  end

  @doc """
  Matches any value that is not empty: not `null`, `""`, `[]` or `{}`. Needs
  a V4 pact.

  `value` is the example. Raises `ArgumentError` if the example is empty.

      iex> PactEx.Matchers.not_empty("Ada")
      %{"pact:matcher:type" => "notEmpty", "value" => "Ada"}
  """
  @spec not_empty(term()) :: t()
  def not_empty(value) when value in [nil, "", []] do
    raise ArgumentError, "the example of not_empty/1 must not be empty, got: #{inspect(value)}"
  end

  def not_empty(value) when is_map(value) and map_size(value) == 0 do
    raise ArgumentError, "the example of not_empty/1 must not be empty, got: %{}"
  end

  def not_empty(value), do: %{"pact:matcher:type" => "notEmpty", "value" => value}

  @doc """
  Matches a semantic version string, such as `"1.2.3"` or `"2.0.0-rc.1"`.
  Needs a V4 pact.

  `value` is the example. Raises `ArgumentError` if it is not a valid semantic
  version.

      iex> PactEx.Matchers.semver("1.2.3")
      %{"pact:matcher:type" => "semver", "value" => "1.2.3"}
  """
  @spec semver(String.t()) :: t()
  def semver(value) when is_binary(value) do
    if match?({:ok, _version}, Version.parse(value)) do
      %{"pact:matcher:type" => "semver", "value" => value}
    else
      raise ArgumentError, "expected a semantic version, got: #{inspect(value)}"
    end
  end
end
