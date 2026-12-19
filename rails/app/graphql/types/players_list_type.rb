# frozen_string_literal: true

module Types
  class PlayersListType < Types::BaseObject
    description "List of players with total count"

    field :players, [Types::PlayerType], null: false, description: "List of players"
    field :total_count, Integer, null: false, description: "Total number of players matching the filters"
  end
end
