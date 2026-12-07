module Queries
  class FetchOffseasonChecklists < Queries::BaseQuery
    type [Types::OffseasonChecklistType], null: false

    def resolve
      raise GraphQL::ExecutionError, "You must belong to a team" unless context[:current_user]&.team_id

      Offseason.where(status: %w[open closed]).includes(:outgoing_season, :incoming_season).order(opens_at: :desc)
    end
  end
end
