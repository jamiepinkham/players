require "test_helper"

class OffseasonChecklistTest < ActiveSupport::TestCase
  setup do
    @prior = Season.create!(name: "Checklist prior", is_active: false, target_stat_year: 2026)
    @next = Season.create!(name: "Checklist next", previous_season: @prior, is_active: false, target_stat_year: 2027)
    @prior.update!(next_season: @next)
    @offseason = Offseason.create!(outgoing_season: @prior, incoming_season: @next,
                                  opens_at: 1.hour.ago, closes_at: 1.day.from_now)
    @team = Team.create!(name: "Checklist team", budget: 100_000_000)
    @other_team = Team.create!(name: "Other checklist team", budget: 100_000_000)
    @owner = User.create!(username: "checklist_owner", password: "test_password_123", team: @team)
    @other_owner = User.create!(username: "checklist_other", password: "test_password_123", team: @other_team)
    @contract = make_contract(@team, "Checklist Player")
    @other_contract = make_contract(@other_team, "Other Player")
    @option = Offseasons::Configure.add_option(offseason: @offseason, contract: @contract, action_type: "buyout")
    @alternative = Offseasons::Configure.add_option(offseason: @offseason, contract: @contract, action_type: "renew")
    @other_option = Offseasons::Configure.add_option(offseason: @offseason, contract: @other_contract, action_type: "buyout")
    Offseasons::Configure.transition(offseason: @offseason, status: "open")
  end

  test "drafts never replace last submitted version" do
    submitted = save([@option.id], submit: true, version: 0)
    draft = save([], submit: false, version: submitted.version)
    assert_equal draft, @offseason.latest_submission(@team.id)
    assert_equal submitted, @offseason.current_submission(@team.id)
    resubmitted = save([], submit: true, version: draft.version)
    assert_equal 3, resubmitted.version
    assert_equal resubmitted, @offseason.current_submission(@team.id)
    assert_equal [@option.id], submitted.offseason_option_ids
    assert_equal 100_000_000, @team.reload.budget
    assert_equal 5_000_000, @contract.reload.amount
  end

  test "identical retries do not create a new version" do
    first = save([@option.id], submit: true, version: 0)
    assert_no_difference "OffseasonSubmission.count" do
      assert_equal first, save([@option.id], submit: true, version: 0)
    end
  end

  test "rejects stale edits, other teams, and conflicting choices" do
    save([@option.id], submit: false, version: 0)
    assert_raises(Offseasons::SaveSubmission::Error) { save([], submit: false, version: 0) }
    assert_raises(Offseasons::SaveSubmission::Error) { save([@other_option.id], submit: true, version: 1) }
    assert_raises(Offseasons::SaveSubmission::Error) { save([@option.id, @alternative.id], submit: true, version: 1) }
    assert_raises(Offseasons::SaveSubmission::Error) { save([@option.id, @option.id], submit: true, version: 1) }
    assert_equal 1, @offseason.offseason_submissions.count
  end

  test "rejects contract changes and deadlines" do
    @contract.update_columns(amount: 6_000_000)
    assert_raises(Offseasons::SaveSubmission::Error) { save([@option.id], submit: true, version: 0) }
    travel_to @offseason.closes_at do
      assert_raises(Offseasons::SaveSubmission::Error) { save([], submit: true, version: 0) }
    end
  end

  test "published choices cannot be modified using configuration service" do
    assert_raises(Offseasons::Configure::Error) do
      Offseasons::Configure.add_option(offseason: @offseason, contract: @contract, action_type: "drop")
    end
    Offseasons::Configure.transition(offseason: @offseason, status: "closed")
    assert_raises(Offseasons::SaveSubmission::Error) { save([], submit: true, version: 0) }
  end

  test "GraphQL checklist isolates owner data" do
    save([@option.id], submit: true, version: 0)
    query = "{ offseasonChecklists { id options { id } latestSubmission { version } } }"
    result = BmplFinancesSchema.execute(query, context: { current_user: @other_owner }).to_h
    assert_nil result["errors"]
    row = result.fetch("data").fetch("offseasonChecklists").find { |o| o["id"] == @offseason.id.to_s }
    assert_equal [{ "id" => @other_option.id.to_s }], row.fetch("options")
    assert_nil row["latestSubmission"]
    assert BmplFinancesSchema.execute(query, context: {}).to_h["errors"].present?
  end

  test "GraphQL mutation enforces owner authorization" do
    mutation = <<~GRAPHQL
      mutation Save($input: SaveOffseasonSubmissionMutationInput!) {
        saveOffseasonSubmission(input: $input) { errors submission { version } }
      }
    GRAPHQL
    input = { offseasonId: @offseason.id.to_s, optionIds: [@other_option.id.to_s],
              feedback: "", expectedVersion: 0, submit: true }
    result = BmplFinancesSchema.execute(mutation, variables: { input: input }, context: { current_user: @owner }).to_h
    assert_nil result["errors"]
    assert result.dig("data", "saveOffseasonSubmission", "errors").present?
    assert_nil @offseason.current_submission(@team.id)
  end

  private

  def make_contract(team, name)
    player = Player.create!(name: name, positions: ["OF"])
    # Legacy manually entered contracts can lack a winning bid.
    contract = Contract.new(team: team, player: player, amount: 5_000_000,
                            first_season: @prior, last_season: @next, active: true)
    contract.save!(validate: false)
    contract
  end

  def save(option_ids, submit:, version:)
    Offseasons::SaveSubmission.call(offseason: @offseason, user: @owner, option_ids: option_ids,
                                    feedback: "", expected_version: version, submit: submit)
  end
end
