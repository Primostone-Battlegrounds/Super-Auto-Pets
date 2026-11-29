import assert from 'node:assert/strict';
import fs from 'node:fs';
import { group, image, label, pigment, portrait, portraitLayers, textHeight } from './m1-ui.mjs';

export const turtleInterface = 'AutoPetsTurtleV3';
export const turtleScript = 'auto_pets_turtle_v3';
export const turtleSeed = 7;

export const turtleModules = [
  'autopets.rng',
  'autopets.juice',
  'autopets.art_palette',
  'autopets.art_turtle_t1_t3',
  'autopets.art_turtle_t4_t6',
  'autopets.art_turtle_items',
  'autopets.art_turtle',
  'autopets.turtle.constants',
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

function modulePath(name) {
  return `../src/${name.replaceAll('.', '/')}.lua`;
}

function actionButton(name, position, size, title, primary = false) {
  const fill = primary ? pigment.primary : pigment.chip;
  const edge = primary ? pigment.primaryEdge : pigment.secondaryEdge;
  const fontSize = primary ? 22 : 18;
  const h = Math.max(size[1] - 8, textHeight(fontSize));
  return group(name, position, size, [
    image('Rim', [0, 0], size, edge, { image: 106053 }),
    image('Surface', [0, 2], [size[0] - 6, size[1] - 8], fill, { image: 106053 }),
    label('Text', [0, 2], [size[0] - 16, Math.min(size[1] - 4, h)], title, fontSize, pigment.ink),
    { name: 'Hit', kind: 'cursorArea', size },
  ]);
}

export function turtleLayout() {
  return {
    name: turtleInterface,
    script: turtleScript,
    showCursor: true,
    blockCursor: true,
    blockKeys: true,
    controls: [
      { ...image('Backdrop', [0, 0], [1, 1], pigment.sky), anchor: { min: [0, 0], max: [1, 1] } },
      group('Stage', [0, 0], [1280, 720], [
        image('Horizon', [0, 118], [1280, 124], pigment.horizon),
        image('SunGlow', [504, 252], [172, 172], pigment.sunGlow, { image: 106025, opacity: 0.35 }),
        image('SunCore', [504, 252], [74, 74], pigment.sunCore, { image: 106025 }),
        image('CloudLeft', [-471, 248], [166, 34], pigment.cloud, { image: 105102, opacity: 0.8 }),
        image('CloudRight', [321, 264], [118, 28], pigment.cloud, { image: 105102, opacity: 0.8 }),
        image('FarSlope', [-192, 4], [896, 232], pigment.farSlope, { image: 106025 }),
        image('NearSlope', [192, -31], [896, 206], pigment.nearSlope, { image: 106025 }),
        image('Lawn', [0, -163], [1280, 394], pigment.lawn),
        image('LawnEdge', [0, -345], [1280, 30], pigment.lawnEdge),
        image('TitleRim', [0, 236], [886, 86], pigment.edge, { image: 106053 }),
        image('TitlePlate', [0, 236], [880, 80], pigment.cream, { image: 106053 }),
        label('Title', [0, 236], [850, 74], '小动物自走棋 · Turtle Pack v3', 40, pigment.ink),
        image('CardRim', [0, 22], [906, 286], pigment.edge, { image: 106053 }),
        image('CardPaper', [0, 22], [900, 280], pigment.canvas, { image: 106053 }),
        { ...portrait(), position: [-320, 36] },
        label('Summary', [60, 84], [640, 48], '加载 Turtle Pack v3 模块中…', 20, pigment.ink, 'left'),
        label('ArtSummary', [60, 28], [640, 44], '', 18, pigment.muted, 'left'),
        label('BattleStatus', [60, -28], [640, 44], '', 18, pigment.playerMark, 'left'),
        label('JuiceStatus', [60, -80], [640, 40], '', 16, pigment.enemyMark, 'left'),
        actionButton('Step', [-120, -210], [210, 68], '运行一战', true),
        actionButton('NextPortrait', [120, -210], [210, 68], '切换图鉴', false),
      ]),
    ],
  };
}

function rewriteRequires(source, relativePath, parse, validModules) {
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
    source = source.slice(0, start) + 'loadAutoPetsModule' + source.slice(end);
  }
  return source;
}

const turtleEntrySource = `
-- @turtle-entry
local catalog = loadAutoPetsModule("autopets.turtle.catalog")
local engine = loadAutoPetsModule("autopets.turtle.engine")
local turtle_run = loadAutoPetsModule("autopets.turtle.run")
local art_turtle = loadAutoPetsModule("autopets.art_turtle")
local juice = loadAutoPetsModule("autopets.juice")
local click = Enum.CursorEventType.CursorClick

local root, stage, session, bindings = nil, nil, nil, {}
local holder, stage_x, stage_y, portrait_x, portrait_y, portrait_w, portrait_h
local portrait_parts = {}
local active_player, actor_uid, remaining, heard, sound_instance, stop_audio
local portrait_index = 1
local showcase_ids = {"turtle", "ant", "fish", "sloth", "deer", "gorilla"}

local function draw_portrait(id)
    local layers = art_turtle.get(id) or {}
    portrait_parts = {}
    for i = 1, portrait_layers do
        local node = holder:GetChild("Layer" .. i)
        local layer = layers[i]
        if layer then
            local img, x, y, w, h, r, g, b = table.unpack(layer)
            node:SetActive(true)
            node:SetImage(Enum.ImageSource.StaticReference, img)
            node.imageType = Enum.ImageType.Stretch
            node:SetAnchoredPosition(x * 1.6, y * 1.6)
            node:SetSizeDelta(w * 1.6, h * 1.6)
            local original = Color(r, g, b, 255)
            node.imageColor = original
            portrait_parts[i] = {node = node, x = x * 1.6, y = y * 1.6, w = w * 1.6, h = h * 1.6,
                r = r, g = g, b = b, colour = original}
        end
        node:SetVisible(layer ~= nil)
        if not layer then node:SetActive(false) end
    end
end

local function paint_frame(frame)
    local shake = frame and frame.shake
    stage:SetAnchoredPosition(stage_x + (shake and shake.x or 0), stage_y + (shake and shake.y or 0))
    local pose = frame and frame.poses[actor_uid]
    local sx, sy = pose and pose.scaleX or 1, pose and pose.scaleY or 1
    local flash = pose and pose.flashAlpha or 0
    local opacity = pose and (pose.opacity or pose.alpha) or 1
    holder:SetAnchoredPosition(portrait_x + (pose and pose.dx or 0), portrait_y + (pose and pose.dy or 0))
    holder:SetSizeDelta(portrait_w * sx, portrait_h * sy)
    for _, part in pairs(portrait_parts) do
        part.node:SetAnchoredPosition(part.x * sx, part.y * sy)
        part.node:SetSizeDelta(part.w * sx, part.h * sy)
        part.node.imageColor = flash == 0 and opacity == 1 and part.colour or Color(
            math.floor(part.r + (255 - part.r) * flash + 0.5),
            math.floor(part.g + (255 - part.g) * flash + 0.5),
            math.floor(part.b + (255 - part.b) * flash + 0.5),
            math.floor(255 * opacity + 0.5))
    end
end

local function stop_sound()
    if sound_instance ~= nil then pcall(stop_audio, sound_instance) end
    sound_instance, stop_audio = nil, nil
end

local function play_sound(cue)
    local audio = game and game["audio"]
    local play, stop
    if type(audio) == "table" then play, stop = audio.play, audio.stop end
    if game and (type(play) ~= "function" or type(stop) ~= "function") then
        play, stop = game.PlayAudio2D, game.StopAudio
    end
    if type(play) ~= "function" or type(stop) ~= "function" then return end
    stop_sound()
    local ok, instance = pcall(play, cue.staticId)
    if ok then sound_instance, stop_audio = instance, stop end
end

local function refresh_labels(outcome, events_count, end_ms)
    local counts = catalog.counts()
    local art_counts = art_turtle.counts()
    stage:GetChild("Summary").text = string.format(
        "动物 %d + 树懒 %d + 召唤 %d · 食物 %d · 装备 %d",
        counts.regular_pets, counts.rare_pets, counts.tokens,
        counts.regular_foods + counts.generated_foods, counts.perks
    )
    stage:GetChild("ArtSummary").text = string.format(
        "图鉴资产 %d / 106 · 当前展示：%s",
        art_counts.total, showcase_ids[portrait_index]
    )
    if outcome then
        stage:GetChild("BattleStatus").text = string.format(
            "对局结果：%s · 战斗事件 %d 条", tostring(outcome), events_count or 0
        )
        stage:GetChild("JuiceStatus").text = string.format(
            "Juice 时间轴：%d ms · 音效钩子已就绪", math.floor(end_ms or 0)
        )
    end
end

local function run_sample_battle()
    stop_sound()
    paint_frame(nil)
    local seed = math.tointeger(script:GetParam("seed")) or 7
    session = turtle_run.new(seed, catalog, engine)
    session:shop_action("buy", 1)
    assert(session:submit())
    local snap = session:snapshot()
    local plan = juice.compile(snap.battle.events)
    active_player, actor_uid, remaining, heard = juice.player(plan), plan.openingBoard.player[1].uid, plan.endMs + 300, nil
    script:EnableUpdate(true)
    session:settle()
    refresh_labels(snap.battle.outcome, #snap.battle.events, plan.endMs)
end

local function bind(path, fn)
    local hit = stage:FindChild(path)
    hit:AddCursorEventListener(click, fn)
    bindings[#bindings + 1] = {hit, fn}
end

function OnStart()
    root = script.object
    stage = root:GetChild("Stage")
    holder = stage:GetChild("Portrait")
    stage_x, stage_y = stage:GetAnchoredPosition()
    portrait_x, portrait_y = holder:GetAnchoredPosition()
    portrait_w, portrait_h = holder:GetSizeDelta()
    draw_portrait(showcase_ids[portrait_index])
    run_sample_battle()
    bind("Step/Hit", run_sample_battle)
    bind("NextPortrait/Hit", function()
        portrait_index = portrait_index % #showcase_ids + 1
        draw_portrait(showcase_ids[portrait_index])
        refresh_labels()
    end)
end

function OnEnable()
end

function OnDisable()
    stop_sound()
    active_player, heard = nil, nil
    if stage and stage.alive then paint_frame(nil) end
    script:EnableUpdate(false)
end

function OnUpdate(dt)
    if not active_player then return end
    paint_frame(active_player:update(dt))
    local cue = active_player.active_sound()
    if cue and cue ~= heard then play_sound(cue) end
    heard = cue
    remaining = remaining - math.max(0, dt) * 1000
    if remaining <= 0 then
        active_player = nil
        paint_frame(nil)
        script:EnableUpdate(false)
    end
end

function OnDestroy()
    OnDisable()
    for _, item in ipairs(bindings) do
        if item[1].alive then item[1]:RemoveCursorEventListener(click, item[2]) end
    end
    bindings, session, stage, root = {}, nil, nil, nil
end
`.trim();

export function bundleTurtle(parse) {
  const validModules = new Set(turtleModules);
  const factories = turtleModules.map(name => {
    const relativePath = modulePath(name);
    const raw = fs.readFileSync(new URL(relativePath, import.meta.url), 'utf8');
    const converted = rewriteRequires(raw, relativePath, parse, validModules);
    return `factories[${JSON.stringify(name)}] = function()\n${converted}\nend`;
  });
  const source = [
    `local portrait_layers = ${portraitLayers}`,
    'local factories, loaded, loading = {}, {}, {}',
    'local function loadAutoPetsModule(name)',
    '    if loaded[name] == nil then',
    '        assert(not loading[name], "cyclic AutoPets dependency: " .. tostring(name))',
    '        loading[name] = true',
    '        loaded[name] = assert(factories[name], "unknown AutoPets module: " .. tostring(name))()',
    '        loading[name] = nil',
    '    end',
    '    return loaded[name]',
    'end',
    ...factories,
    turtleEntrySource,
  ].join('\n\n') + '\n';
  parse(source, { luaVersion: '5.3' });
  return source;
}

export function nativeTurtle(parse) {
  const layout = turtleLayout();
  const source = bundleTurtle(parse);
  return {
    interface: turtleInterface,
    script: turtleScript,
    seed: turtleSeed,
    modules: [...turtleModules],
    layout,
    source,
  };
}
