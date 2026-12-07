import React, { useEffect, useState } from "react";
import axios from "axios";
import { Box, Button, Heading, Text } from "grommet";
import { ACTIONS } from "../offseason/OffseasonChecklist";

const BASE = "/api/commissioner/offseasons";

export default function OffseasonsTab() {
  const [data, setData] = useState(null);
  const [detail, setDetail] = useState(null);
  const [selected, setSelected] = useState("");
  const [outgoing, setOutgoing] = useState("");
  const [opensAt, setOpensAt] = useState("");
  const [closesAt, setClosesAt] = useState("");
  const [teamId, setTeamId] = useState("");
  const [contracts, setContracts] = useState([]);
  const [contractId, setContractId] = useState("");
  const [actionType, setActionType] = useState("buyout");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);
  const [loadingDetail, setLoadingDetail] = useState(false);

  async function loadIndex() {
    const response = await axios.get(BASE);
    setData(response.data);
    return response.data;
  }

  async function loadDetail(id) {
    const response = await axios.get(`${BASE}/${id}`);
    setDetail(response.data);
  }

  useEffect(() => {
    loadIndex().catch(e => setError(e.response?.data?.error || e.message));
  }, []);

  useEffect(() => {
    setDetail(null);
    if (!selected) return;
    let canceled = false;
    setLoadingDetail(true);
    axios.get(`${BASE}/${selected}`).then(r => {
      if (!canceled) setDetail(r.data);
    }).catch(e => {
      if (!canceled) setError(e.response?.data?.error || e.message);
    }).finally(() => {
      if (!canceled) setLoadingDetail(false);
    });
    return () => { canceled = true; };
  }, [selected]);

  useEffect(() => {
    setContracts([]);
    setContractId("");
    if (!teamId) return;
    let canceled = false;
    axios.get(`${BASE}/contracts`, { params: { team_id: teamId } }).then(r => {
      if (!canceled) setContracts(r.data);
    }).catch(e => {
      if (!canceled) setError(e.response?.data?.error || e.message);
    });
    return () => { canceled = true; };
  }, [teamId]);

  async function change(operation, refreshDetail = true) {
    setBusy(true);
    setError("");
    try {
      await operation();
      await loadIndex();
      if (selected && refreshDetail) await loadDetail(selected);
    } catch (e) {
      setError(e.response?.data?.error || e.message);
    } finally {
      setBusy(false);
    }
  }

  const outgoingSeason = data?.seasons.find(s => String(s.id) === outgoing);
  const incomingSeason = data?.seasons.find(s => s.id === outgoingSeason?.next_season_id);

  return <Box gap="medium">
    <Heading level={2} margin="none">Offseason checklists</Heading>
    {error && <Text role="alert" color="status-critical">{error}</Text>}
    {!data ? <Text>Loading offseason configuration…</Text> : <>
      <Box border pad="medium" gap="small">
        <Heading level={3} margin="none">Create offseason</Heading>
        <label>Outgoing season <select value={outgoing} disabled={busy} onChange={e => setOutgoing(e.target.value)}>
          <option value="">Select linked season</option>
          {data.seasons.filter(s => s.next_season_id).map(s => <option key={s.id} value={s.id}>{s.name}</option>)}
        </select></label>
        <Text>Incoming season: {incomingSeason?.name || "Not selected"}</Text>
        <label>Opens at (your local time) <input type="datetime-local" value={opensAt} onChange={e => setOpensAt(e.target.value)} /></label>
        <label>Closes at (your local time) <input type="datetime-local" value={closesAt} onChange={e => setClosesAt(e.target.value)} /></label>
        <Button label="Create draft" disabled={busy || !incomingSeason || !opensAt || !closesAt || closesAt <= opensAt}
          onClick={() => change(async () => {
            const r = await axios.post(BASE, { offseason: {
              outgoing_season_id: outgoingSeason.id, incoming_season_id: incomingSeason.id,
              opens_at: new Date(opensAt).toISOString(), closes_at: new Date(closesAt).toISOString()
            } });
            setSelected(String(r.data.id));
          }, false)} />
      </Box>
      <label>Manage offseason <select value={selected} disabled={busy} onChange={e => setSelected(e.target.value)}>
        <option value="">Select an offseason</option>
        {data.offseasons.map(o => <option key={o.id} value={o.id}>{o.outgoing_season_name} → {o.incoming_season_name} ({o.status})</option>)}
      </select></label>
      {loadingDetail && <Text>Loading checklist…</Text>}
      {detail && <>
        <Text weight="bold">{detail.status} · {detail.submitted_team_count} of {detail.teams.length} teams submitted</Text>
        <Text>Deadline: {new Date(detail.closes_at).toLocaleString()}</Text>
        {detail.status === "draft" && <Box border pad="medium" gap="small">
          <Heading level={3} margin="none">Approve eligible options</Heading>
          <Text>Confirm eligibility against the league rules before adding an action. Options are locked when the checklist opens.</Text>
          <label>Team <select value={teamId} disabled={busy} onChange={e => setTeamId(e.target.value)}>
            <option value="">Select team</option>
            {data.teams.map(t => <option key={t.id} value={t.id}>{t.name}</option>)}
          </select></label>
          <label>Contract <select value={contractId} disabled={!teamId || busy} onChange={e => setContractId(e.target.value)}>
            <option value="">Select contract</option>
            {contracts.map(c => <option key={c.id} value={c.id}>{c.player_name} — #{c.id} ({c.first_season} to {c.last_season}{c.summer ? ", summer" : ""}{c.active ? "" : ", inactive"})</option>)}
          </select></label>
          <label>Action <select value={actionType} disabled={busy} onChange={e => setActionType(e.target.value)}>
            {Object.entries(ACTIONS).map(([id, label]) => <option key={id} value={id}>{label}</option>)}
          </select></label>
          <Button label="Approve option" disabled={busy || !contractId} onClick={() => change(() => axios.post(`${BASE}/${selected}/options`, { contract_id: contractId, action_type: actionType }))} />
          {detail.options.filter(o => !teamId || String(o.team_id) === teamId).map(o =>
            <Box key={o.id} direction="row" align="center" justify="between" gap="small">
              <Text>{o.contract_snapshot.player_name} — {ACTIONS[o.action_type]}</Text>
              <Button label="Remove" disabled={busy} onClick={() => change(() => axios.delete(`${BASE}/${selected}/options/${o.id}`))} />
            </Box>
          )}
          <Button primary label="Publish checklist" disabled={busy} onClick={() => {
            if (window.confirm("Publish approved options? Options cannot be changed after publishing.")) change(() => axios.patch(`${BASE}/${selected}/status`, { status: "open" }));
          }} />
        </Box>}
        {detail.status === "open" && <Button label="Close submissions" disabled={busy} onClick={() => {
          if (window.confirm("Close this checklist to further submissions?")) change(() => axios.patch(`${BASE}/${selected}/status`, { status: "closed" }));
        }} />}
        <Heading level={3}>Team submissions</Heading>
        <Button label="Refresh" disabled={busy} onClick={() => change(async () => {})} />
        {detail.teams.map(team => <Box key={team.id} border pad="small" gap="small">
          <Text weight="bold">{team.name} — {team.current ? "Submitted" : team.latest ? "Draft only" : "Not started"}</Text>
          {team.current && <>
            <Text>Version {team.current.version} · {new Date(team.current.submitted_at).toLocaleString()}</Text>
            {team.current.options.map(o => <Text key={o.id}>{ACTIONS[o.action_type]}: {o.contract_snapshot.player_name}</Text>)}
            {team.current.feedback && <Text>Feedback: {team.current.feedback}</Text>}
          </>}
          {team.history.length > 0 && <details><summary>Submitted history ({team.history.filter(v => v.status === "submitted").length})</summary>
            {team.history.filter(v => v.status === "submitted").map(v => <div key={v.id}>
              <strong>Version {v.version} · {new Date(v.submitted_at).toLocaleString()}</strong>
              <ul>{v.options.map(o => <li key={o.id}>{ACTIONS[o.action_type]}: {o.contract_snapshot.player_name}</li>)}</ul>
              {v.feedback && <p>{v.feedback}</p>}
            </div>)}
          </details>}
        </Box>)}
      </>}
    </>}
  </Box>;
}
