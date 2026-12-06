import assert from 'node:assert/strict';
import { test } from 'node:test';
import { verifyAchievementReadback } from './achievement-readback.mjs';

const entries = [
  { key: 'first_clash', slotIndex: 1, serial: 2 },
  { key: 'growing_pal', slotIndex: 2, serial: 3 },
];
const direct = { name: 'AP_AchievementUnlock', monitorId: 800001, slotPin: 3 };
const auth = { name: 'AP_AuthAction', monitorId: 800002, kindPin: 6, slotPin: 7 };
const literal = (index, val) => ({ i1: { kind: 3, index }, value: { bInt: { val } } });
const input = (index, node, output = 0) => ({
  i1: { kind: 3, index }, connects: [{ id: node.nodeIndex, connect: { kind: 4, index: output } }],
});

function fixture(route) {
  const nodes = [];
  const queries = [];
  const setters = [];
  const checks = [];
  const concreteIds = new Map();
  function add(nodeId, ...pins) {
    const node = { genericId: { nodeId }, nodeIndex: nodes.length + 1, pins };
    nodes.push(node);
    concreteIds.set(node.nodeIndex, nodeId);
    return node;
  }
  function link(from, to, index = 0) {
    from.pins.push({ i1: { kind: 2, index }, connects: [{ id: to.nodeIndex, connect: { kind: 1, index: 0 } }] });
  }
  const listener = add(route.monitorId);
  let previous = listener;
  function check(signalPin, value) {
    const equal = add(14, input(0, listener, signalPin), literal(1, value));
    concreteIds.set(equal.nodeIndex, 370);
    const branch = add(902, input(0, equal));
    checks.push({ equal, branch });
    link(previous, branch, previous === listener || (route.kindPin !== undefined && previous === kindGuard) ? 0 : 1);
    previous = branch;
    return branch;
  }
  const kindGuard = route.kindPin === undefined ? undefined : check(route.kindPin, 6);
  for (const { key, slotIndex, serial } of entries) {
    const slot = check(route.slotPin, slotIndex);
    const query = add(644, literal(1, serial));
    const notCompleted = add(903, input(0, query));
    const guard = add(902, input(0, notCompleted));
    const setter = add(645, literal(1, serial));
    const marker = add(1, {
      i1: { kind: 3, index: 0 },
      value: { bString: { val: `AUTO_PETS_ACH unlocked_${key} entry=${route.name} slot=${slotIndex}` } },
    });
    link(slot, guard);
    link(guard, setter);
    link(setter, marker);
    queries.push(query);
    setters.push(setter);
  }
  return { nodes, queries, setters, checks, concreteIds };
}

for (const route of [direct, auth]) {
  test(`${route.name}: checks each logical slot after decoding`, () => {
    const { nodes, concreteIds } = fixture(route);
    assert.deepEqual(verifyAchievementReadback(nodes, entries, [route], concreteIds), entries.map(({ key, slotIndex, serial }) => ({
      entry: route.name, slotIndex, key, querySerial: serial, setSerial: serial,
    })));
  });
}

for (const [route, list, operation] of [[direct, 'queries', 'query'], [auth, 'setters', 'set']]) {
  test(`${route.name}: rejects swapped ${operation} serials with the same multiset`, () => {
    const sample = fixture(route);
    const pins = sample[list].map(node => node.pins.find(pin => pin.i1.kind === 3 && pin.i1.index === 1));
    const before = pins.map(pin => pin.value.bInt.val).sort();
    [pins[0].value.bInt.val, pins[1].value.bInt.val] = [pins[1].value.bInt.val, pins[0].value.bInt.val];
    assert.deepEqual(pins.map(pin => pin.value.bInt.val).sort(), before);
    assert.throws(() => verifyAchievementReadback(sample.nodes, entries, [route], sample.concreteIds),
      new RegExp(`${route.name} slot 1 .* ${operation} serial mismatch`, 'u'));
  });
}

for (const [route, expression, error] of [
  [direct, 'slotIndex !== 1', /slot 1 .*slot guard is not integer equality/u],
  [auth, 'kind !== 6', /AP_AuthAction kind 6 guard/u],
]) {
  test(`${route.name}: rejects ${expression} with unchanged comparison operands`, () => {
    const { nodes, concreteIds, checks: [{ equal, branch }] } = fixture(route);
    const verify = () => verifyAchievementReadback(nodes, entries, [route], concreteIds);
    const operands = structuredClone(equal.pins);

    // An inconsistent concrete operation must fail even with the generic equality ID and both original pins.
    concreteIds.set(equal.nodeIndex, 229);
    assert.throws(verify, error);
    concreteIds.set(equal.nodeIndex, 370);
    equal.genericId.nodeId = 229;
    assert.throws(verify, error);
    equal.genericId.nodeId = 14;

    // The compiler lowers !== to boolean negation of the same integer equality.
    const negation = { genericId: { nodeId: 229 }, nodeIndex: nodes.length + 1, pins: [input(0, equal)] };
    nodes.push(negation);
    concreteIds.set(negation.nodeIndex, 229);
    branch.pins[0] = input(0, negation);
    assert.deepEqual(equal.pins, operands);
    assert.throws(verify, error);
  });
}
