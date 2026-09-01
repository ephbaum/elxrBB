import Config

config :elxrbb, store: ElxrBB.Board.Store.ETS

config :elxrbb, ElxrBB.Counters, interval: :timer.seconds(10)

import_config "#{config_env()}.exs"
