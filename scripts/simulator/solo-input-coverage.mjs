import assert from 'node:assert/strict';
import { turtleInterface, turtleOverlayInterface, turtleScript } from '../../platform/turtle-native.mjs';
import { buildTurtleLayout, buildTurtleOverlayLayout } from '../../platform/turtle_layout.mjs';
export function soloInputCoverage(clickedRoles, blockers) {
  const commands = [], content = [];
  const blocker = 'Stage2/Overlays/ScrimHit';
  function collect(nodes, parent = '') {
    for (const node of nodes) {
      const path = parent + node.name;
      if (node.kind === 'cursorArea' && path !== blocker) {
        const roles = /\/Hit$|\/(?:Card|Food)Hit\d+$/.test(path) ? content : commands;
        roles.push(path);
      }
      if (node.children) collect(node.children, path + '/');
    }
  }
  collect(buildTurtleLayout(turtleInterface, turtleScript, { friendDuel: false, soloPresentation: true }).controls);
  collect(buildTurtleOverlayLayout(turtleOverlayInterface, { inlineResults: true, soloPresentation: true }).controls);
  const roles = [...commands, ...content].sort();
  assert.deepEqual([...clickedRoles.keys()].sort(), roles, 'Every declared solo input role must receive a real click');
  assert.deepEqual(blockers.map(witness => witness.mode).sort(), ['arena', 'solo_room']);
  assert.ok(blockers.every(witness => witness.rolePath === blocker && Number.isSafeInteger(witness.authoredControlId)));
  return { commands: commands.sort(), content: content.sort(), blockers };
}
