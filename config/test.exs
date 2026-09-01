import Config

# Tests drive the flusher explicitly with `ElxrBB.Counters.flush/0` so that
# assertions never race a timer.
config :elxrbb, ElxrBB.Counters, interval: :infinity

config :logger, level: :warning
