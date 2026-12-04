import assert from 'node:assert/strict';

const queryId = 644;
const setId = 645;
// GIL server integer equality is generic node 14, concrete implementation 370.
const integerEquals = { generic: 14, concrete: 370 };
export const achievementNodeIds = [queryId, setId, 646];

const inputs = node => node.pins.filter(pin => pin.i1?.kind === 3);
const param = (node, index) => inputs(node).find(pin => pin.i1.index === index);
const integer = pin => Number((pin?.value?.bInt ?? pin?.value?.bConcreteValue?.value?.bInt)?.val);

function outputFor(pin) {
  const links = pin?.connects ?? [];
  return links.length === 1 && links[0].connect?.kind === 4 ? links[0] : undefined;
}

function conditionOperand(pin, byIndex, concreteIds) {
  const output = outputFor(pin);
  const local = byIndex.get(output?.id);
  // A named integer signal parameter is lowered to one local assignment and read.
  if (output?.connect.index !== 1 || local?.genericId?.nodeId !== 18 || concreteIds.get(local.nodeIndex) !== 20) {
    return output;
  }
  const writes = [...byIndex.values()].filter(node => {
    if (node.genericId?.nodeId !== 19) return false;
    const target = outputFor(param(node, 0));
    return target?.id === local.nodeIndex && (target.connect.index ?? 0) === 0;
  });
  const [write] = writes;
  return writes.length === 1 && concreteIds.get(write.nodeIndex) === 21
    ? outputFor(param(write, 1))
    : undefined;
}

function matchesCondition(node, byIndex, concreteIds, listener, pinIndex, value) {
  const condition = byIndex.get(outputFor(param(node, 0))?.id);
  if (condition?.genericId?.nodeId !== integerEquals.generic
      || concreteIds.get(condition.nodeIndex) !== integerEquals.concrete) return false;
  const operands = inputs(condition);
  return operands.length === 2 && operands.some((pin, i) => {
    const source = conditionOperand(pin, byIndex, concreteIds);
    const literal = operands[1 - i];
    return source?.id === listener.nodeIndex && source.connect.index === pinIndex
      && (literal.connects?.length ?? 0) === 0 && integer(literal) === value;
  });
}

function reachable(start, target, outgoing) {
  const pending = [start];
  const seen = new Set();
  while (pending.length) {
    const node = pending.pop();
    if (node === target) return true;
    if (seen.has(node)) continue;
    seen.add(node);
    for (const { to } of outgoing.get(node) ?? []) pending.push(to);
  }
  return false;
}

function queryDependencies(node, byIndex) {
  const pending = [outputFor(param(node, 0))?.id];
  const seen = new Set();
  const queries = [];
  while (pending.length) {
    const id = pending.pop();
    if (seen.has(id)) continue;
    seen.add(id);
    const dependency = byIndex.get(id);
    if (!dependency) continue;
    if (dependency.genericId?.nodeId === queryId) {
      queries.push(dependency);
      continue;
    }
    for (const pin of inputs(dependency)) pending.push(outputFor(pin)?.id);
  }
  return queries;
}

export function verifyAchievementReadback(nodes, entries, routes, concreteIds) {
  const byIndex = new Map(nodes.map(node => [node.nodeIndex, node]));
  const incoming = new Map();
  const outgoing = new Map();
  for (const node of nodes) {
    const edges = node.pins.filter(pin => pin.i1?.kind === 2)
      .flatMap(pin => (pin.connects ?? []).map(link => ({ from: node.nodeIndex, to: link.id, output: pin.i1.index ?? 0 })));
    outgoing.set(node.nodeIndex, edges);
    for (const edge of edges) {
      if (!incoming.has(edge.to)) incoming.set(edge.to, []);
      incoming.get(edge.to).push(edge);
    }
  }

  function previous(node, label) {
    const edges = incoming.get(node.nodeIndex) ?? [];
    assert.equal(edges.length, 1, `${label}: expected one incoming execution edge`);
    return { node: byIndex.get(edges[0].from), output: edges[0].output };
  }

  function unique(items, label) {
    assert.equal(items.length, 1, `${label}: expected exactly one node, found ${items.length}`);
    return items[0];
  }

  const used = new Set();
  const bindings = routes.flatMap(({ name, monitorId, slotPin, kindPin }) => {
    const listener = unique(nodes.filter(node => node.genericId?.nodeId === monitorId), `${name} listener`);
    let entry = listener.nodeIndex;
    if (kindPin !== undefined) {
      const guard = unique(nodes.filter(node => outgoing.get(node.nodeIndex).length
        && matchesCondition(node, byIndex, concreteIds, listener, kindPin, 6)), `${name} kind 6 guard`);
      assert.ok(reachable(entry, guard.nodeIndex, outgoing), `${name}: kind 6 guard is unreachable`);
      entry = unique(outgoing.get(guard.nodeIndex).filter(edge => edge.output === 0), `${name} kind 6 true flow`).to;
    }

    return entries.map(({ key, slotIndex, serial }) => {
      const label = `${name} slot ${slotIndex} (${key})`;
      const message = `AUTO_PETS_ACH unlocked_${key} entry=${name} slot=${slotIndex}`;
      const log = unique(nodes.filter(node => node.genericId?.nodeId === 1
        && param(node, 0)?.value?.bString?.val === message), `${label} marker`);
      const setter = previous(log, label).node;
      assert.equal(setter.genericId?.nodeId, setId, `${label}: marker must follow achievement set`);
      const completionGuard = previous(setter, label).node;
      const query = unique(queryDependencies(completionGuard, byIndex), `${label} query`);
      const { node: slotGuard, output } = previous(completionGuard, label);
      assert.equal(output, 0, `${label}: achievement must run on the slot guard true edge`);
      assert.ok(matchesCondition(slotGuard, byIndex, concreteIds, listener, slotPin, slotIndex),
        `${label}: slot guard is not integer equality for the signal parameter and logical slot`);
      assert.ok(reachable(entry, slotGuard.nodeIndex, outgoing), `${label}: slot guard is unreachable from this entry`);

      const queryPin = param(query, 1);
      const setPin = param(setter, 1);
      assert.equal(queryPin?.connects?.length ?? 0, 0, `${label}: query serial must be a literal`);
      assert.equal(setPin?.connects?.length ?? 0, 0, `${label}: set serial must be a literal`);
      const querySerial = integer(queryPin);
      const setSerial = integer(setPin);
      assert.equal(querySerial, serial, `${label}: query serial mismatch`);
      assert.equal(setSerial, serial, `${label}: set serial mismatch`);
      for (const node of [query, setter]) {
        assert.ok(!used.has(node.nodeIndex), `${label}: reused native achievement node`);
        used.add(node.nodeIndex);
      }
      return { entry: name, slotIndex, key, querySerial, setSerial };
    });
  });
  const nativeNodes = nodes.filter(node => achievementNodeIds.includes(node.genericId?.nodeId));
  assert.ok(nativeNodes.every(node => used.has(node.nodeIndex)), 'Unexpected native achievement node outside verified bindings');
  return bindings;
}
