module Types
  class PlayerType < Types::BaseObject
    field :id, ID, null: false
    field :name, String, null: false
    field :bbrefid, String, null: true
    field :bbref_minors, String, null: true
    field :bbref_link, String, null: false
    field :stats, [Types::StatType], null: true do
      argument :year, Integer, required: false, default_value: nil
    end
    field :available_stat_years, [Integer], null: false
    field :positions, [String], null: true
    field :bids, [Types::BidType], null: true do
      argument :leading, Boolean, required: false, default_value: false
    end
    field :contract_minimums, [Types::ContractMinimumType], null: false
    field :team, Types::TeamType, null: true
    field :contract, Types::ContractType, null: true
    field :contracts, [Types::ContractType], null: false
    field :is_free_agent, Boolean, null: false
    field :is_trade_eligible, Boolean, null: false
    field :trade_ineligibility_reason, String, null: true

    def is_trade_eligible
      return object.is_trade_eligible?
    end

    def trade_ineligibility_reason
      return object.trade_ineligibility_reason
    end

    def bbref_link
      if !object.bbrefid.blank?
        return "https://www.baseball-reference.com/players/#{object.bbrefid[0].downcase}/#{object.bbrefid.downcase}.shtml"
      elsif !object.bbref_minors.blank?
        return "https://www.baseball-reference.com/register/player.fcgi?id=#{object.bbref_minors.downcase}"
      else
        return "https://www.baseball-reference.com/not_found"
      end
    end

    def bids(leading:)
        Season.current.active_free_agency_period.bids.where(player_id: object.id).leading
    end

    def contract_minimums
      # The season, free agency period and season range are the same for every
      # player in a request, so look them up once and share them across players.
      setup = context[:contract_minimums_setup] ||= begin
        current_season = Season.current
        fa_period = current_season.active_free_agency_period
        {
          current_season: current_season,
          fa_period: fa_period,
          last_seasons: current_season.first(fa_period.max_contract_length)
        }
      end

      # Use the leading bid loaded up front by the players query when there is one
      prefetched_bids = context[:leading_bids_prefetch]
      leading_bid = if prefetched_bids&.key?(object.id)
        prefetched_bids[object.id]
      else
        :lookup
      end

      setup[:last_seasons].each_with_index.map do |last_season, i|
        {
          season: last_season,
          amount: setup[:fa_period].minimum_bid_for_player_and_season_range(
            object.id, setup[:current_season], last_season,
            season_count: i + 1, leading_bid: leading_bid
          ),
          duration: i + 1
        }
      end
    end

    def team
      object.contract&.team
    end

    def stats(year:)
      return [] if object.bbrefid.blank?

      # Default to current season's target stat year if no year provided
      stat_year = year || Season.current&.target_stat_year
      return [] unless stat_year

      # Reuse stats already fetched earlier in this request (the players query
      # fetches them to sort), otherwise ask the Stats API microservice
      stats_hash = context[:stats_prefetch]&.[]([object.bbrefid, stat_year])
      stats_hash = StatsClient.fetch(object.bbrefid, stat_year) if stats_hash.blank?
      return [] if stats_hash.blank?

      # Convert hash to array of { title:, value: } objects
      stats_hash.map { |key, value| { title: key, value: value } }
    end

    def available_stat_years
      return [] if object.bbrefid.blank?

      # Only return years <= current season's target stat year (don't show future seasons)
      current_target_year = Season.current&.target_stat_year
      return [] unless current_target_year

      Season.where.not(target_stat_year: nil)
            .where('target_stat_year <= ?', current_target_year)
            .pluck(:target_stat_year)
            .sort
            .reverse
    end

    def contracts
      # Return all contracts for this player, ordered by most recent first
      object.contracts.order(created_at: :desc)
    end
  end
end
