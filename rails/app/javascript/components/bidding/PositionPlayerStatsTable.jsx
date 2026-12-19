import React, { useState, useCallback, useRef, memo } from "react";
import { Button, Box, Text, Spinner } from "grommet";
import { Currency } from "grommet-icons";
import CurrencyFormat from "react-currency-format";
import PlayerName from "../players/PlayerName";

const formatPlayerStats = (player) => {
  const stats = {};
  player.stats.forEach(stat => {
    stats[stat.title] = stat.value;
  });
  return stats;
};

const StatValue = ({ label, value, hasNoBbrefid }) => (
  <Box pad={{ horizontal: "small" }}>
    <Text weight="bold">
      {label}: {hasNoBbrefid ? "--" : (value || <Spinner size="xsmall" />)}
    </Text>
  </Box>
);

const currencyFormatter = new Intl.NumberFormat('en-US', {
  style: 'currency',
  currency: 'USD',
  minimumFractionDigits: 0,
  maximumFractionDigits: 0,
});

function PlayerLabel({ player, position, showContractAccordion }) {
  const stats = formatPlayerStats(player);
  const hasNoBbrefid = !player.bbrefid;

  const statsContent = position === "RP" ? (
    <>
      <StatValue label="IP" value={stats.IP} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="ERA" value={stats.ERA} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="W" value={stats.W} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="L" value={stats.L} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="SV" value={stats.SV} hasNoBbrefid={hasNoBbrefid} />
    </>
  ) : position === "SP" ? (
    <>
      <StatValue label="IP" value={stats.IP} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="ERA" value={stats.ERA} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="W" value={stats.W} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="L" value={stats.L} hasNoBbrefid={hasNoBbrefid} />
    </>
  ) : (
    <>
      <StatValue label="PA" value={stats.PA} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="HR" value={stats.HR} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="R" value={stats.R} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="RBI" value={stats.RBI} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="AVG" value={stats.BA} hasNoBbrefid={hasNoBbrefid} />
      <StatValue label="OPS" value={stats.OPS} hasNoBbrefid={hasNoBbrefid} />
    </>
  );

  const contractSummary = (showContractAccordion && player.contractMinimums) ? (
    <Text size="xsmall" color="text-weak">
      {player.contractMinimums.length > 0
        ? `Min: ${currencyFormatter.format(player.contractMinimums[0].amount)}`
        : "No contract options"}
      {` • ${player.bids ? player.bids.length : 0} ${(player.bids && player.bids.length === 1) ? 'bid' : 'bids'}`}
    </Text>
  ) : null;

  return (
    <Box direction="row" justify="between" align="center" pad="small" width="100%" gap="small">
      <Box width="medium" gap="xxsmall">
        <PlayerName playerId={player.id} name={player.name} bbrefid={player.bbrefid} bold />
        {contractSummary}
      </Box>
      <Box flex direction="row" gap="large" align="center" justify="end">
        {statsContent}
      </Box>
    </Box>
  );
}

function ContractMinimums({ contractMinimums }) {
  return (
    <Text size="small" color="text-weak">
      {contractMinimums.map((minimum, idx) => (
        <React.Fragment key={minimum.season.id}>
          {idx > 0 && ' • '}
          {minimum.duration} {minimum.duration === 1 ? 'yr' : 'yrs'}: <CurrencyFormat
            value={minimum.amount}
            displayType={"text"}
            thousandSeparator={true}
            prefix={"$"}
          />
        </React.Fragment>
      ))}
    </Text>
  );
}

function BidSummary({ bid, idx, pad }) {
  const firstYear = bid.firstSeason?.name ? parseInt(bid.firstSeason.name) : null;
  const lastYear = bid.lastSeason?.name ? parseInt(bid.lastSeason.name) : null;
  const duration = firstYear && lastYear && !isNaN(firstYear) && !isNaN(lastYear)
    ? lastYear - firstYear + 1
    : 1;
  return (
    <Box
      direction="column"
      gap="xxsmall"
      pad={pad}
      background={idx % 2 === 0 ? "white" : "light-1"}
      round="xsmall"
    >
      <Box direction="row" justify="between">
        <Text weight="bold">{bid.team.name}</Text>
        <Text weight="bold">
          <CurrencyFormat
            value={bid.annualAmount}
            displayType={"text"}
            thousandSeparator={true}
            prefix={"$"}
          />
        </Text>
      </Box>
      <Box direction="row" justify="between">
        <Text size="small" color="text-weak">
          {duration} {duration === 1 ? 'season' : 'seasons'}
        </Text>
        <Text size="small" color="text-weak">
          Through {bid.lastSeason?.name || 'Unknown'}
        </Text>
      </Box>
    </Box>
  );
}

// One player row. Memoized so that a row only redraws when its own player data,
// expanded state or settings change. This matters on the bidding page, where
// rows are added in batches as the user scrolls: without it, every batch would
// redraw all the rows already on screen.
const PlayerRow = memo(function PlayerRow({
  player,
  isFirst,
  isExpanded,
  onToggle,
  onSelect,
  position,
  includeBidLink,
  showContractMinimums,
  showAllBids,
  showContractAccordion,
  teamId
}) {
  const bid = player.bids ? player.bids[0] : null;

  // Check if the current team has already bid on this player
  const hasExistingBid = player.hasMyTeamBid || (teamId && player.bids?.some(bid => {
    return String(bid.team.id) === String(teamId);
  }));

  return (
    <Box border={{ side: !isFirst ? "top" : undefined, color: "border", size: "xsmall" }}>
      <Box direction="row" align="center">
        <Box
          flex
          onClick={() => onToggle(player.id)}
          style={{ cursor: 'pointer' }}
        >
          <PlayerLabel player={player} position={position} showContractAccordion={showContractAccordion} />
        </Box>
        {includeBidLink && (
          <Box pad={{ right: "small" }}>
            <Button
              primary={!hasExistingBid && player.bbrefid}
              size="small"
              label={hasExistingBid ? "Bid Placed" : (player.bbrefid ? "Place Bid" : "No Stats")}
              icon={<Currency color={hasExistingBid ? "status-ok" : (player.bbrefid ? "white" : "status-critical")} />}
              disabled={hasExistingBid || !player.bbrefid}
              onClick={() => onSelect(player)}
              tip={hasExistingBid ? "You already have a bid on this player" : (!player.bbrefid ? "Player has no MLB stats - not eligible for bidding" : undefined)}
            />
          </Box>
        )}
      </Box>
      {isExpanded && (
      <Box pad="small" background="light-1" gap="small">
        {showContractAccordion && player.contractMinimums ? (
          <>
            {player.contractMinimums && player.contractMinimums.length > 0 && (
              <Box gap="xxsmall">
                <Text weight="bold">Contract Minimums</Text>
                <ContractMinimums contractMinimums={player.contractMinimums} />
              </Box>
            )}

            {player.bids && player.bids.length > 0 ? (
              <Box gap="xxsmall">
                <Text weight="bold">Current Bids ({player.bids.length})</Text>
                <Box gap="xxsmall">
                  {player.bids.map((bid, idx) => (
                    <BidSummary
                      key={bid.id}
                      bid={bid}
                      idx={idx}
                      pad={{ horizontal: "small", vertical: "xsmall" }}
                    />
                  ))}
                </Box>
              </Box>
            ) : (
              <Box gap="xxsmall">
                <Text weight="bold">Current Bids</Text>
                <Text size="small" color="text-weak">No current bids</Text>
              </Box>
            )}
          </>
        ) : !showContractAccordion && showContractMinimums && player.contractMinimums && (
          <Box gap="xxsmall">
            <Text weight="bold">Contract Minimums</Text>
            <ContractMinimums contractMinimums={player.contractMinimums} />
          </Box>
        )}

        {!showContractAccordion && showAllBids && player.bids && player.bids.length > 0 ? (
          <Box gap="small">
            <Text weight="bold">Current Bids ({player.bids.length})</Text>
            <Box gap="xsmall">
              {player.bids.map((bid, idx) => (
                <BidSummary key={bid.id} bid={bid} idx={idx} pad="small" />
              ))}
            </Box>
          </Box>
        ) : !showContractAccordion && showAllBids ? (
          <Box gap="small">
            <Text weight="bold">Current Bids</Text>
            <Text color="text-weak">No current bids</Text>
          </Box>
        ) : !showContractAccordion && bid ? (
          <Box gap="small">
            <Text weight="bold">Leading Bid</Text>
            <Box gap="xxsmall">
              <Text>
                <CurrencyFormat
                  value={bid.annualAmount}
                  displayType={"text"}
                  thousandSeparator={true}
                  prefix={"$"}
                /> per year
              </Text>
              <Text>Through: {bid.lastSeason.name}</Text>
              <Text>Team: {bid.team.name ?? ""}</Text>
            </Box>
          </Box>
        ) : !showContractAccordion ? (
          <Text color="text-weak">No current bids</Text>
        ) : null}
      </Box>
      )}
    </Box>
  );
});

export default function PositionPlayerStatsTable({
  players,
  position,
  onPlayerSelected,
  includeBidLink,
  includeLeadingBid,
  showContractMinimums = false,
  showAllBids = false,
  defaultExpanded = false,
  showContractAccordion = false,
  teamId
}) {
  // Expanded rows are tracked by player ID, so they stay open as more rows are added
  const [expandedIds, setExpandedIds] = useState(() =>
    defaultExpanded && players.length === 1 ? new Set([players[0].id]) : new Set()
  );

  const onToggle = useCallback((playerId) => {
    setExpandedIds((current) => {
      const next = new Set(current);
      if (next.has(playerId)) {
        next.delete(playerId);
      } else {
        next.add(playerId);
      }
      return next;
    });
  }, []);

  // Keep the row callback the same between renders, even if the parent passes a new
  // onPlayerSelected function each time, so the memoized rows don't redraw
  const onPlayerSelectedRef = useRef(onPlayerSelected);
  onPlayerSelectedRef.current = onPlayerSelected;
  const onSelect = useCallback((player) => onPlayerSelectedRef.current(player), []);

  return (
    <Box round="small" overflow="hidden" border={{ color: "border", size: "xsmall" }}>
      {players.map((player, idx) => (
        <PlayerRow
          key={player.id}
          player={player}
          isFirst={idx === 0}
          isExpanded={expandedIds.has(player.id)}
          onToggle={onToggle}
          onSelect={onSelect}
          position={position}
          includeBidLink={includeBidLink}
          showContractMinimums={showContractMinimums}
          showAllBids={showAllBids}
          showContractAccordion={showContractAccordion}
          teamId={teamId}
        />
      ))}
    </Box>
  );
}
