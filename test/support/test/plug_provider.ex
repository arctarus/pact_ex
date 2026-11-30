defmodule PactEx.Test.PlugProvider do
  @moduledoc """
  Starts and stops a test provider: a Plug router on Bandit, with an Agent
  store that the router reads from `conn.private.store`. Shared by
  `PactEx.Test.AnimalProvider` and `PactEx.Test.GraphQLProvider`. Test support
  only.
  """

  @type t :: %{port: pos_integer(), store: pid(), server: pid()}

  @doc """
  Starts `router` on a free port of 127.0.0.1, with an empty store. The router
  gets `%{store: store}` as its options.
  """
  @spec start(module()) :: {:ok, t()} | {:error, term()}
  def start(router) do
    with {:ok, store} <- Agent.start_link(fn -> %{} end),
         {:ok, server} <-
           Bandit.start_link(
             plug: {router, %{store: store}},
             ip: {127, 0, 0, 1},
             port: 0,
             startup_log: false
           ),
         {:ok, {_ip, port}} <- ThousandIsland.listener_info(server) do
      {:ok, %{port: port, store: store, server: server}}
    else
      :error -> {:error, :no_listener}
      {:error, _reason} = error -> error
    end
  end

  @doc "Stops the provider. It is fine if it already stopped with its test."
  @spec stop(t()) :: :ok
  def stop(%{server: server, store: store}) do
    for pid <- [server, store] do
      try do
        GenServer.stop(pid)
      catch
        :exit, _already_stopped -> :ok
      end
    end

    :ok
  end
end
