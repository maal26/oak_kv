import Config

config :logger, :default_formatter,
  format: "$time [$level] $node | $message\n",
  metadata: []
