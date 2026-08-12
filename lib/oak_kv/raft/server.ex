defmodule OakKv.Raft.Server do
  @moduledoc """
  A Raft node as a `:gen_statem`.

  The role is the machine's own state, one function per role. Everything else
  lives in the `OakKv.Raft.State` struct, which travels unchanged when the role
  changes.
  """

  @behaviour :gen_statem

  require Logger

  alias OakKv.Raft.State

  @election_timeout_min 150
  @election_timeout_max 300

  def start_link(opts) do
    peers = Keyword.get(opts, :peers, [])

    :gen_statem.start_link({:local, __MODULE__}, __MODULE__, peers, [])
  end

  @impl true
  def callback_mode() do
    :state_functions
  end

  @impl true
  def init(peers) do
    data = %State{peers: peers}

    {:ok, :follower, data, [election_timeout_action()]}
  end

  def follower(:state_timeout, :election, data) do
    Logger.info("election timeout fired on term #{data.current_term}")

    {:keep_state_and_data, [election_timeout_action()]}
  end

  defp election_timeout_action do
    {:state_timeout, Enum.random(@election_timeout_min..@election_timeout_max), :election}
  end
end
