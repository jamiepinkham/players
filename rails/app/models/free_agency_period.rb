class FreeAgencyPeriod < ApplicationRecord
  belongs_to :season
  has_many :bids

  def to_s
    "#{season&.name || 'Unknown Season'} Free Agency#{' (active)' if is_active}"
  end

  def rails_admin_label
    to_s
  end

  def convert_bids
    results = {
      contracts_created: 0,
      bids_outbid: 0,
      new_leading_bids: 0,
      email_failures: 0
    }

    convert_leading_bids(results)
    set_leading_bids(results)

    results
  end

  def convert_leading_bids(results = {})
    # Get unique player IDs efficiently without loading full bid objects
    leading_player_ids = bids.leading.distinct.pluck(:player_id)

    leading_player_ids.each do |player_id|
      # Query only this player's bids (not all bids)
      player_leading_bids = bids.leading.where(player_id: player_id)
      player_active_bids = bids.active.where(player_id: player_id)

      # Find max total_amount for this player only
      leading_bid = player_leading_bids.max_by(&:total_amount)
      leading_active_bid = player_active_bids.max_by(&:total_amount)

      # Skip if no bids found
      next unless leading_bid

      if leading_active_bid && leading_active_bid.total_amount > leading_bid.total_amount
        # A new bid has overtaken the current leading bid
        # Notify the old leading bid owner they've been outbid
        if leading_bid.id != leading_active_bid.id
          results[:bids_outbid] += 1 if results
          begin
            NotificationMailer.bid_lost_leading_status(leading_bid).deliver_now
          rescue => e
            results[:email_failures] += 1 if results
            Rails.logger.error "Failed to send bid_lost_leading_status email for bid #{leading_bid.id}: #{e.message}"
          end
        end

        # Bulk update all non-winning bids in a single query each
        player_leading_bids.where.not(id: leading_active_bid.id)
          .update_all(is_active: false, is_leading: false)
        player_active_bids.where.not(id: leading_active_bid.id)
          .update_all(is_active: false, is_leading: false)

        # Update the winning bid and notify them
        was_already_leading = leading_active_bid.is_leading
        leading_active_bid.update!(is_leading: true, is_active: true)

        # Only notify if they just became leading (weren't already)
        unless was_already_leading
          results[:new_leading_bids] += 1 if results
          begin
            NotificationMailer.bid_became_leading(leading_active_bid).deliver_now
          rescue => e
            results[:email_failures] += 1 if results
            Rails.logger.error "Failed to send bid_became_leading email for bid #{leading_active_bid.id}: #{e.message}"
          end
        end
      else
        # Leading bid is being converted to a contract
        # Create contract and notify the winning team
        contract = Contract.contract_from_bid(leading_bid)
        results[:contracts_created] += 1 if results
        begin
          NotificationMailer.bid_converted_to_contract(contract).deliver_now
        rescue => e
          results[:email_failures] += 1 if results
          Rails.logger.error "Failed to send bid_converted_to_contract email for contract #{contract.id}: #{e.message}"
        end

        # Bulk update all bids for this player in a single query
        bids.where(player_id: player_id).update_all(is_active: false, is_leading: false)
      end
    end
  end

  def set_leading_bids(results = {})
    # Get unique player IDs efficiently without loading full bid objects
    active_player_ids = bids.active.distinct.pluck(:player_id)

    active_player_ids.each do |player_id|
      # Query only this player's active bids
      player_active_bids = bids.active.where(player_id: player_id)

      # Find the leading bid (max total_amount) for this player only
      new_leading_bid = player_active_bids.max_by(&:total_amount)

      next unless new_leading_bid

      # Find the previous leading bid (if any)
      old_leading_bid = player_active_bids.where(is_leading: true).first

      # Notify if leadership changed
      if old_leading_bid && old_leading_bid.id != new_leading_bid.id
        # Old leading bid lost status
        results[:bids_outbid] += 1 if results
        begin
          NotificationMailer.bid_lost_leading_status(old_leading_bid).deliver_now
        rescue => e
          results[:email_failures] += 1 if results
          Rails.logger.error "Failed to send bid_lost_leading_status email for bid #{old_leading_bid.id}: #{e.message}"
        end
        # New bid became leading
        results[:new_leading_bids] += 1 if results
        begin
          NotificationMailer.bid_became_leading(new_leading_bid).deliver_now
        rescue => e
          results[:email_failures] += 1 if results
          Rails.logger.error "Failed to send bid_became_leading email for bid #{new_leading_bid.id}: #{e.message}"
        end
      elsif !old_leading_bid
        # First time this bid is becoming leading
        results[:new_leading_bids] += 1 if results
        begin
          NotificationMailer.bid_became_leading(new_leading_bid).deliver_now
        rescue => e
          results[:email_failures] += 1 if results
          Rails.logger.error "Failed to send bid_became_leading email for bid #{new_leading_bid.id}: #{e.message}"
        end
      end

      # Bulk update all non-leading bids in a single query
      player_active_bids.where.not(id: new_leading_bid.id)
        .update_all(is_active: false, is_leading: false)

      # Update the leading bid
      new_leading_bid.update!(is_leading: true, is_active: true)
    end
  end

  # Callers showing many players at once can pass values they already loaded:
  #   season_count: - number of seasons from first_season to last_season (inclusive)
  #   leading_bid:  - this player's leading bid in this period, or nil if none
  # When omitted, both are looked up here as before.
  def minimum_bid_for_player_and_season_range(player_id, first_season, last_season, season_count: nil, leading_bid: :lookup)
    season_count ||= first_season.count_seasons_to(last_season)

    # Load all leading bids for this player (typically 0-1 records)
    # max_by with total_amount calculation is unavoidable here since total_amount
    # is computed (annual_amount * contract_length), but scope is limited to one player
    leading_active_bid = if leading_bid == :lookup
      bids.where(is_leading: true, player_id: player_id).max_by(&:total_amount)
    else
      leading_bid
    end
    minimum_contract_amount = minimum_contract_amount_for_years(season_count)

    if leading_active_bid
      minimum_leading_bid_total_amount = leading_active_bid.total_amount * 1.2
      minimum_total_amount = [minimum_leading_bid_total_amount / season_count, minimum_contract_amount].max
      minimum_total_amount
    else
      minimum_contract_amount
    end
  end

  # Deprecated: Use minimum_bid_for_player_and_season_range instead
  def minimum_bid_for_player_and_years(player_id, years)
    current_season = season
    last_season = current_season.first(years).last
    minimum_bid_for_player_and_season_range(player_id, current_season, last_season)
  end

  def minimum_contract_amount_for_season_range(first_season, last_season)
    season_count = first_season.count_seasons_to(last_season)
    minimum_contract_amount_for_years(season_count)
  end

  def minimum_contract_amount_for_years(years)
    case years
    when 1
      500_000
    when 2
      1_000_000
    when 3
      2_000_000
    when 4
      4_000_000
    when 5
      8_000_000
    else
      years
    end
  end
end
