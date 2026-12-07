module Mutations
  class SaveOffseasonSubmissionMutation < BaseMutation
    argument :offseason_id, ID, required: true
    argument :option_ids, [ID], required: true
    argument :feedback, String, required: true
    argument :expected_version, Int, required: true
    argument :submit, Boolean, required: true

    field :submission, Types::OffseasonSubmissionType, null: true
    field :errors, [String], null: false

    def resolve(offseason_id:, option_ids:, feedback:, expected_version:, submit:)
      user = context[:current_user]
      raise GraphQL::ExecutionError, "You must belong to a team" unless user&.team_id

      offseason = Offseason.find_by(id: offseason_id)
      raise GraphQL::ExecutionError, "Offseason not found" unless offseason

      submission = Offseasons::SaveSubmission.call(
        offseason: offseason, user: user, option_ids: option_ids, feedback: feedback,
        expected_version: expected_version, submit: submit
      )
      { submission: submission, errors: [] }
    rescue Offseasons::SaveSubmission::Error, ActiveRecord::RecordInvalid => e
      { submission: nil, errors: [e.message] }
    end
  end
end
