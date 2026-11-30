defmodule PactEx.GraphQL do
  @moduledoc """
  Builder functions for GraphQL interactions.

  GraphQL needs no plugin: a GraphQL request is an HTTP `POST` whose JSON body
  holds `query`, `variables` and `operationName`. `with_request/3` builds that
  request on top of `PactEx.HTTP.with_request/4`, and the response is an
  ordinary `PactEx.HTTP.will_respond_with/3`:

      PactEx.HTTP.interaction("get hero")
      |> PactEx.HTTP.given("hero 1 exists")
      |> PactEx.GraphQL.with_request(
        "query Hero($id: ID!) { hero(id: $id) { id name } }",
        variables: %{"id" => "1"},
        operation_name: "Hero"
      )
      |> PactEx.HTTP.will_respond_with(200, body: %{"data" => %{"hero" => %{"id" => "1"}}})

  The query is matched with `query/1`, which ignores differences in
  whitespace, so the client can format the query in any way.
  """

  import PactEx.Matchers, only: [regex: 2]

  alias PactEx.HTTP
  alias PactEx.HTTP.Interaction

  @doc """
  Matches a GraphQL query, ignoring differences in formatting.

  `query` is the example, and the provider receives it as it is. The rule is a
  regular expression that matches the same GraphQL tokens in the same order,
  and nothing else: the pattern is anchored, so a longer query does not match.

  Between tokens, whitespace and commas are free, as in GraphQL. They are
  optional around punctuation (`hero(id: $id)` matches `hero( id : $id )`), and
  at least one is required between two names (`query Hero` does not match
  `queryHero`). Strings are matched as written.

  Raises `ArgumentError` if `query` is blank. Raises `FunctionClauseError` if
  it is not a string.

      iex> PactEx.GraphQL.query("{ hero }")
      %{
        "pact:matcher:type" => "regex",
        "value" => "{ hero }",
        "regex" => "^[\\\\s,]*\\\\{[\\\\s,]*hero[\\\\s,]*\\\\}[\\\\s,]*$"
      }
  """
  @spec query(String.t()) :: PactEx.Matchers.t()
  def query(query) when is_binary(query) do
    case tokens(query) do
      [] ->
        raise ArgumentError, "a GraphQL query cannot be blank, got: #{inspect(query)}"

      [first | rest] = tokens ->
        pattern =
          Enum.join([
            escape(first) | Enum.zip_with(tokens, rest, &(separator(&1, &2) <> escape(&2)))
          ])

        regex(query, "^[\\s,]*" <> pattern <> "[\\s,]*$")
    end
  end

  # GraphQL lexical tokens: strings, the spread `...`, punctuators, and runs of
  # anything else (names, numbers). Whitespace and commas are dropped.
  # shortcut: block strings (`"""`) and `#` comments are not recognised; add
  # them if a real query needs them.
  defp tokens(query) do
    ~r/"(?:[^"\\]|\\.)*"|\.\.\.|[!$&():=@\[\]{}|]|[^\s,!$&():=@\[\]{}|"]+/
    |> Regex.scan(query)
    |> List.flatten()
  end

  # Two names need something between them, or they would read as one name.
  defp separator(left, right) do
    if String.match?(left, ~r/\w$/) and String.match?(right, ~r/^\w/),
      do: "[\\s,]+",
      else: "[\\s,]*"
  end

  # The pattern is compiled by Rust's `regex` crate, so this escapes only its
  # meta characters. `Regex.escape/1` also escapes spaces and `#`.
  defp escape(token), do: Regex.replace(~r/[\\.+*?()|\[\]{}^$-]/, token, "\\\\\\0")

  @doc """
  Sets the expected GraphQL request: a `POST` with a JSON body.

  The body has `"query"` (matched with `query/1`), plus `"variables"` and
  `"operationName"` when given. Calling it again replaces the previous request.

  ## Options

    * `:path` - request path, a string or a matcher. Defaults to `"/graphql"`.
    * `:variables` - map of query variables. Values can be matchers. Defaults
      to `nil`, which leaves `"variables"` out of the body.
    * `:operation_name` - the operation to run. Defaults to `nil`, which
      leaves `"operationName"` out of the body.
    * `:headers` - request headers, as for `PactEx.HTTP.with_request/4`.
      Defaults to `%{}`.

  Raises `ArgumentError` on unknown options, a blank query, `:variables` that
  is not a map or `:operation_name` that is not a string.

      iex> interaction =
      ...>   PactEx.HTTP.interaction("get hero")
      ...>   |> PactEx.GraphQL.with_request("{ hero }", operation_name: nil)
      iex> {interaction.request.method, interaction.request.path}
      {"POST", "/graphql"}
      iex> Map.keys(interaction.request.body)
      ["query"]
  """
  @spec with_request(Interaction.t(), String.t(), keyword()) :: Interaction.t()
  def with_request(%Interaction{} = interaction, query, opts \\ []) when is_binary(query) do
    opts =
      Keyword.validate!(opts, path: "/graphql", variables: nil, operation_name: nil, headers: %{})

    body =
      %{"query" => query(query)}
      |> put_optional("variables", variables!(opts[:variables]))
      |> put_optional("operationName", operation_name!(opts[:operation_name]))

    HTTP.with_request(interaction, :post, opts[:path],
      headers: opts[:headers],
      body: body,
      content_type: "application/json"
    )
  end

  defp put_optional(body, _key, nil), do: body
  defp put_optional(body, key, value), do: Map.put(body, key, value)

  defp variables!(variables) when is_map(variables) or is_nil(variables), do: variables

  defp variables!(other),
    do: raise(ArgumentError, "expected :variables to be a map, got: #{inspect(other)}")

  defp operation_name!(name) when is_binary(name) or is_nil(name), do: name

  defp operation_name!(other),
    do: raise(ArgumentError, "expected :operation_name to be a string, got: #{inspect(other)}")
end
