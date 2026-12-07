class Offseason < ApplicationRecord
  belongs_to :outgoing_season, class_name: "Season"
  belongs_to :incoming_season, class_name: "Season"
  has_many :offseason_options, dependent: :restrict_with_error
  has_many :offseason_submissions, dependent: :restrict_with_error

  validates :status, inclusion: { in: %w[draft open closed] }
  validates :opens_at, :closes_at, presence: true
  validates :outgoing_season_id, :incoming_season_id, uniqueness: true
  validate :linked_seasons
  validate :valid_window

  def accepting_submissions?(at: Time.current)
    status == "open" && opens_at <= at && at < closes_at
  end

  def latest_submission(team_id)
    offseason_submissions.where(team_id: team_id).order(version: :desc).first
  end

  def current_submission(team_id)
    offseason_submissions.where(team_id: team_id, status: "submitted").order(version: :desc).first
  end

  private

  def linked_seasons
    return unless outgoing_season && incoming_season
    unless outgoing_season_id != incoming_season_id &&
           outgoing_season.next_season_id == incoming_season_id &&
           incoming_season.previous_season_id == outgoing_season_id
      errors.add(:incoming_season, "must be linked to the outgoing season")
    end
  end

  def valid_window
    errors.add(:closes_at, "must follow the opening time") if opens_at && closes_at && closes_at <= opens_at
  end
end
