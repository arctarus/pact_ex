defmodule PactEx.Acceptance.GeneratorsProviderTest do
  # The consumer writes `/users/42`. The provider has no user 42: its state
  # handler creates user 1001 and returns the id. The verifier must ask for
  # `/users/1001` and the response id (a ProviderState generator too) must be 1001.
  use ExUnit.Case, async: false

  import PactEx.Generators
  import PactEx.Matchers, only: [like: 1]
  alias PactEx.{Consumer, HTTP, Verifier}
  alias PactEx.Test.PlugProvider

  @moduletag :tmp_dir

  defmodule Router do
    use Plug.Router

    plug(:match)
    plug(:dispatch, builder_opts())

    get "/users/:id" do
      store = opts.store

      case Agent.get(store, &Map.get(&1, id)) do
        nil ->
          send_resp(conn, 404, "")

        user ->
          conn |> put_resp_content_type("application/json") |> send_resp(200, JSON.encode!(user))
      end
    end

    get "/search" do
      conn = Plug.Conn.fetch_query_params(conn)
      user = Agent.get(opts.store, &Map.get(&1, conn.query_params["id"]))
      status = if user, do: 200, else: 404
      send_resp(conn, status, "")
    end

    match(_, do: send_resp(conn, 404, ""))
  end

  setup %{tmp_dir: dir} do
    interaction =
      HTTP.interaction("a user by id")
      |> HTTP.with_request(:get, from_provider_state("/users/${id}", "/users/42"))
      |> HTTP.given("a user exists")
      |> HTTP.will_respond_with(200,
        body: %{
          "id" => from_provider_state("${id}", 42, data_type: :integer),
          "name" => like("Ada")
        }
      )

    by_query =
      HTTP.interaction("a user by query")
      |> HTTP.with_request(:get, "/search", query: %{"id" => from_provider_state("${id}", "42")})
      |> HTTP.given("a user exists")
      |> HTTP.will_respond_with(200)

    pact = PactEx.new("generators-consumer", "generators-provider", pact_dir: dir)

    for {i, url} <- [{interaction, "/users/42"}, {by_query, "/search?id=42"}] do
      :ok = Consumer.run(pact, [i], fn mock -> Req.get!(mock.url <> url, retry: false) end)
    end

    {:ok, provider} = PlugProvider.start(Router)
    on_exit(fn -> PlugProvider.stop(provider) end)
    %{dir: dir, provider: provider}
  end

  defp opts(dir, provider, handler) do
    [
      provider: "generators-provider",
      provider_url: "http://127.0.0.1:#{provider.port}",
      dirs: [dir],
      state_handler: handler
    ]
  end

  defp creates_user(provider, returns) do
    fn "a user exists", _params, :setup ->
      Agent.update(provider.store, &Map.put(&1, "1001", %{"id" => 1001, "name" => "Ada"}))
      returns
    end
  end

  test "the verifier uses the value the state handler returns", %{dir: dir, provider: p} do
    assert :ok = Verifier.verify(opts(dir, p, creates_user(p, {:ok, %{"id" => 1001}})))
  end

  # No value for `${id}`: the verifier sends the example `/users/42`.
  test "without a value for the expression the verifier sends the example", %{
    dir: dir,
    provider: p
  } do
    assert {:error, %PactEx.VerificationError{} = error} =
             Verifier.verify(opts(dir, p, creates_user(p, :ok)))

    assert Exception.message(error) =~ "expected 200 but was 404"
  end
end
