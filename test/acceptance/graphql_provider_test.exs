defmodule PactEx.Acceptance.GraphQLProviderTest do
  use ExUnit.Case, async: false

  alias PactEx.Test.{GraphQLInteractions, GraphQLProvider}
  alias PactEx.Verifier

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    :ok = GraphQLInteractions.write_consumer_pact(dir)
    {:ok, provider} = GraphQLProvider.start()
    on_exit(fn -> GraphQLProvider.stop(provider) end)

    opts = [
      provider: GraphQLInteractions.provider(),
      provider_url: "http://127.0.0.1:#{provider.port}",
      dirs: [dir]
    ]

    %{opts: opts, provider: provider}
  end

  test "the Absinthe provider runs the contract's query", %{opts: opts, provider: provider} do
    assert :ok = Verifier.verify([state_handler: GraphQLProvider.state_handler(provider)] ++ opts)
  end

  # Without the hero, Absinthe answers `{"data": {"hero": null}}`, which breaks
  # the contract.
  test "without the provider state the verification fails", %{opts: opts} do
    assert {:error, %PactEx.VerificationError{} = error} = Verifier.verify(opts)
    assert Exception.message(error) =~ "a GraphQL query for hero 1"
  end
end
