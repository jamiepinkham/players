module Offseasons
  # Until the rulebook eligibility matrix is confirmed, the commissioner explicitly
  # approves available actions rather than inferring eligibility from incomplete data.
  class Configure
    class Error < StandardError; end

    def self.add_option(offseason:, contract:, action_type:)
      offseason.with_lock do
        raise Error, "Options may only be configured before opening submissions" unless offseason.status == "draft"

        contract.lock!
        offseason.offseason_options.create!(
          team_id: contract.team_id, contract: contract, action_type: action_type,
          contract_snapshot: OffseasonOption.snapshot(contract)
        )
      end
    end

    def self.transition(offseason:, status:)
      offseason.with_lock do
        unless [ ["draft", "open"], ["open", "closed"] ].include?([offseason.status, status])
          raise Error, "Invalid offseason status transition"
        end
        if status == "open" && offseason.closes_at <= Time.current
          raise Error, "The submission deadline has already passed"
        end
        offseason.update!(status: status)
      end
    end
  end
end
