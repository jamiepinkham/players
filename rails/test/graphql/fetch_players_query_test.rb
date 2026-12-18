require 'test_helper'

# The bidding page lists free agents by position through the `players` query.
# These tests cover returning the whole list without pagination, and that the
# shared lookups give the same contract minimums as working each one out alone.
class FetchPlayersQueryTest < ActiveSupport::TestCase
  QUERY = <<~GRAPHQL
    query($position: String!, $page: Int, $perPage: Int) {
      players(position: $position, page: $page, perPage: $perPage) {
        players {
          id
          name
          contractMinimums { amount duration season { id } }
        }
        totalCount
        totalPages
        currentPage
        perPage
        hasNextPage
        hasPreviousPage
      }
    }
  GRAPHQL

  setup do
    # Three linked seasons, the first one current, with a 3-year max contract
    @season1 = Season.create!(name: 'BMPL Test 1', is_active: true,
                              start_date: Date.new(2027, 1, 1), end_date: Date.new(2027, 12, 31))
    @season2 = Season.create!(name: 'BMPL Test 2', is_active: false, previous_season: @season1,
                              start_date: Date.new(2028, 1, 1), end_date: Date.new(2028, 12, 31))
    @season3 = Season.create!(name: 'BMPL Test 3', is_active: false, previous_season: @season2,
                              start_date: Date.new(2029, 1, 1), end_date: Date.new(2029, 12, 31))
    @season1.update!(next_season: @season2)
    @season2.update!(next_season: @season3)

    @fa_period = FreeAgencyPeriod.create!(season: @season1, is_active: true,
                                          max_contract_length: 3, max_bids_for_team: 7)

    # 30 relief pitchers: more than the old page size of 25
    @players = 30.times.map do |i|
      Player.create!(name: format('Reliever %02d', i), positions: ['RP'], is_free_agent: true)
    end
    Player.create!(name: 'Some Shortstop', positions: ['SS'], is_free_agent: true)
    Player.create!(name: 'Signed Reliever', positions: ['RP'], is_free_agent: false)

    # One player has a leading 2-year bid, which raises his minimums
    @bid_player = @players[5]
    # Bids from free agency have no contract yet, so skip the contract requirement
    Bid.new(player: @bid_player, team: Team.create!(name: 'Test Team', budget: 100_000_000),
            free_agency_period: @fa_period, first_season: @season1, last_season: @season2,
            annual_amount: 3_000_000, is_leading: true, is_active: true).save!(validate: false)
  end

  def run_query(variables)
    result = BmplFinancesSchema.execute(QUERY, variables: variables, context: {})
    assert_nil result['errors'], result['errors'].inspect
    result.dig('data', 'players')
  end

  test 'returns every free agent at the position when perPage is omitted' do
    data = run_query('position' => 'RP')

    assert_equal 30, data['players'].length
    assert_equal 30, data['totalCount']
    assert_equal 1, data['totalPages']
    assert_equal 1, data['currentPage']
    assert_equal 30, data['perPage']
    assert_equal false, data['hasNextPage']
    assert_equal false, data['hasPreviousPage']
    assert_not_includes data['players'].map { |p| p['name'] }, 'Signed Reliever'
    assert_not_includes data['players'].map { |p| p['name'] }, 'Some Shortstop'
  end

  test 'still paginates when perPage is given' do
    data = run_query('position' => 'RP', 'page' => 2, 'perPage' => 25)

    assert_equal 5, data['players'].length
    assert_equal 30, data['totalCount']
    assert_equal 2, data['totalPages']
    assert_equal 2, data['currentPage']
    assert_equal false, data['hasNextPage']
    assert_equal true, data['hasPreviousPage']
  end

  test 'returns an empty list when no players match' do
    data = run_query('position' => 'C')

    assert_equal [], data['players']
    assert_equal 0, data['totalCount']
    assert_equal 0, data['totalPages']
  end

  test 'contract minimums match the per-player calculation' do
    data = run_query('position' => 'RP')
    seasons = [@season1, @season2, @season3]

    data['players'].each do |row|
      expected = seasons.each_with_index.map do |last_season, i|
        {
          'amount' => @fa_period.minimum_bid_for_player_and_season_range(row['id'].to_i, @season1, last_season).to_f,
          'duration' => i + 1,
          'season' => { 'id' => last_season.id.to_s }
        }
      end
      actual = row['contractMinimums'].map { |m| m.merge('amount' => m['amount'].to_f) }
      assert_equal expected, actual, "contract minimums differ for #{row['name']}"
    end

    # The leading bid ($3M x 2 years) must push his minimums above the defaults
    bid_row = data['players'].find { |p| p['id'] == @bid_player.id.to_s }
    assert_equal 3_600_000.0, bid_row['contractMinimums'][1]['amount'].to_f
  end
end
