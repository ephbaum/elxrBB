import Config

# This file is read when the application starts, not when it is compiled.
#
# Anyone who knows the address of the chat room can post there, so it is a secret
# and comes from the environment.
if config_env() != :test do
  config :elxrbb, ElxrBB.ChatRoom, url: System.get_env("CHAT_URL")
end
