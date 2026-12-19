import React, { useState, useEffect, useRef, useMemo } from "react";
import { Button, DataTable, Spinner, Box, TextInput, Select, Text } from "grommet";
import { Search, FormClose, User, Ascend, Descend } from "grommet-icons";

import { useQuery } from "graphql-hooks";

import PositionPlayerStatsTable from "./PositionPlayerStatsTable";
import EmptyState from "../common/EmptyState";

const POSITION_PLAYER_LIST_QUERY = `
  query PositionPlayerListQuery($position: String!, $teamId: ID!, $search: String, $sortBy: String, $sortDirection: String) {
    players(position: $position, search: $search, sortBy: $sortBy, sortDirection: $sortDirection) {
        players {
            id
            name
            bbrefid
            positions
            stats {
                title
                value
            }
            contractMinimums {
                season {
                    name
                    id
                }
                amount
                duration
            }
        }
        totalCount
    }
    currentSeason {
      activeFreeAgencyPeriod {
        allBids: bids(active: true, leading: true) {
          id
          player {
            id
          }
          team {
            id
            name
          }
          annualAmount
          firstSeason {
            id
            name
          }
          lastSeason {
            name
          }
        }
        myTeamBids: bids(teamId: $teamId, active: true) {
          id
          player {
            id
          }
        }
      }
    }
  }
`;

// The whole list loads at once, but drawing hundreds of rows in one go is slow,
// so rows are drawn in batches as the user scrolls toward the end of the list.
const INITIAL_ROWS = 50;
const ROWS_PER_BATCH = 25;

export default function PositionPlayerList({ position, onPlayerSelected, teamId }) {
  const [searchTerm, setSearchTerm] = useState("");
  const [visibleCount, setVisibleCount] = useState(INITIAL_ROWS);
  const [nearEndOfList, setNearEndOfList] = useState(false);
  // A plain element after the list (always rendered, so it never changes) and
  // one observer that reports whether it's within 1000px of the screen
  const endOfListRef = useRef(null);
  const observerRef = useRef(null);

  useEffect(() => {
    const observer = new IntersectionObserver(
      ([entry]) => setNearEndOfList(entry.isIntersecting),
      { rootMargin: "1000px 0px" }
    );
    observer.observe(endOfListRef.current);
    observerRef.current = observer;
    return () => observer.disconnect();
  }, []);

  const defaultSortStat = position === "SP" || position === "RP" ? "IP" : "PA";
  const [sortBy, setSortBy] = useState(defaultSortStat);
  const [sortDirection, setSortDirection] = useState("desc");

  // Define sortable stats based on position
  const sortableStats = position === "RP"
    ? ["IP", "ERA", "W", "L", "SV"]
    : position === "SP"
    ? ["IP", "ERA", "W", "L"]
    : ["PA", "HR", "R", "RBI", "BA", "OPS"];

  const formatPlayerStats = (player) => {
    const stats = {};
    player.stats.forEach(stat => {
      stats[stat.title] = stat.value;
    });
    return stats;
  };

  // Reset sort to default when position changes
  useEffect(() => {
    const newDefaultSort = position === "SP" || position === "RP" ? "IP" : "PA";
    setSortBy(newDefaultSort);
  }, [position]);

  // Start again from the top of the list when the search or sort changes
  useEffect(() => {
    setVisibleCount(INITIAL_ROWS);
  }, [position, searchTerm, sortBy, sortDirection]);

  const { data = { players: null }, refetch: refetchPlayers } = useQuery(
    POSITION_PLAYER_LIST_QUERY,
    {
      variables: {
        position,
        teamId,
        search: searchTerm || null,
        sortBy: sortBy,
        sortDirection: sortDirection,
      },
    }
  );

  // Refetch when a bid is placed
  useEffect(() => {
    const handleBidPlaced = () => {
      refetchPlayers();
    };
    window.addEventListener('bidPlaced', handleBidPlaced);
    return () => {
      window.removeEventListener('bidPlaced', handleBidPlaced);
    };
  }, [refetchPlayers]);

  // Extract data with fallbacks for loading state
  const totalCount = data.players?.totalCount || 0;
  const isLoading = !data.players;

  // Get all active bids (for displaying) and merge with players. Built once per
  // response, so each player object keeps the same identity between renders and
  // rows already on screen don't redraw when the next batch is added.
  const playersWithBids = useMemo(() => {
    const allActiveBids = data?.currentSeason?.activeFreeAgencyPeriod?.allBids || [];
    const myTeamBidPlayerIds = new Set(
      (data?.currentSeason?.activeFreeAgencyPeriod?.myTeamBids || []).map(bid => bid.player.id)
    );
    return (data.players?.players || []).map(player => ({
      ...player,
      bids: allActiveBids.filter(bid => bid.player.id === player.id),
      hasMyTeamBid: myTeamBidPlayerIds.has(player.id)
    }));
  }, [data]);

  const visiblePlayers = useMemo(
    () => playersWithBids.slice(0, visibleCount),
    [playersWithBids, visibleCount]
  );
  const hasMoreRows = visibleCount < playersWithBids.length;

  // Draw the next batch when the end of the list is near the screen
  useEffect(() => {
    if (nearEndOfList && hasMoreRows) {
      setNearEndOfList(false);
      setVisibleCount((count) => count + ROWS_PER_BATCH);
    }
  }, [nearEndOfList, hasMoreRows]);

  // After the list grows (or new results arrive), check the end of the list again:
  // observing afresh always reports its current position once
  useEffect(() => {
    const observer = observerRef.current;
    const marker = endOfListRef.current;
    if (observer && marker) {
      observer.unobserve(marker);
      observer.observe(marker);
    }
  }, [visibleCount, playersWithBids.length]);

  return (
    <Box gap="small">
      <Box direction="row" align="center" gap="small">
        <Box
          background="white"
          round="small"
          border={{ color: "border", size: "small" }}
          flex
        >
          <TextInput
            placeholder="Search by name..."
            value={searchTerm}
            onChange={(event) => setSearchTerm(event.target.value)}
            icon={<Search />}
            plain
          />
        </Box>
        {searchTerm && (
          <Button
            icon={<FormClose />}
            onClick={() => setSearchTerm("")}
            tip="Clear search"
          />
        )}
        <Text weight="bold">Sort by:</Text>
        <Box width={{ min: "100px" }} background="white" round="xsmall" border={{ color: "border", size: "small" }}>
          <Select
            plain
            options={sortableStats}
            value={sortBy}
            onChange={({ option }) => setSortBy(option)}
          />
        </Box>
        <Button
          icon={sortDirection === "desc" ? <Descend /> : <Ascend />}
          onClick={() => setSortDirection(sortDirection === "desc" ? "asc" : "desc")}
          tip={sortDirection === "desc" ? "Descending" : "Ascending"}
        />
      </Box>
      {isLoading ? (
        <Box align="center" justify="center" style={{ minHeight: "400px" }}>
          <Spinner size="medium" />
        </Box>
      ) : playersWithBids.length === 0 ? (
        <EmptyState
          icon={User}
          title={searchTerm ? "No players found" : "No free agents"}
          message={searchTerm ? `No ${position} players match "${searchTerm}"` : `No ${position} players are currently available`}
        />
      ) : (
        <>
          <Box direction="row" justify="between" align="center" pad={{ vertical: 'small' }}>
            <Text size="small" color="dark-4">
              Showing all {totalCount} {totalCount === 1 ? "player" : "players"}
            </Text>
          </Box>
          <PositionPlayerStatsTable
            players={visiblePlayers}
            position={position}
            onPlayerSelected={onPlayerSelected}
            showContractAccordion={true}
            includeBidLink={true}
            teamId={teamId}
          />
          {hasMoreRows && (
            <Box align="center" pad="small">
              <Spinner size="small" />
            </Box>
          )}
        </>
      )}
      <div ref={endOfListRef} />
    </Box>
  );
}
