defmodule ElxrBB.Accounts.SignInEmail do
  @moduledoc """
  Sends someone a link to sign in.

  The job holds only the address. It makes the link when it runs, so the token is
  never stored, and the link is fresh even if the email was delayed.
  """

  # An address gets one email a minute, however often somebody asks. After a few
  # minutes without success the person has given up, and so does the job.
  use Oban.Worker, queue: :email, max_attempts: 5, unique: [period: 60, keys: [:email]]
  use ElxrBBWeb, :verified_routes

  import Swoosh.Email

  alias ElxrBB.{Accounts, Mailer}

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"email" => email}}) do
    token = Accounts.create_link(email)

    new()
    |> to(email)
    |> from(Application.fetch_env!(:elxrbb, __MODULE__)[:from])
    |> subject("Sign in to elxrBB")
    |> text_body("""
    Open this page to sign in:

    #{url(~p"/sign-in/#{token}")}

    It works once, for #{Accounts.link_minutes()} minutes. If you did not ask for it, you can ignore this email.
    """)
    |> Mailer.deliver()
  end

  @impl Oban.Worker
  def timeout(_job), do: :timer.seconds(30)
end
