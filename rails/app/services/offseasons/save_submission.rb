module Offseasons
  # Each save is append-only; a later draft never supersedes a submitted checklist.
  # Serialize with commissioner changes to the same offseason and reject stale edits.
  class SaveSubmission
    class Error < StandardError; end

    def self.call(offseason:, user:, option_ids:, feedback:, expected_version:, submit:)
      raise Error, "You must belong to a team" unless user&.team_id
      raise Error, "Select each option only once" unless option_ids.map(&:to_s).uniq.size == option_ids.size

      offseason.with_lock do
        raise Error, "Submissions are not open" unless offseason.accepting_submissions?

        latest = offseason.latest_submission(user.team_id)
        status = submit ? "submitted" : "draft"
        if latest && latest.status == status && latest.feedback == feedback &&
           latest.offseason_option_ids.map(&:to_s).sort == option_ids.map(&:to_s).sort
          next latest
        end
        unless (latest&.version || 0) == expected_version
          raise Error, "Your checklist has changed. Reload it before saving."
        end

        options = offseason.offseason_options.where(team_id: user.team_id, id: option_ids).to_a
        raise Error, "One or more actions are not available to your team" unless options.size == option_ids.size
        unless options.map(&:contract_id).uniq.size == options.size
          raise Error, "Select only one action for each contract"
        end

        contracts = Contract.where(id: options.map(&:contract_id)).order(:id).lock.index_by(&:id)
        unless options.all? { |option| option.current_contract?(contracts[option.contract_id]) }
          raise Error, "A selected contract has changed. Contact the commissioner."
        end

        submission = offseason.offseason_submissions.create!(
          team_id: user.team_id, submitted_by: user, version: (latest&.version || 0) + 1,
          status: status, feedback: feedback, submitted_at: submit ? Time.current : nil
        )
        options.each { |option| submission.offseason_actions.create!(offseason_option: option) }
        submission
      end
    end
  end
end
