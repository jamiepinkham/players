class OffseasonSubmission < ApplicationRecord
  belongs_to :offseason
  belongs_to :team
  belongs_to :submitted_by, class_name: "User", optional: true
  has_many :offseason_actions, dependent: :restrict_with_error
  has_many :offseason_options, through: :offseason_actions

  validates :version, numericality: { only_integer: true, greater_than: 0 },
                      uniqueness: { scope: [:offseason_id, :team_id] }
  validates :status, inclusion: { in: %w[draft submitted] }
  validates :feedback, length: { maximum: 10_000 }
  validates :submitted_by, presence: true, on: :create
  validates :submitted_at, presence: true, if: -> { status == "submitted" }
  validates :submitted_at, absence: true, if: -> { status == "draft" }
end
