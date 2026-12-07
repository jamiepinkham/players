import React, { useEffect, useState } from "react";
import { useMutation, useQuery } from "graphql-hooks";
import { Box, Button, CheckBox, Heading, Text, TextArea } from "grommet";
import { useAuth } from "../../hooks/use_auth";

const QUERY = `
  query OffseasonChecklists {
    offseasonChecklists {
      id outgoingSeasonName incomingSeasonName status acceptingSubmissions opensAt closesAt
      options { id contractId actionType contractSnapshot }
      latestSubmission { version status feedback offseasonOptions { id } }
      currentSubmission { version submittedAt }
    }
  }
`;
const SAVE = `
  mutation SaveOffseasonSubmission($input: SaveOffseasonSubmissionMutationInput!) {
    saveOffseasonSubmission(input: $input) { submission { version status } errors }
  }
`;
export const ACTIONS = {
  buyout: "Contract buyouts", promote: "Summer promotions", renew: "Contract renewals",
  franchise: "Franchise free agents", drop: "Summer drops"
};

function ChecklistForm({ checklist, refresh }) {
  const latest = checklist.latestSubmission;
  const [selected, setSelected] = useState(latest?.offseasonOptions.map(o => o.id) || []);
  const [feedback, setFeedback] = useState(latest?.feedback || "");
  const [message, setMessage] = useState("");
  const [error, setError] = useState("");
  const [saving, setSaving] = useState(false);
  const [save] = useMutation(SAVE);

  async function handleSave(submit) {
    setError("");
    setMessage("");
    if (submit && !window.confirm("Submit these offseason decisions for commissioner review?")) return;
    setSaving(true);
    try {
      const result = await save({ variables: { input: {
        offseasonId: checklist.id, optionIds: selected, feedback,
        expectedVersion: latest?.version || 0, submit
      } } });
      const payload = result.data?.saveOffseasonSubmission;
      if (!payload?.submission || payload.errors?.length) {
        throw new Error(payload?.errors?.join(", ") || result.error?.graphQLErrors?.map(e => e.message).join(", ") || "Unable to save checklist.");
      }
      setMessage(submit ? "Checklist submitted for commissioner review." : "Draft saved.");
      await refresh();
    } catch (err) {
      setError(err.message);
    } finally {
      setSaving(false);
    }
  }

  const editable = checklist.acceptingSubmissions && !saving;
  return (
    <Box gap="medium">
      <Text>Deadline: {new Date(checklist.closesAt).toLocaleString()}</Text>
      {latest?.status === "draft" && <Text>Draft version {latest.version} saved.</Text>}
      {checklist.currentSubmission && <Text color="status-ok">Submitted version {checklist.currentSubmission.version}. Saving a draft will not replace it until you submit again.</Text>}
      {!checklist.acceptingSubmissions && <Text weight="bold">Submissions are not currently open.</Text>}
      {Object.entries(ACTIONS).map(([type, label]) => (
        <Box key={type} border={{ color: "border", side: "bottom" }} pad={{ bottom: "medium" }} gap="small">
          <Heading level={3} margin="none">{label}</Heading>
          {checklist.options.filter(o => o.actionType === type).length === 0 && <Text color="dark-4">No options available.</Text>}
          {checklist.options.filter(o => o.actionType === type).map(option => {
            const snapshot = option.contractSnapshot;
            const conflict = checklist.options.some(o => o.contractId === option.contractId && o.id !== option.id && selected.includes(o.id));
            return <CheckBox key={option.id}
              label={snapshot.player_name + " — " + (snapshot.amount == null ? "Salary unavailable" : "$" + Number(snapshot.amount).toLocaleString())}
              checked={selected.includes(option.id)}
              disabled={!editable || conflict}
              onChange={event => setSelected(previous => event.target.checked ? [...previous, option.id] : previous.filter(id => id !== option.id))}
            />;
          })}
        </Box>
      ))}
      <label htmlFor="offseason-feedback">League feedback (optional)</label>
      <TextArea id="offseason-feedback" value={feedback} onChange={e => setFeedback(e.target.value)} disabled={!editable} maxLength={10000} />
      <Text>{selected.length} action(s) selected. Submitting does not change contracts.</Text>
      {error && <Text role="alert" color="status-critical">{error}</Text>}
      {message && <Text role="status" color="status-ok">{message}</Text>}
      <Box direction="row" gap="small" wrap>
        <Button label="Save draft" disabled={!editable} onClick={() => handleSave(false)} />
        <Button primary label="Submit checklist" disabled={!editable} onClick={() => handleSave(true)} />
        <Button label="Reload" disabled={saving} onClick={refresh} />
      </Box>
    </Box>
  );
}

export default function OffseasonChecklist() {
  const { teamId } = useAuth();
  const { data, loading, error, refetch } = useQuery(QUERY, { skip: !teamId, skipCache: true });
  const [seasonId, setSeasonId] = useState("");
  const checklists = data?.offseasonChecklists || [];
  const checklist = checklists.find(c => c.id === seasonId) || checklists[0];
  return <Box pad="medium" gap="medium" width={{ max: "900px" }} alignSelf="center">
    <Heading level={2} margin="none">Offseason checklist</Heading>
    {!teamId ? <Text>You must be assigned to a team.</Text> :
      loading && !data ? <Text>Loading…</Text> :
      error ? <Text role="alert" color="status-critical">Unable to load your offseason checklists.</Text> :
      !checklist ? <Text>There is no published offseason checklist yet.</Text> :
      <>
        <label htmlFor="offseason-season">Offseason</label>
        <select id="offseason-season" value={checklist.id} onChange={e => setSeasonId(e.target.value)}>
          {checklists.map(o => <option key={o.id} value={o.id}>{o.outgoingSeasonName} → {o.incomingSeasonName}</option>)}
        </select>
        <ChecklistForm key={`${checklist.id}:${checklist.latestSubmission?.version || 0}`} checklist={checklist} refresh={refetch} />
      </>}
  </Box>;
}
