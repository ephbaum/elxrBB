defmodule ElxrBB.Forums.Forum do
  use Ecto.Schema
  import Ecto.Changeset

  alias ElxrBB.Forums.Topic

  @type t :: %__MODULE__{}

  schema "forums" do
    field :name, :string
    field :description, :string

    # Populated by ElxrBB.Forums.list_forums/0; not a database column.
    field :topics_count, :integer, virtual: true

    has_many :topics, Topic

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(forum, attrs) do
    forum
    |> cast(attrs, [:name, :description])
    |> update_change(:name, &trim/1)
    |> validate_required([:name, :description])
    |> validate_length(:name, min: 3, max: 80)
    |> validate_length(:description, max: 500)
    |> unique_constraint(:name, name: :forums_lower_name_index)
  end

  # `update_change/3` runs whenever the field is cast, including when it is
  # cast to nil, so trimming has to tolerate that and let `validate_required`
  # report the error.
  defp trim(nil), do: nil
  defp trim(value) when is_binary(value), do: String.trim(value)
end
