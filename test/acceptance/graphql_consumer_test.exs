defmodule PactEx.Acceptance.GraphQLConsumerTest do
  use ExUnit.Case, async: true

  alias PactEx.{Consumer, GraphQL}
  alias PactEx.Test.GraphQLInteractions

  @moduletag :tmp_dir

  @pact_name {GraphQLInteractions.consumer(), GraphQLInteractions.provider()}

  defp pact(dir) do
    PactEx.new(GraphQLInteractions.consumer(), GraphQLInteractions.provider(), pact_dir: dir)
  end

  test "a reformatted query matches the contract", %{tmp_dir: dir} do
    assert :ok =
             Consumer.run(pact(dir), [GraphQLInteractions.hero()], fn mock ->
               assert {200, %{"data" => %{"hero" => hero}}} =
                        GraphQLInteractions.post(
                          mock.url,
                          GraphQLInteractions.reformatted_query(),
                          "1"
                        )

               assert hero == GraphQLInteractions.luke()
             end)

    [interaction] = PactFile.read!(dir, @pact_name)["interactions"]

    assert interaction["request"]["method"] == "POST"
    assert interaction["request"]["path"] == "/graphql"
    # A real GraphQL app parses the body only with this header (Plug.Parsers).
    assert interaction["request"]["headers"] == %{"Content-Type" => ["application/json"]}
    assert interaction["request"]["body"]["content"]["query"] == GraphQLInteractions.query()

    assert %{"matchers" => [%{"match" => "regex", "regex" => regex}]} =
             interaction["request"]["matchingRules"]["body"]["$.query"]

    assert regex == GraphQL.query(GraphQLInteractions.query())["regex"]
  end

  # The unit tests compile the pattern with PCRE. This runs every escaped
  # character through Rust's `regex`, which pact_matching uses.
  test "a query with every kind of token matches when reformatted", %{tmp_dir: dir} do
    contract = """
    query Q($ids: [ID!] = ["1"], $flag: Boolean = true, $ratio: Float = -1.5) {
      heroes(ids: $ids) @include(if: $flag) { ...HeroFields tag(name: "a.b-c+d?|e") }
    }
    fragment HeroFields on Hero { id }
    """

    sent =
      ~S'query Q( $ids:[ID!]=["1"] $flag:Boolean=true, $ratio:Float=-1.5 ){heroes(ids:$ids)' <>
        ~S'@include(if:$flag){...HeroFields,tag(name:"a.b-c+d?|e")}} fragment HeroFields on Hero{id}'

    interaction =
      PactEx.HTTP.interaction("a query with every kind of token")
      |> GraphQL.with_request(contract)
      |> PactEx.HTTP.will_respond_with(200, body: %{"data" => %{}})

    assert :ok =
             Consumer.run(pact(dir), [interaction], fn mock ->
               %{status: 200} =
                 Req.post!(mock.url <> "/graphql", json: %{"query" => sent}, retry: false)
             end)
  end

  test "another query does not match the contract", %{tmp_dir: dir} do
    other = "query Hero($id: ID!) { hero(id: $id) { id name friends { id } } }"

    assert {:error, %PactEx.MismatchError{}} =
             Consumer.run(pact(dir), [GraphQLInteractions.hero()], fn mock ->
               GraphQLInteractions.post(mock.url, other, "1")
             end)

    refute File.exists?(Path.join(dir, "hero_web-hero_graphql.json"))
  end
end
