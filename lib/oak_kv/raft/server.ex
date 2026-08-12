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
  alias OakKv.Raft.RPC.{AppendEntries, RequestVote, RequestVoteResult}

  # Slowed down on purpose so an election can be read by hand in the shell.
  # Raft wants 150..300, and these go back before the three nodes run for real.
  @election_timeout_min 3000
  @election_timeout_max 5000

  # @election_timeout_min 150
  # @election_timeout_max 300

  # Slowed down along with the election timeout above. Raft wants ~50.
  @heartbeat_interval 1000

  # @heartbeat_interval 50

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

  def follower(:info, {:rpc, from, message}, data), do: handle_rpc(from, message, data)

  def follower(:state_timeout, :election, data), do: campaign(data)

  def candidate(:info, {:rpc, from, %RequestVoteResult{} = result}, data),
    do: count_vote(from, result, data)

  def candidate(:info, {:rpc, from, message}, data), do: handle_rpc(from, message, data)

  def candidate(:state_timeout, :election, data), do: campaign(data)

  def leader(:internal, :heartbeat, data), do: send_heartbeat(data)

  def leader(:state_timeout, :heartbeat, data), do: send_heartbeat(data)

  def leader(:info, {:rpc, from, message}, data), do: handle_rpc(from, message, data)

  ## Internals

  defp campaign(data) do
    {data, request} = Rules.start_election(data, Node.self())

    Logger.info("starting election on term #{data.current_term}")

    Enum.each(data.peers, fn peer ->
      transport().send_rpc(Node.self(), peer, request)
    end)

    {:next_state, :candidate, data, [election_timeout_action()]}
  end

  defp count_vote(from, result, data) do
    {data, outcome} = Rules.maybe_update_term(data, result.term)

    if outcome == :stepped_down do
      Logger.info("a voter is on a newer term, giving up this election")

      {:next_state, :follower, data, [election_timeout_action()]}
    else
      {data, vote_outcome} = Rules.handle_request_vote_result(data, from, result)

      Logger.info(
        "vote from #{from} granted=#{result.vote_granted}, #{vote_outcome} with " <>
          "#{MapSet.size(data.votes)} of #{length(data.peers) + 1}"
      )

      case vote_outcome do
        :elected ->
          Logger.info("elected leader of term #{data.current_term}")

          {:next_state, :leader, %State{data | leader_id: Node.self()},
           [{:next_event, :internal, :heartbeat}]}

        _ ->
          {:keep_state, data}
      end
    end
  end

  defp send_heartbeat(data) do
    heartbeat = %AppendEntries{
      term: data.current_term,
      leader_id: Node.self(),
      prev_log_index: 0,
      prev_log_term: 0,
      leader_commit: data.commit_index,
      entries: []
    }

    Logger.info("heartbeat on term #{data.current_term} to #{inspect(data.peers)}")

    Enum.each(data.peers, fn peer ->
      transport().send_rpc(Node.self(), peer, heartbeat)
    end)

    {:keep_state_and_data, [heartbeat_action()]}
  end

  # The Logger calls in here are scaffolding for watching an election by hand.
  # Drop them once the three nodes elect a leader on their own.
  defp handle_rpc(from, %RequestVote{} = request, data) do
    Logger.info("RequestVote from #{from} on term #{request.term}, mine is #{data.current_term}")

    {data, outcome} = Rules.maybe_update_term(data, request.term)
    {data, result} = Rules.handle_request_vote(data, request)

    Logger.info(
      "term gate says #{outcome}, answering vote_granted=#{result.vote_granted} on term " <>
        "#{result.term}, voted_for is now #{inspect(data.voted_for)}"
    )

    transport().send_rpc(Node.self(), from, result)

    cond do
      outcome == :stepped_down ->
        Logger.info("stepping down to follower and arming a fresh clock")
        {:next_state, :follower, data, [election_timeout_action()]}

      result.vote_granted ->
        Logger.info("granted the vote, resetting my election clock")
        {:keep_state, data, [election_timeout_action()]}

      true ->
        Logger.info("refused the vote, my clock keeps running")
        {:keep_state, data}
    end
  end

  defp election_timeout_action do
    {:state_timeout, Enum.random(@election_timeout_min..@election_timeout_max), :election}
  end

  defp heartbeat_action() do
    {:state_timeout, @heartbeat_interval, :heartbeat}
  end

  defp transport() do
    Application.get_env(:oak_kv, :transport, OakKv.Transport.Beam)
  end
end
