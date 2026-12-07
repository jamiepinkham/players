module Types
  class OffseasonSubmissionType < Types::BaseObject
    field :id, ID, null: false
    field :version, Int, null: false
    field :status, String, null: false
    field :feedback, String, null: false
    field :submitted_at, GraphQL::Types::ISO8601DateTime, null: true
    field :offseason_options, [Types::OffseasonOptionType], null: false
  end
end
