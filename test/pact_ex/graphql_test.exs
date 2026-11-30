defmodule PactEx.GraphQLTest do
  use ExUnit.Case, async: true

  alias PactEx.{GraphQL, HTTP}

  doctest PactEx.GraphQL

  # Hides the value from the compile-time type checker, which would
  # otherwise warn about the deliberately invalid calls below.
  defp bad(value), do: Function.identity(value)

  defp pattern(query), do: GraphQL.query(query)["regex"]

  describe "query/1" do
    test "escapes the meta characters and splits at punctuation" do
      assert pattern(~S|query Hero($id: ID!) { hero(id: $id, tag: "a.b c") { ...F } }|) ==
               ~S/^[\s,]*query[\s,]+Hero[\s,]*\([\s,]*\$[\s,]*id[\s,]*:[\s,]*ID[\s,]*![\s,]*\)/ <>
                 ~S/[\s,]*\{[\s,]*hero[\s,]*\([\s,]*id[\s,]*:[\s,]*\$[\s,]*id[\s,]+tag[\s,]*:/ <>
                 ~S/[\s,]*"a\.b c"[\s,]*\)[\s,]*\{[\s,]*\.\.\.[\s,]*F[\s,]*\}[\s,]*\}[\s,]*$/
    end

    test "ignores whitespace and commas between tokens" do
      regex = Regex.compile!(pattern("query Hero($id: ID!) { hero(id: $id) { id name } }"))

      for query <- [
            "query Hero( $id : ID! ) {\n  hero(id: $id) {\n    id\n    name\n  }\n}\n",
            "query Hero($id:ID!){hero(id:$id){id,name}}",
            "  query   Hero ( $id: ID ! ) { hero ( id: $id ) { id, name, } }  "
          ] do
        assert Regex.match?(regex, query), "expected a match for #{inspect(query)}"
      end
    end

    test "needs a separator between two names" do
      regex = Regex.compile!(pattern("{ hero { id name } }"))

      refute Regex.match?(regex, "{ hero { idname } }")
    end

    test "keeps strings as written" do
      regex = Regex.compile!(pattern(~S|{ hero(tag: "a b") }|))

      assert Regex.match?(regex, ~S|{hero(tag:"a b")}|)
      refute Regex.match?(regex, ~S|{ hero(tag: "a  b") }|)
    end

    test "keeps the query as given as the example" do
      assert GraphQL.query("{\n  hero\n}\n")["value"] == "{\n  hero\n}\n"
    end

    # pact_matching tests with `is_match`, so an unanchored pattern would accept
    # a longer query.
    test "anchors the pattern" do
      regex = Regex.compile!(pattern("{ hero }"))

      assert Regex.match?(regex, "  {hero}\n")
      refute Regex.match?(regex, "{ hero } { villain }")
      refute Regex.match?(regex, "query { hero }")
    end

    test "rejects a blank query" do
      for query <- ["", "  \n\t", " , "] do
        assert_raise ArgumentError, ~r/cannot be blank/, fn -> GraphQL.query(query) end
      end
    end
  end

  describe "with_request/3" do
    setup do
      %{interaction: HTTP.interaction("get hero")}
    end

    test "builds a JSON POST with the query, variables and operation name", %{interaction: i} do
      request =
        GraphQL.with_request(i, "query Hero($id: ID!) { hero(id: $id) { id } }",
          variables: %{"id" => "1"},
          operation_name: "Hero",
          path: "/api/graphql",
          headers: [authorization: "Bearer x"]
        ).request

      assert request.method == "POST"
      assert request.path == "/api/graphql"
      assert request.content_type == "application/json"
      assert request.headers == %{"authorization" => "Bearer x"}

      assert request.body == %{
               "query" => GraphQL.query("query Hero($id: ID!) { hero(id: $id) { id } }"),
               "variables" => %{"id" => "1"},
               "operationName" => "Hero"
             }
    end

    test "leaves out the variables and operation name when not given", %{interaction: i} do
      assert Map.keys(GraphQL.with_request(i, "{ hero }").request.body) == ["query"]
    end

    test "validates its options", %{interaction: i} do
      assert_raise ArgumentError, ~r/:variables/, fn ->
        GraphQL.with_request(i, "{ hero }", variables: bad(id: 1))
      end

      assert_raise ArgumentError, ~r/:operation_name/, fn ->
        GraphQL.with_request(i, "{ hero }", operation_name: bad(:hero))
      end

      assert_raise ArgumentError, fn -> GraphQL.with_request(i, "{ hero }", bad(method: :get)) end
    end
  end
end
