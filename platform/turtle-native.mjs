import assert from 'node:assert/strict';
import fs from 'node:fs';
import { compactLua } from './turtle-lua-compact.mjs';
import {
  buildTurtleLayout,
  buildTurtleOverlayLayout,
  buildTurtleSoloLayout,
  countLayoutMetrics,
  MAX_DIRECT_CHILDREN,
  OVERLAY_WIDGET_BUDGET_CAP,
  serializeTurtleSoloProjection,
  SOLO_WIDGET_BUDGET_CAP,
  TOTAL_WIDGET_BUDGET_CAP,
  WIDGET_BUDGET_CAP,
} from './turtle_layout.mjs';
export {
  turtleOnlineGraphs,
  turtleGraphNames,
  turtleSoloGraphNames,
  turtleFriendGraphNames,
  turtleStageVariables,
  turtlePlayerVariables,
  turtleSoloStageVariables,
  turtleSoloPlayerVariables,
  turtleSignals,
  turtleSoloSignals,
  achievementConfig,
} from './turtle_online_graphs.mjs';

export const turtleInterface = 'AutoPetsTurtleV3';
export const turtleOverlayInterface = 'AutoPetsTurtleV3Overlay';
export const turtleScript = 'auto_pets_turtle_v3';
export const turtleSeed = 7;

export const engineAndStateModules = [
  'autopets.rng',
  'autopets.data',
  'autopets.animal_ability',
  'autopets.release_data',
  'autopets.battle_receipt',
  'autopets.battle',
  'autopets.turtle.constants',
  'autopets.turtle.board',
  'autopets.turtle.state',
  'autopets.turtle.perks',
  'autopets.turtle.queue',
  'autopets.turtle.tokens',
  'autopets.turtle.foods',
  'autopets.turtle.tiers.t1',
  'autopets.turtle.tiers.t2',
  'autopets.turtle.tiers.t3',
  'autopets.turtle.tiers.t4',
  'autopets.turtle.tiers.t5',
  'autopets.turtle.tiers.t6',
  'autopets.turtle.catalog',
  'autopets.turtle.shop',
  'autopets.turtle.engine',
  'autopets.turtle.bot',
  'autopets.turtle.run',
  'autopets.turtle.multiplayer',
  'turtle_petpedia',
  'turtle_shop_viewmodel',
  'turtle_shop_controller',
  'turtle_battle_controller',
  'turtle_session_adapter',
  'turtle_team_name',
  'turtle_client_state',
];

// Friend 1v1 uses the legacy wire resolver and server catalog descriptions.
const friendEngineModules = new Set([
  'autopets.animal_ability', 'autopets.release_data', 'autopets.battle_receipt', 'autopets.battle',
]);
export const soloEngineAndStateModules = engineAndStateModules.filter(name => !friendEngineModules.has(name));

export const artModules = [
  'autopets.audio_catalog',
  'autopets.juice',
  'autopets.art_palette',
  'autopets.art_turtle_t1_t3',
  'autopets.art_turtle_t4_t6',
  'autopets.art_turtle_items',
  'autopets.art_turtle',
  'turtle_portrait_renderer',
];

const sharedUiModules = [
  'turtle_achievements',
  'turtle_ui_viewport',
  'turtle_ui_common',
  'turtle_ui_markers',
  'turtle_shop_juice',
  'turtle_ui_formation',
  'turtle_ui_results',
  'turtle_ui_shop',
  'turtle_ui_playback',
  'turtle_ui_battle',
  'turtle_ui_overlays',
];

export const soloUiModules = [...sharedUiModules, 'turtle_ui_single_root', 'turtle_ui_shop_tooltip', 'turtle_ui_battle_corners'];

export const uiModules = [
  'turtle_online_bridge',
  ...sharedUiModules,
  'turtle_ui_online',
];

export const soloClientModules = [
  'turtle_petpedia',
  'turtle_shop_viewmodel',
  'turtle_shop_controller',
  'turtle_battle_controller',
  'turtle_session_adapter',
  'turtle_team_name',
  'turtle_client_state',
  ...soloUiModules,
];

export const clientModules = [
  'turtle_petpedia',
  'turtle_shop_viewmodel',
  'turtle_shop_controller',
  'turtle_battle_controller',
  'turtle_session_adapter',
  'turtle_team_name',
  'turtle_client_state',
  ...uiModules,
];

// Backward-compatible list of all core Turtle Pack modules
export const turtleModules = [
  'autopets.rng',
  'autopets.audio_catalog',
  'autopets.juice',
  'autopets.art_palette',
  'autopets.art_turtle_t1_t3',
  'autopets.art_turtle_t4_t6',
  'autopets.art_turtle_items',
  'autopets.art_turtle',
  'autopets.turtle.constants',
  'autopets.turtle.board',
  'autopets.turtle.state',
  'autopets.turtle.perks',
  'autopets.turtle.queue',
  'autopets.turtle.tokens',
  'autopets.turtle.foods',
  'autopets.turtle.tiers.t1',
  'autopets.turtle.tiers.t2',
  'autopets.turtle.tiers.t3',
  'autopets.turtle.tiers.t4',
  'autopets.turtle.tiers.t5',
  'autopets.turtle.tiers.t6',
  'autopets.turtle.catalog',
  'autopets.turtle.shop',
  'autopets.turtle.engine',
  'autopets.turtle.bot',
  'autopets.turtle.run',
  'autopets.turtle.multiplayer',
];

export function resolveFriendDuel({ friendDuel, buildProfile, formal } = {}) {
  if (typeof friendDuel === 'boolean') return friendDuel;
  if (buildProfile === 'delivery' || buildProfile === 'with-friend' || buildProfile === 'turtle-v4-delivery') return true;
  if (buildProfile === 'formal' || buildProfile === 'solo' || buildProfile === 'turtle-v4-solo' || formal === true) return false;
  return false;
}

function resolveModuleFile(name) {
  if (name.startsWith('autopets.')) {
    return `../src/${name.replaceAll('.', '/')}.lua`;
  }
  return `./${name}.lua`;
}

function readLuaSource(relativePath, friendDuel) {
  const source = fs.readFileSync(new URL(relativePath, import.meta.url), 'utf8').replace(/\r\n/g, '\n');
  // The scene checker reads native Lua signal calls statically, including unreachable branches.
  return source
    .replace(/^[ \t]*-- BEGIN FRIEND DUEL\n([\s\S]*?)^[ \t]*-- END FRIEND DUEL\n/gmu,
      (_, friendCode) => friendDuel ? friendCode : '')
    .replace(/^[ \t]*-- BEGIN DIAGNOSTIC DUEL\n([\s\S]*?)^[ \t]*-- END DIAGNOSTIC DUEL\n/gmu,
      (_, diagnosticCode) => friendDuel ? diagnosticCode : '')
    .replace(/^[ \t]*-- BEGIN SOLO SINGLE ROOT\n([\s\S]*?)^[ \t]*-- END SOLO SINGLE ROOT\n/gmu,
      (_, soloCode) => friendDuel ? '' : soloCode)
    .replace(/^[ \t]*-- BEGIN LEGACY OVERLAY\n([\s\S]*?)^[ \t]*-- END LEGACY OVERLAY\n/gmu,
      (_, overlayCode) => friendDuel ? overlayCode : '');
}

function rewriteRequires(source, relativePath, parse, validModules, loaderName) {
  const references = [];
  parse(source, {
    luaVersion: '5.3', ranges: true, scope: true, comments: false,
    onCreateNode(node) {
      if (['CallExpression', 'StringCallExpression', 'TableCallExpression'].includes(node.type)
        && node.base?.name === 'require' && !node.base.isLocal) {
        const literal = node.type === 'CallExpression' ? node.arguments[0] : node.argument;
        if (literal?.type === 'StringLiteral') {
          const moduleName = literal.raw.slice(1, -1);
          assert.ok(validModules.has(moduleName), `Unknown Turtle module ${moduleName} in ${relativePath}`);
        }
        references.push(node.base.range);
        return;
      }
      if (node.type === 'CallExpression' && node.base?.name === 'pcall' && !node.base.isLocal) {
        const first = node.arguments[0];
        if (first?.type === 'Identifier' && first.name === 'require' && !first.isLocal) {
          references.push(first.range);
        }
      }
    },
  });
  for (const [start, end] of references.sort(([left], [right]) => right - left)) {
    source = source.slice(0, start) + loaderName + source.slice(end);
  }
  return source;
}

function compactAndVerifyLua(source, parse, opts) {
  const compact = compactLua(source, opts);
  parse(compact, { luaVersion: '5.3' });
  return compact;
}

function buildPackageScript(moduleList, validSet, parse, preamble, epilogue, { friendDuel = false } = {}) {
  const factories = moduleList.map(name => {
    const rel = resolveModuleFile(name);
    const raw = readLuaSource(rel, friendDuel);
    const converted = rewriteRequires(raw, rel, parse, validSet, '_L');
    const compact = compactAndVerifyLua(converted, parse, { pinned: ['_L'] });
    return `factories[${JSON.stringify(name)}] = function()\n${compact}\nend`;
  });
  const source = [
    preamble,
    ...factories,
    epilogue,
  ].join('\n\n') + '\n';
  parse(source, { luaVersion: '5.3' });
  return source;
}

export function turtleLayout(opts = {}) {
  return turtleLayouts(opts).primary;
}

export function turtleOverlayLayout() {
  return buildTurtleOverlayLayout(turtleOverlayInterface);
}

export function turtleLayouts(opts = {}) {
  if (resolveFriendDuel(opts)) {
    return {
      primary: buildTurtleLayout(turtleInterface, turtleScript, { friendDuel: true }),
      overlay: turtleOverlayLayout(),
    };
  }
  const { layout, projection } = buildTurtleSoloLayout(turtleInterface, turtleScript);
  return { primary: layout, projection };
}

export function bundleTurtlePackages(parse, buildStartupLog, opts = {}) {
  const friendDuel = resolveFriendDuel(opts);
  const projection = friendDuel ? undefined : opts.projection ?? turtleLayouts({ friendDuel }).projection;
  const activeEngineModules = friendDuel ? engineAndStateModules : soloEngineAndStateModules;
  const activeUiModules = friendDuel ? uiModules : soloUiModules;
  const artSet = new Set(artModules);
  const engineStateSet = new Set([...activeEngineModules, ...artModules]);
  const allSet = new Set([...activeEngineModules, ...artModules, ...activeUiModules]);

  // 1. Art + parent-container portrait renderer package (dedicated 320KB budget for 32-40L art)
  const artPkgSource = buildPackageScript(
    artModules,
    artSet,
    parse,
    [
      '-- Turtle Pack v4 native library package: 106-asset art + parent-container portrait renderer',
      'local factories, loaded, loading = {}, {}, {}',
      'local function _L(name)',
      '    if loaded[name] == nil then',
      '        assert(not loading[name], "cyclic AutoPets art dependency: " .. tostring(name))',
      '        loading[name] = true',
      '        loaded[name] = assert(factories[name], "unknown art module: " .. tostring(name))()',
      '        loading[name] = nil',
      '    end',
      '    return loaded[name]',
      'end',
    ].join('\n'),
    'return { load = _L, has = function(name) return factories[name] ~= nil end }',
    { friendDuel },
  );

  // 2. Engine + Juice + T01 Client State Machine (same script => 0 cross-script method warnings)
  const enginePkgSource = buildPackageScript(
    activeEngineModules,
    engineStateSet,
    parse,
    [
      '-- Turtle Pack v4 native library package: authoritative engine + juice + T01 client state',
      'local art_pkg = require("turtle_art_pkg")',
      'local factories, loaded, loading = {}, {}, {}',
      'local function _L(name)',
      '    if loaded[name] ~= nil then return loaded[name] end',
      '    if factories[name] ~= nil then',
      '        assert(not loading[name], "cyclic AutoPets engine dependency: " .. tostring(name))',
      '        loading[name] = true',
      '        loaded[name] = factories[name]()',
      '        loading[name] = nil',
      '        return loaded[name]',
      '    end',
      '    if art_pkg.has(name) then return art_pkg.load(name) end',
      '    error("unknown engine/state module: " .. tostring(name))',
      'end',
    ].join('\n'),
    [
      'local function wrap_client(raw)',
      '    local api = { raw = raw }',
      '    local mt = getmetatable(raw)',
      '    if type(mt) == "table" then',
      '        for k, fn in pairs(mt) do',
      '            if type(fn) == "function" then',
      '                api[k] = function(...) return fn(raw, ...) end',
      '            end',
      '        end',
      '    end',
      '    return api',
      'end',
      'return {',
      '    load = _L,',
      '    has = function(name) return factories[name] ~= nil end,',
      '    create_client = function(opts) return wrap_client(_L("turtle_client_state").new(opts)) end,',
      '}',
    ].join('\n'),
    { friendDuel },
  );

  // 3. UI renderers package (Direction B + Scheme A/C)
  const clientPkgSource = buildPackageScript(
    activeUiModules,
    allSet,
    parse,
    [
      '-- Turtle Pack v4 native library package: T03 native UI renderers',
      'local engine_pkg = require("turtle_engine_pkg")',
      'local art_pkg = require("turtle_art_pkg")',
      'local factories, loaded, loading = {}, {}, {}',
      'local function _L(name)',
      '    if loaded[name] ~= nil then return loaded[name] end',
      '    if factories[name] ~= nil then',
      '        assert(not loading[name], "cyclic AutoPets UI dependency: " .. tostring(name))',
      '        loading[name] = true',
      '        loaded[name] = factories[name]()',
      '        loading[name] = nil',
      '        return loaded[name]',
      '    end',
      '    if engine_pkg.has(name) then return engine_pkg.load(name) end',
      '    if art_pkg.has(name) then return art_pkg.load(name) end',
      '    error("unknown Turtle Pack module: " .. tostring(name))',
      'end',
    ].join('\n'),
    [
      'return {',
      '    load = _L,',
      '    engine = engine_pkg,',
      `    friend_duel = ${friendDuel ? 'true' : 'false'},`,
      '    art = art_pkg,',
      ...(friendDuel ? ['    online_bridge = _L("turtle_online_bridge"),'] : []),
      '    achievements = _L("turtle_achievements"),',
      '    create_client = engine_pkg.create_client,',
      '    client_state = _L("turtle_client_state"),',
      '    ui_common = _L("turtle_ui_common"),',
      '    ui_shop = _L("turtle_ui_shop"),',
      '    ui_battle = _L("turtle_ui_battle"),',
      '    ui_overlays = _L("turtle_ui_overlays"),',
      ...(!friendDuel ? [
        '    ui_single_root = _L("turtle_ui_single_root"),',
        `    solo_projection = ${serializeTurtleSoloProjection(projection)},`,
      ] : []),
      ...(friendDuel ? ['    ui_online = _L("turtle_ui_online"),'] : []),
      '}',
    ].join('\n'),
    { friendDuel },
  );

  let entrySource = compactAndVerifyLua(readLuaSource('./turtle_ui.lua', friendDuel), parse, { pinned: ['app'] });
  if (buildStartupLog) {
    const start = 'function OnStart()';
    assert.equal(entrySource.split(start).length, 2, 'Expected one Turtle client startup');
    entrySource = entrySource.replace(start, `${start}\n    print(${JSON.stringify(buildStartupLog)})`);
  }
  parse(entrySource, { luaVersion: '5.3' });

  const libraryScripts = [
    { name: 'turtle_art_pkg', source: artPkgSource },
    { name: 'turtle_engine_pkg', source: enginePkgSource },
    { name: 'turtle_client_pkg', source: clientPkgSource },
  ];

  for (const s of [...libraryScripts, { name: turtleScript, source: entrySource }]) {
    const bytes = Buffer.byteLength(s.source, 'utf8');
    assert.ok(bytes <= 320_000, `Script ${s.name} exceeds 320KB v4 budget (${bytes} B)`);
  }

  return { libraryScripts, entrySource };
}

export function nativeTurtle(parse, { friendDuel, buildProfile, formal, buildStartupLog } = {}) {
  const enableFriendDuel = resolveFriendDuel({ friendDuel, buildProfile, formal });
  const { primary: layout, overlay: overlayLayout, projection } = turtleLayouts({ friendDuel: enableFriendDuel });
  const layoutMetrics = countLayoutMetrics(layout);
  const overlayLayoutMetrics = overlayLayout ? countLayoutMetrics(overlayLayout) : { total: 0, maxChildren: 0 };
  const totalControlCount = layoutMetrics.total + overlayLayoutMetrics.total;
  const maxChildren = Math.max(layoutMetrics.maxChildren, overlayLayoutMetrics.maxChildren);
  const controlCap = enableFriendDuel ? WIDGET_BUDGET_CAP : SOLO_WIDGET_BUDGET_CAP;
  assert.ok(layoutMetrics.total <= controlCap, `Primary layout exceeds ${controlCap} control budget (${layoutMetrics.total})`);
  if (overlayLayout) {
    assert.ok(overlayLayoutMetrics.total <= OVERLAY_WIDGET_BUDGET_CAP, `Overlay layout exceeds ${OVERLAY_WIDGET_BUDGET_CAP} control budget (${overlayLayoutMetrics.total})`);
    assert.ok(totalControlCount <= TOTAL_WIDGET_BUDGET_CAP, `Combined two-group layout exceeds ${TOTAL_WIDGET_BUDGET_CAP} control budget (${totalControlCount})`);
  }
  assert.ok(maxChildren <= MAX_DIRECT_CHILDREN, `Container exceeds ${MAX_DIRECT_CHILDREN} child budget (${maxChildren})`);
  const { libraryScripts, entrySource } = bundleTurtlePackages(parse, buildStartupLog, { friendDuel: enableFriendDuel, projection });
  const totalLuaBytes = [...libraryScripts, { source: entrySource }]
    .reduce((sum, item) => sum + Buffer.byteLength(item.source, 'utf8'), 0);
  assert.ok(totalLuaBytes <= 800_000, `Total multi-script Lua exceeds 800KB budget (${totalLuaBytes} B)`);
  return {
    interface: turtleInterface,
    ...(overlayLayout && { overlayInterface: turtleOverlayInterface, overlayLayout }),
    script: turtleScript,
    seed: turtleSeed,
    friendDuel: enableFriendDuel,
    modules: [...turtleModules],
    clientModules: [...(enableFriendDuel ? clientModules : soloClientModules)],
    layout,
    projection,
    layoutMetrics,
    overlayLayoutMetrics,
    totalControlCount,
    maxChildren,
    libraryScripts,
    source: entrySource,
  };
}
