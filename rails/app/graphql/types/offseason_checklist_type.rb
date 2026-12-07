module Types
  class OffseasonChecklistType < Types::BaseObject
    field :id, ID, null: false
    field :outgoing_season_name, String, null: true
    field :incoming_season_name, String, null: true
    field :status, String, null: false
    field :accepting_submissions, Boolean, null: false
    field :opens_at, GraphQL::Types::ISO8601DateTime, null: false
    field :closes_at, GraphQL::Types::ISO8601DateTime, null: false
    field :options, [Types::OffseasonOptionType], null: false
    field :latest_submission, Types::OffseasonSubmissionType, null: true
    field :current_submission, Types::OffseasonSubmissionType, null: true

    def outgoing_season_name
      object.outgoing_season.name
    end

    def incoming_season_name
      object.incoming_season.name
    end

    def accepting_submissions
      object.accepting_submissions?
    end

    def options
      object.offseason_options.where(team_id: team_id).order(:action_type, :id)
    end

    def latest_submission
      object.latest_submission(team_id)
    end

    def current_submission
      object.current_submission(team_id)
    end

    private

    def team_id
      context[:current_user]&.team_id || raise(GraphQL::ExecutionError, "You must belong to a team")
    end
  end
end
