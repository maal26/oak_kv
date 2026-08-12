# OakKv

A distributed key value store written in Elixir, with the Raft consensus
algorithm built from scratch.

This is a learning project. It is not a library, it will never be published as
a package, and there is nothing here to install. The whole point is to
understand every piece by writing it by hand.

## The idea

A key value store is easy while one machine holds the map. It gets hard when
three machines hold three copies of it and all of them have to agree on what
the map says, even while one of them is crashing and the network is dropping
messages. Raft is the algorithm that makes those three machines agree, and this
repo is an attempt to build that agreement instead of adding a dependency that
already solved it.

Three nodes talk over Erlang distribution, so there is no network code in here
at all. One of them is elected leader. Writes go to the leader, which copies
them to the other two, and a write only counts once a majority of the nodes has
it. When the leader dies, the survivors notice the silence and elect a new one
in under a second.

## Raft role transitions

A node is always in one of three roles. A **follower** is passive and only
answers whoever talks to it. A **candidate** is asking the cluster to vote for
it. A **leader** is the only node that accepts client writes and the only one
that sends heartbeats.

These are the only five transitions in the algorithm.

| # | From → To | Trigger |
|---|---|---|
| 1 | follower → candidate | election timeout fired, no word from the leader |
| 2 | candidate → leader | got votes from a majority |
| 3 | candidate → candidate | timed out without winning a split vote, so bump the term and run again |
| 4 | candidate → follower | got `AppendEntries` from a leader whose term is >= mine |
| 5 | leader → follower | saw a term greater than mine, so it is deposed |

Two transitions deliberately do not exist. There is no follower → leader, since
a leader is always elected as a candidate, and there is no leader → candidate,
since a deposed leader steps down to follower and waits for a timeout like
everybody else.

Only time promotes a node, by timeout or vote count, in transitions 1, 2 and 3.
Only somebody else's term demotes it, in transitions 4 and 5.

## The three rules

Every incoming message goes through a term gate before any logic specific to
that message runs.

```
their term > mine    catch up, become a follower, clear voted_for, keep going
their term < mine    answer "no" carrying my own term, and stop there
their term == mine   handle it with the rule for that message
```

**Rule 1, a greater term means I am out of date.** Adopt their term, step down
to follower even while believing myself to be the leader, and reset `voted_for`
to `nil`. That reset is the step everybody forgets, and skipping it is fatal,
because a new term is a new election, so the vote for it has not been cast yet.
Carrying `voted_for` across terms leaves the node unable to ever vote again, and
no future election reaches a majority. `voted_for` is per term, not for life.
The message is still processed afterwards, since rule 1 catches the node up and
does not discard anything.

**Rule 2, a smaller term means the sender is in the past.** Reject it, but
answer with my own term rather than staying silent. The sender then applies its
own rule 1, discovers it is behind and catches up. A "no" in Raft usually
carries the reason why, and that is what lets a node returning from a crash
rejoin within a single round of messages.

**Rule 3, at most one vote per term.** On a `RequestVote` in the current term,
grant the vote when `voted_for` is either `nil` or already that same candidate.
The second half is deliberate idempotence, because messages get duplicated and
Raft resends on its own, so a repeated `RequestVote` must not flip a vote
already granted into a refusal and cost the candidate the election. This rule is
what makes "at most one leader per term" hold, because two majorities out of
three nodes must share a node, and that node would have had to vote twice.

Idempotence on the voter's side is why the candidate counts votes in a
`MapSet`. Granting the same vote twice produces two positive answers from one
peer, and a list would count both and elect a leader on a single real vote.

Order matters, and the rules are not interchangeable. Rule 1 runs before rule
3, so a `RequestVote` carrying a greater term first clears `voted_for`, and only
then is the vote decided, which grants it. Evaluating in the opposite order
refuses a vote based on an election that already ended.
