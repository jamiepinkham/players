module Types
  class OffseasonOptionType < Types::BaseObject
    field :id, ID, null: false
    field :contract_id, ID, null: false
    field :action_type, String, null: false
    field :contract_snapshot, GraphQL::Types::JSON, null: false
  end
end
