class OffseasonAction < ApplicationRecord
  belongs_to :offseason_submission
  belongs_to :offseason_option

  validates :offseason_option_id, uniqueness: { scope: :offseason_submission_id }
  validate :option_belongs_to_submission_team

  private

  def option_belongs_to_submission_team
    return unless offseason_option && offseason_submission

    unless offseason_option.offseason_id == offseason_submission.offseason_id &&
           offseason_option.team_id == offseason_submission.team_id
      errors.add(:offseason_option, "must belong to the submission's team and offseason")
    end
  end
end
