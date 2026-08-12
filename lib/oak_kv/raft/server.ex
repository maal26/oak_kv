defmodule OakKv.Raft.Server do
  @moduledoc """
  A Raft node as a `:gen_statem`.

  The role is the machine's own state, one function per role. Everything else
  lives in the `OakKv.Raft.State` struct, which travels unchanged when the role
  changes.
  """

  @behaviour :gen_statem

  require Logger

  alias OakKv.Raft.{Rules, State}

  @election_timeout_min 150
  @election_timeout_max 300

  ## Starting a node

  def start_link(opts) do
    peers = Keyword.get(opts, :peers, [])

    :gen_statem.start_link({:local, __MODULE__}, __MODULE__, peers, [])
  end

  ## gen_statem callbacks

  @impl true
  def callback_mode() do
    :state_functions
  end

  @impl true
  def init(peers) do
    data = %State{peers: peers}

    {:ok, :follower, data, [election_timeout_action()]}
  end

  ## One function per role

  def follower(:state_timeout, :election, data), do: campaign(data)

  def candidate(:state_timeout, :election, data), do: campaign(data)

  ## Internals

  defp campaign(data) do
    {data, request} = Rules.start_election(data, Node.self())

    Logger.info("starting election on term #{data.current_term}")

    Enum.each(data.peers, fn peer ->
      transport().send_rpc(Node.self(), peer, request)
    end)

    {:next_state, :candidate, data, [election_timeout_action()]}
  end

  defp election_timeout_action do
    {:state_timeout, Enum.random(@election_timeout_min..@election_timeout_max), :election}
  end

  defp transport() do
    Application.get_env(:oak_kv, :transport, OakKv.Transport.Beam)
  end
end
