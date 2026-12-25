# A few posts to look at. "mix setup" runs this after it creates the database.
alias ElxrBB.Board

if Board.list_forums() == [] do
  {:ok, ada} = Board.create_user(%{username: "ada"})
  {:ok, bob} = Board.create_user(%{username: "bob"})

  {:ok, forum} =
    Board.create_forum(%{
      name: "Elixir & OTP",
      description: "Processes, messages and supervisors."
    })

  {:ok, _forum} = Board.create_forum(%{name: "Off topic", description: "Everything else."})

  {:ok, topic} =
    Board.create_topic(forum.id, ada.id, %{title: "Tabs or spaces?", body: "What do you use?"})

  {:ok, post} = Board.create_post(topic.id, bob.id, %{body: "Tabs."})

  {:ok, _post} =
    Board.create_post(topic.id, ada.id, %{body: "That is brave.", parent_id: post.id})
end
