defmodule PactEx.Test.GraphQLInteractions do
  @moduledoc """
  The consumer interaction of a GraphQL hero service, shared by the GraphQL
  consumer and provider acceptance tests. Test support only.
  """

  import PactEx.Matchers

  alias PactEx.{Consumer, GraphQL, HTTP}

  @consumer "hero_web"
  @provider "hero_graphql"

  # The contract writes the query on one line. `reformatted_query/0` is the same
  # query as a client could format it.
  @query "query Hero($id: ID!) { hero(id: $id) { id name } }"

  @doc "The consumer name of the pact."
  @spec consumer() :: String.t()
  def consumer, do: @consumer

  @doc "The provider name of the pact."
  @spec provider() :: String.t()
  def provider, do: @provider

  @doc "The query of the contract."
  @spec query() :: String.t()
  def query, do: @query

  @doc "The query of the contract, with other line breaks and indentation."
  @spec reformatted_query() :: String.t()
  def reformatted_query do
    """
    query Hero( $id : ID! ) {
      hero(id: $id) {
        id
        name
      }
    }
    """
  end

  @doc "The hero that the provider state creates."
  @spec luke() :: map()
  def luke, do: %{"id" => "1", "name" => "Luke"}

  @doc "The hero interaction."
  @spec hero() :: PactEx.HTTP.Interaction.t()
  def hero do
    HTTP.interaction("a GraphQL query for hero 1")
    |> HTTP.given("a hero with id 1 exists", luke())
    |> GraphQL.with_request(@query, variables: %{"id" => like("1")}, operation_name: "Hero")
    |> HTTP.will_respond_with(200,
      headers: %{"Content-Type" => "application/json"},
      body: %{"data" => %{"hero" => %{"id" => like("1"), "name" => like("Luke")}}}
    )
  end

  @doc """
  Sends `query` with `id` to the GraphQL endpoint at `base_url`. Returns the
  status and the decoded body.
  """
  @spec post(String.t(), String.t(), String.t()) :: {pos_integer(), term()}
  def post(base_url, query, id) do
    %{status: status, body: body} =
      Req.post!(base_url <> "/graphql",
        json: %{"query" => query, "variables" => %{"id" => id}, "operationName" => "Hero"},
        retry: false
      )

    {status, body}
  end

  @doc """
  Writes the consumer pact into `dir`. The client sends the reformatted query.
  """
  @spec write_consumer_pact(Path.t()) :: :ok
  def write_consumer_pact(dir) do
    pact = PactEx.new(@consumer, @provider, pact_dir: dir)

    Consumer.run!(pact, [hero()], fn mock -> post(mock.url, reformatted_query(), "1") end)
  end
end
