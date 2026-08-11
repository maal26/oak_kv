# OakKv

**TODO: Add description**

## Installation

If [available in Hex](https://hex.pm/docs/publish), the package can be installed
by adding `oak_kv` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:oak_kv, "~> 0.1.0"}
  ]
end
```

Documentation can be generated with [ExDoc](https://github.com/elixir-lang/ex_doc)
and published on [HexDocs](https://hexdocs.pm). Once published, the docs can
be found at <https://hexdocs.pm/oak_kv>.

## Raft role transitions

A node is always in one of three roles. A **follower** is passive and only
answers whoever talks to it. A **candidate** is asking the cluster to vote for
it. A **leader** is the only node that accepts client writes and the only one
that sends heartbeats.

These are the only five transitions in the algorithm:

| # | From → To | Trigger |
|---|---|---|
| 1 | follower → candidate | election timeout fired: no word from the leader |
| 2 | candidate → leader | got votes from a majority |
| 3 | candidate → candidate | timed out without winning (split vote): bump the term, run again |
| 4 | candidate → follower | got `AppendEntries` from a leader whose term is >= mine |
| 5 | leader → follower | saw a term greater than mine: deposed |

Two transitions deliberately do not exist: follower → leader (there is no
shortcut, a leader is always elected as a candidate) and leader → candidate (a
deposed leader steps down to follower and waits for a timeout like everybody
else).

Only time promotes a node — timeout or vote count, transitions 1, 2 and 3.
Only somebody else's term demotes it — transitions 4 and 5.

