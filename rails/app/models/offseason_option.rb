class OffseasonOption < ApplicationRecord
  ACTION_TYPES = %w[buyout promote renew franchise drop].freeze

  belongs_to :offseason
  belongs_to :team
  belongs_to :contract, optional: true
  has_many :offseason_actions, dependent: :restrict_with_error

  validates :action_type, inclusion: { in: ACTION_TYPES }
  validates :contract_id, presence: true, uniqueness: { scope: [:offseason_id, :action_type] }
  validates :contract_snapshot, presence: true
  validate :same_team, on: :create

  def self.snapshot(contract)
    {
      "player_id" => contract.player_id, "player_name" => contract.player.name,
      "team_id" => contract.team_id, "amount" => contract.amount&.to_s("F"),
      "first_season_id" => contract.first_season_id, "last_season_id" => contract.last_season_id,
      "active" => contract.active, "summer" => contract.summer, "franchise" => contract.franchise,
      "updated_at" => contract.updated_at.iso8601(6)
    }
  end

  def current_contract?(current_contract = contract)
    current_contract.present? && current_contract.team_id == team_id &&
      self.class.snapshot(current_contract) == contract_snapshot
  end

  private

  def same_team
    errors.add(:contract, "must belong to the selected team") unless contract && contract.team_id == team_id
  end
end
