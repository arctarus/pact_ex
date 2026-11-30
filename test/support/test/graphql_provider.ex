defmodule PactEx.Test.GraphQLProvider do
  @moduledoc """
  A GraphQL provider for the hero pact, for the verifier tests. An Absinthe
  schema serves `POST /graphql` from an in-memory store that provider states
  fill, so verification runs the contract's query on a real GraphQL server.
  Test support only.
  """

  alias PactEx.Test.PlugProvider

  @type t :: PlugProvider.t()

  defmodule Schema do
    @moduledoc false
    use Absinthe.Schema

    object :hero do
      field(:id, non_null(:id))
      field(:name, non_null(:string))
    end

    query do
      field :hero, :hero do
        arg(:id, non_null(:id))

        resolve(fn %{id: id}, %{context: %{store: store}} ->
          {:ok, Agent.get(store, &Map.get(&1, id))}
        end)
      end
    end
  end

  defmodule Router do
    @moduledoc false
    use Plug.Router

    plug(:match)
    plug(:dispatch)

    @impl Plug
    def init(opts), do: opts

    @impl Plug
    def call(conn, %{store: store} = opts),
      do: super(Plug.Conn.put_private(conn, :store, store), opts)

    post "/graphql" do
      {:ok, body, conn} = Plug.Conn.read_body(conn)
      request = JSON.decode!(body)

      {:ok, result} =
        Absinthe.run(request["query"], Schema,
          variables: request["variables"] || %{},
          operation_name: request["operationName"],
          context: %{store: conn.private.store}
        )

      conn
      |> Plug.Conn.put_resp_content_type("application/json", nil)
      |> Plug.Conn.send_resp(200, JSON.encode!(result))
    end

    match _ do
      Plug.Conn.send_resp(conn, 404, "")
    end
  end

  @doc "Starts the provider on a free port of 127.0.0.1, with an empty store."
  @spec start() :: {:ok, t()} | {:error, term()}
  def start, do: PlugProvider.start(Router)

  @doc "Stops the provider. It is fine if it already stopped with its test."
  @spec stop(t()) :: :ok
  defdelegate stop(provider), to: PlugProvider

  @doc """
  The state handler for the hero pact. It puts the hero of the state params in
  the store, and does nothing for any other state or action.
  """
  @spec state_handler(t()) :: (String.t(), map(), :setup | :teardown -> :ok)
  def state_handler(%{store: store}) do
    fn
      "a hero with id 1 exists", %{"id" => id, "name" => name}, :setup ->
        Agent.update(store, &Map.put(&1, id, %{id: id, name: name}))

      _state, _params, _action ->
        :ok
    end
  end
end
