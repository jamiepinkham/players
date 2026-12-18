module Queries
    class FetchPlayers < Queries::BaseQuery
        type Types::PaginatedPlayersType, null: false
        argument :position, String, required: true
        argument :page, Integer, required: false, default_value: 1
        # Omit per_page (or pass null) to return every matching player on a single page.
        argument :per_page, Integer, required: false, default_value: nil
        argument :search, String, required: false
        argument :sort_by, String, required: false
        argument :sort_direction, String, required: false, default_value: "desc"

        def resolve(position:, page:, per_page:, search: nil, sort_by: nil, sort_direction: "desc")
            # Base query for free agents
            players_query = Player.where(is_free_agent: true)
                .lookup_by_position(position)

            # Apply search filter
            if search.present?
                players_query = players_query.where("lower(name) LIKE ?", "%#{Player.sanitize_sql_like(search.downcase)}%")
            end

            # Get all players matching criteria
            players = players_query.includes(:leading_bid, contract: [:last_season, :team])
                .to_a

            # Sort by stats if sort_by is provided, otherwise sort by name
            if sort_by.present?
                # Get current season's target year for stats
                current_season = Season.current
                target_year = current_season&.target_stat_year

                if target_year
                    # Fetch stats for all players (uses cache, fast)
                    players_with_stats = players.map do |player|
                        stats_hash = StatsClient.fetch(player.bbrefid, target_year)
                        # Keep the result so each player's stats field can reuse it
                        # instead of calling the stats API a second time.
                        stats_prefetch[[player.bbrefid, target_year]] = stats_hash
                        stat_value = stats_hash[sort_by]

                        # Convert to numeric for sorting, handle missing/nil values
                        numeric_value = if stat_value.nil?
                            -Float::INFINITY  # Sort missing values to the end
                        else
                            # Try to convert to float, fall back to string comparison
                            stat_value.to_f rescue stat_value
                        end

                        { player: player, stat_value: numeric_value }
                    end

                    # Sort by stat value
                    players_with_stats.sort_by! { |p| p[:stat_value] }
                    players_with_stats.reverse! if sort_direction.downcase == "desc"

                    # Extract just the players
                    players = players_with_stats.map { |p| p[:player] }
                else
                    # Fall back to name sorting if no target year
                    players.sort_by! { |p| p.name.downcase }
                    players.reverse! if sort_direction.downcase == "desc"
                end
            else
                # Default sort by name
                players.sort_by! { |p| p.name.downcase }
                players.reverse! if sort_direction.downcase == "desc"
            end

            total_count = players.length

            if per_page.nil? || per_page <= 0
                # No pagination: return every matching player on one page
                page = 1
                per_page = total_count
                total_pages = total_count.zero? ? 0 : 1
                paginated_players = players
            else
                total_pages = (total_count.to_f / per_page).ceil
                offset = (page - 1) * per_page
                paginated_players = players[offset, per_page] || []
            end

            # Load the leading bids for the returned players in one query, so that
            # each player's contractMinimums doesn't run its own bid lookup.
            prefetch_leading_bids(paginated_players)

            {
                players: paginated_players,
                total_count: total_count,
                total_pages: total_pages,
                current_page: page,
                per_page: per_page,
                has_next_page: page < total_pages,
                has_previous_page: page > 1
            }
        end

        private

        def stats_prefetch
            context[:stats_prefetch] ||= {}
        end

        def prefetch_leading_bids(players)
            fa_period = Season.current&.active_free_agency_period
            return unless fa_period

            leading_bids = fa_period.bids
                .where(is_leading: true, player_id: players.map(&:id))
                .includes(:first_season, :last_season)
                .group_by(&:player_id)

            prefetched = (context[:leading_bids_prefetch] ||= {})
            players.each do |player|
                prefetched[player.id] = leading_bids[player.id]&.max_by(&:total_amount)
            end
        end
    end

    class FetchPlayer < Queries::BaseQuery
        type Types::PlayerType, null: false
        argument :id, ID, required: true

        def resolve(id:)
            Player.find(id)
        end
    end

    class SearchPlayers < Queries::BaseQuery
        type [Types::PlayerType], null: true
        argument :name, String, required: true
        def resolve(name:)
            if name.blank?
                Player.all
            else
                Player.search_name(name)
            end
        end
    end

    class ActivePlayers < Queries::BaseQuery
        type [Types::PlayerType], null: false
        def resolve
            season_id = Season.current.id
            Player.with_bbrefid_or_contract(season_id).includes(contract: [:first_season, :last_season, :team])
        end
    end

    class ActivePlayersPaginated < Queries::BaseQuery
        type Types::PaginatedPlayersType, null: false

        argument :page, Integer, required: false, default_value: 1
        argument :per_page, Integer, required: false, default_value: 25
        argument :name_search, String, required: false, default_value: ""
        argument :position, String, required: false, default_value: ""
        argument :status, String, required: false, default_value: ""
        argument :sort_direction, String, required: false, default_value: "asc"

        def resolve(page:, per_page:, name_search:, position:, status:, sort_direction:)
            season_id = Season.current.id

            # Choose base query based on status filter
            # If filtering by Ineligible, we need ALL players, not just those with stats/contracts
            if status == 'Ineligible'
                players = Player.all
            else
                # For other statuses, use the optimized query
                players = Player.with_bbrefid_or_contract(season_id)
            end

            # Apply name and position filters (these work on player attributes)
            players = players.search_name(name_search) if name_search.present?
            players = players.lookup_by_position(position) if position.present?

            # Get the player IDs from the filtered query
            # Handle DISTINCT ON if present
            if status == 'Ineligible'
                player_ids = players.pluck(:id)
            else
                player_ids = players.pluck(:id)
            end

            # Now query those players properly with contract included for status filtering
            filtered_players = Player.where(id: player_ids).includes(:contract)

            # Apply status filtering in Ruby to have accurate contract data
            if status.present?
                filtered_players = filtered_players.select do |player|
                    has_contract = player.contract.present?

                    case status
                    when 'Under Contract'
                        # Has an active contract for current season
                        has_contract
                    when 'Free Agent'
                        # Use is_free_agent flag (set by system based on stats validation)
                        player.is_free_agent?
                    when 'Ineligible'
                        # Not a free agent and no active contract
                        !player.is_free_agent? && !has_contract
                    else
                        true
                    end
                end
            else
                filtered_players = filtered_players.to_a
            end

            # Apply sorting
            direction = sort_direction.downcase
            filtered_players.sort_by! { |p| p.name.downcase }
            filtered_players.reverse! if direction == 'desc'

            # Get total count
            total_count = filtered_players.length

            # Apply pagination (already have includes from earlier query)
            offset = (page - 1) * per_page
            paginated_players = filtered_players[offset, per_page] || []

            # Calculate metadata
            total_pages = (total_count.to_f / per_page).ceil

            {
                players: paginated_players,
                total_count: total_count,
                total_pages: total_pages,
                current_page: page,
                per_page: per_page,
                has_next_page: page < total_pages,
                has_previous_page: page > 1
            }
        end
    end
end
