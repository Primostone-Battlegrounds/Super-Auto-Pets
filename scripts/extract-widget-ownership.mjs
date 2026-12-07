#!/usr/bin/env node
/**
 * Physical Widget Ownership Map & Runtime Binding Extractor
 *
 * Read-only analysis script (never mutates tracked source files).
 * Inspects buildTurtleSoloLayout() + turtle_layout.mjs + turtle_theme.mjs +
 * all platform/turtle_ui*.lua (and turtle_portrait_renderer.lua / turtle_shop_juice.lua)
 * and optionally cross-checks against a candidate BUILD.json.
 *
 * Usage:
 *   node scripts/extract-widget-ownership.mjs --out <output.json> [--build-json <BUILD.json>]
 */

import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

import {
  buildTurtleLayout,
  buildTurtleOverlayLayout,
  buildTurtleSoloLayout,
  countLayoutMetrics,
  MAX_DIRECT_CHILDREN,
  OVERLAY_WIDGET_BUDGET_CAP,
  SOLO_WIDGET_BUDGET_CAP,
  TOTAL_WIDGET_BUDGET_CAP,
  WIDGET_BUDGET_CAP,
} from '../platform/turtle_layout.mjs';
import { IMG, PALETTE } from '../platform/turtle_theme.mjs';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(__dirname, '..');

function parseArgs(argv) {
  const get = flag => {
    const idx = argv.indexOf(flag);
    return idx >= 0 && argv[idx + 1] && !argv[idx + 1].startsWith('--') ? path.resolve(argv[idx + 1]) : null;
  };
  const outPath = get('--out');
  const buildJsonPath = get('--build-json');
  if (!outPath) {
    console.error('Usage: node scripts/extract-widget-ownership.mjs --out <output.json> [--build-json <BUILD.json>]');
    process.exit(2);
  }
  return { outPath, buildJsonPath };
}

function deriveBankCapacities(layout) {
  const stage = (layout.controls || []).find(c => c.name === 'Stage');
  assert.ok(stage, 'Missing Stage container in solo layout');
  const pageChrome = (stage.children || []).find(c => c.name === 'PageChrome');
  assert.ok(pageChrome, 'Missing Stage/PageChrome container in solo layout');
  const banks = (pageChrome.children || [])
    .filter(c => /^PageBank\d+$/.test(c.name))
    .sort((a, b) => Number(a.name.slice(8)) - Number(b.name.slice(8)));
  assert.ok(banks.length > 0, 'Missing PageBank containers in Stage/PageChrome');
  return banks.map(bank => {
    const ch = bank.children || [];
    return [
      ch.filter(c => c.kind === 'image').length,
      ch.filter(c => c.kind === 'text').length,
      ch.filter(c => c.kind === 'cursorArea').length,
    ];
  });
}

const SLOT_KINDS = ['image', 'text', 'cursorArea'];
const SLOT_NAMES = { image: 'Image', text: 'Text', cursorArea: 'Hit' };
const VIEW_ORDER = ['lobby', 'shop', 'battle', 'settlement', 'petpedia'];

const SOLO_LUA_FILES = [
  'platform/turtle_ui.lua',
  'platform/turtle_ui_single_root.lua',
  'platform/turtle_ui_common.lua',
  'platform/turtle_ui_shop.lua',
  'platform/turtle_ui_battle.lua',
  'platform/turtle_ui_overlays.lua',
  'platform/turtle_portrait_renderer.lua',
  'platform/turtle_shop_juice.lua',
];
const NON_SOLO_LUA_FILES = ['platform/turtle_ui_online.lua'];

const BUTTON_PARTS = [
  'Rim', 'Lip', 'Bg', 'Shine', 'Icon', 'IconBack', 'IconFoot', 'IconMirror',
  'Coin', 'AliveIcon', 'RankIcon', 'Label', 'Badge',
];

// Reverse map image asset ID -> symbolic name(s) in turtle_theme.mjs
const IMG_NAMES_BY_ID = new Map();
for (const [name, id] of Object.entries(IMG)) {
  if (!IMG_NAMES_BY_ID.has(id)) IMG_NAMES_BY_ID.set(id, []);
  IMG_NAMES_BY_ID.get(id).push(name);
}

// Strip friend-duel / legacy-overlay preprocessor blocks while keeping exact 1-based line numbers
function readSoloLuaLines(relPath) {
  const fullPath = path.resolve(REPO_ROOT, relPath);
  const raw = fs.readFileSync(fullPath, 'utf8').replace(/\r\n/g, '\n');
  const lines = raw.split('\n');
  const filtered = [];
  let skipBlock = null;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    if (/^[ \t]*-- BEGIN (?:FRIEND DUEL|DIAGNOSTIC DUEL|LEGACY OVERLAY)\b/.test(line)) {
      skipBlock = line.trim();
      filtered.push('');
      continue;
    }
    if (/^[ \t]*-- END (?:FRIEND DUEL|DIAGNOSTIC DUEL|LEGACY OVERLAY)\b/.test(line)) {
      skipBlock = null;
      filtered.push('');
      continue;
    }
    filtered.push(skipBlock ? '' : line);
  }
  return { relPath, lines: filtered, rawLines: lines };
}

function classifyZone(physicalPath) {
  if (
    physicalPath === 'AutoPetsTurtleV3' ||
    physicalPath === 'OuterSky' ||
    physicalPath === 'Stage' ||
    physicalPath === 'OverlayChrome'
  ) {
    return 'root_chrome';
  }
  if (physicalPath.startsWith('Stage/SceneBg')) return 'scene_bg';
  if (physicalPath.startsWith('Stage/PageUnderlays')) return 'page_underlays';
  if (physicalPath.startsWith('Stage/PortraitPool')) return 'portrait_pool';
  if (physicalPath.startsWith('Stage/PageChrome/PageBank')) return 'page_banks';
  if (physicalPath.startsWith('Stage/PageChrome/Tooltip')) return 'tooltip';
  if (physicalPath === 'Stage/PageChrome') return 'page_chrome_root';
  if (
    physicalPath === 'Stage/ModalScrim' ||
    physicalPath === 'Stage/WinVal' ||
    physicalPath === 'Stage/Summary' ||
    /^Stage\/Heart[1-5]$/.test(physicalPath)
  ) {
    return 'shared_stage';
  }
  if (physicalPath.startsWith('OverlayChrome/ShopDetail')) return 'shop_detail';
  if (physicalPath.startsWith('OverlayChrome/BattleMenu')) return 'battle_menu';
  if (physicalPath.startsWith('OverlayChrome/Overlays')) return 'overlays';
  if (physicalPath.startsWith('OverlayChrome/RankAndAimIcons')) return 'rank_and_aim_icons';
  if (
    physicalPath.startsWith('OverlayChrome/StandingsTable') ||
    physicalPath === 'OverlayChrome/StandingsCrown'
  ) {
    return 'standings';
  }
  if (
    physicalPath === 'OverlayChrome/CurtainTop' ||
    physicalPath === 'OverlayChrome/CurtainBottom'
  ) {
    return 'curtains';
  }
  return 'other';
}

// Determine which mutual exclusion groups a physical node participates in
function getMutualExclusionGroups(physicalPath, mappedRoles) {
  const groups = [];
  if (physicalPath.startsWith('Stage/PageChrome/PageBank')) {
    groups.push('MX_PAGE_BANKS (lobby | shop | battle | settlement | petpedia)');
  }
  if (physicalPath.startsWith('Stage/PageUnderlays/Image')) {
    groups.push('MX_PAGE_UNDERLAYS (shop | battle | settlement | petpedia)');
  }
  if (physicalPath.startsWith('OverlayChrome/RankAndAimIcons/')) {
    groups.push('MX_RANK_AND_AIM (standings [solo_room/settlement] | shop_aim [shop])');
  }
  if (
    [
      'OverlayChrome/Overlays/ModalPaper',
      'OverlayChrome/Overlays/OverlayPlate1',
      'OverlayChrome/Overlays/OverlayPlate2',
      'OverlayChrome/Overlays/BtnCloseLabel',
      'OverlayChrome/Overlays/BtnConfirmLabel',
      'OverlayChrome/Overlays/BtnCycleComboIcon',
      'OverlayChrome/Overlays/NameCommitIcon',
    ].includes(physicalPath)
  ) {
    groups.push('MX_BATTLE_MENU_VS_MODAL (battle_menu | modal/overlays)');
  }
  if (physicalPath.startsWith('OverlayChrome/Overlays/')) {
    groups.push(
      'MX_OVERLAY_MODAL_MODES (settings | settings_more | naming | standings | guide | confirm | tier_unlock | curtain)',
    );
  }
  if (physicalPath.startsWith('Stage/SceneBg/RoadLower')) {
    groups.push('MX_ROAD_LOWER (shop_lower_shelf | solo_room_battle_opponent_biome)');
  }
  if (physicalPath.startsWith('Stage/PageChrome/Tooltip')) {
    groups.push('MX_TOOLTIP_DUAL_MODE (shop_or_battle_inspect_tooltip | petpedia_summon_preview)');
  }
  if (
    physicalPath === 'Stage/WinVal' ||
    physicalPath === 'Stage/Summary' ||
    /^Stage\/Heart[1-5]$/.test(physicalPath)
  ) {
    groups.push('MX_STAGE_LIFE_STATS (shop_tophud_hearts | battle_life_hud | settlement_summary_hearts)');
  }
  if (physicalPath === 'Stage/ModalScrim') {
    groups.push('MX_MODAL_SCRIM (settlement_backdrop | petpedia_backdrop | tier_unlock_backdrop)');
  }
  if (physicalPath.startsWith('Stage/PortraitPool/')) {
    groups.push('MX_PORTRAIT_POOL_BESTFIT (lobby_parade | shop_13slots | battle_5v5_plus_ghosts | settlement_team | petpedia_12cards_plus_hero | tier_unlock_pets)');
  }
  if (mappedRoles.some(r => r.role === 'Stage/LobbyFront/BtnArenaShine')) {
    groups.push('MX_LOBBY_SHINE_BORROW (BtnArena | BtnContinue)');
  }
  return groups;
}

// Parse Lua files to build comprehensive reference index
function parseLuaBindings(fileEntries) {
  const literalRefs = new Map(); // string token -> [{file, line, kind, snippet}]
  const buttonHelperCalls = []; // {file, line, helper, prefix, snippet}
  const stretchPlatePaths = new Set();
  const clickListeners = []; // {file, line, path, source}
  const dynamicPatterns = []; // {file, line, pattern, description, snippet}

  const addRef = (token, ref) => {
    if (!token) return;
    if (!literalRefs.has(token)) literalRefs.set(token, []);
    literalRefs.get(token).push(ref);
  };

  for (const { relPath, lines } of fileEntries) {
    for (let idx = 0; idx < lines.length; idx++) {
      const lineNo = idx + 1;
      const line = lines[idx];
      if (!line || /^\s*--/.test(line)) continue;
      const snippet = line.trim();

      // 1. Direct string literals in common UI calls and tables
      const strRe = /"([^"\\]+)"/g;
      let m;
      while ((m = strRe.exec(line)) !== null) {
        const str = m[1];
        // Classify operation on this line
        let opKind = 'literal_ref';
        if (/(?:on_click|on_node_click|wire_shop_slot|AddCursorEventListener|click\()/.test(line)) {
          opKind = 'input_listener';
        } else if (/(?:SetActive|SetVisible|\bvis\(|\bivis\(|set_vis|set_img_vis|HIDE_GROUPS|HIDE_FOR_PETPEDIA|HITS_FOR_PETPEDIA)/.test(line)) {
          opKind = 'visibility_lifecycle';
        } else if (/(?:SetAnchoredPosition|SetSizeDelta|set_rect|SetLocalScale|SetLocalRotation|place_scene_band)/.test(line)) {
          opKind = 'geometry_transform';
        } else if (/(?:imageColor|fontColor|bgColor|set_plate_image|SetImage|imageType|STRETCH_PLATES)/.test(line)) {
          opKind = 'visual_style';
        } else if (/(?:GetChild|FindChild|opt_child|opt_path|find_overlay_child|ped_child|native\()/.test(line)) {
          opKind = 'node_lookup';
        }
        addRef(str, { file: relPath, line: lineNo, kind: opKind, snippet });
      }

      // 2. Button helper calls: apply_btn_style / set_btn_vis / set_btn_pos / set_btn_size / set_btn_rect / get_button_parts
      const btnRe = /\b(?:apply_btn_style|set_btn_vis|set_btn_pos|set_btn_size|set_btn_rect|get_button_parts|name_button)\s*\([^,]+,\s*"([A-Za-z0-9_]+)"/g;
      while ((m = btnRe.exec(line)) !== null) {
        const helper = m[0].split('(')[0].trim();
        buttonHelperCalls.push({ file: relPath, line: lineNo, helper, prefix: m[1], snippet });
      }
      // Also set_btn_vis in loops over literal arrays of prefixes
      if (/for\s+.*in\s+ipairs\(\{([^}]+)\}\).*set_btn_vis/.test(line) || (line.includes('set_btn_vis') && lines[idx - 1]?.includes('ipairs({'))) {
        const srcLine = line.includes('ipairs({') ? line : lines[idx - 1];
        const pRe = /"([A-Za-z0-9_]+)"/g;
        let pm;
        while ((pm = pRe.exec(srcLine)) !== null) {
          buttonHelperCalls.push({ file: relPath, line: lineNo, helper: 'set_btn_vis(loop)', prefix: pm[1], snippet: srcLine.trim() });
        }
      }

      // 3. Click listener registration
      const clickRe = /(?:on_click|wire_shop_slot)\s*\(\s*"([^"]+)"/g;
      while ((m = clickRe.exec(line)) !== null) {
        clickListeners.push({ file: relPath, line: lineNo, path: m[1], source: snippet });
      }
      const clickOverlayRe = /\bclick\s*\(\s*"([^"]+)"/g;
      while ((m = clickOverlayRe.exec(line)) !== null) {
        clickListeners.push({ file: relPath, line: lineNo, path: 'Stage2/' + m[1], source: snippet });
      }
      const tblClickRe = /\{\s*"((?:Overlays|PetpediaFront|SettlementFront|BattleMenu)\/[^"]+Hit)"\s*,/g;
      while ((m = tblClickRe.exec(line)) !== null) {
        clickListeners.push({ file: relPath, line: lineNo, path: 'Stage2/' + m[1], source: snippet });
      }

      // 4. Dynamic string concatenation lookups (.. i, .. prefix, .. suffix, GetChildren)
      if (
        /(?:GetChild|FindChild|opt_child|opt_path|ped_child|native)\s*\([^)]*\.\./.test(line) ||
        /:GetChildren\s*\(/.test(line) ||
        /bind_slot\s*\(/.test(line)
      ) {
        dynamicPatterns.push({
          file: relPath,
          line: lineNo,
          snippet,
        });
      }
    }
  }

  // Extract STRETCH_PLATES + STRETCH_PLATES_OVERLAY literals
  const commonEntry = fileEntries.find(e => e.relPath === 'platform/turtle_ui_common.lua');
  if (commonEntry) {
    let inStretch = null;
    for (const line of commonEntry.lines) {
      if (line.includes('M.STRETCH_PLATES = {')) inStretch = 'Stage/';
      else if (line.includes('M.STRETCH_PLATES_OVERLAY = {')) inStretch = 'Stage2/';
      else if (inStretch && /^\}/.test(line.trim())) inStretch = null;
      else if (inStretch) {
        const strRe = /"([^"]+)"/g;
        let m;
        while ((m = strRe.exec(line)) !== null) {
          const p = inStretch + m[1];
          stretchPlatePaths.add(p);
          const btnMatch = p.match(/^(.+\/Btn.+)Bg$/);
          if (btnMatch) {
            stretchPlatePaths.add(btnMatch[1] + 'Rim');
            stretchPlatePaths.add(btnMatch[1] + 'Lip');
          }
        }
      }
    }
  }

  return { literalRefs, buttonHelperCalls, stretchPlatePaths, clickListeners, dynamicPatterns };
}

// Compute overlay/sub-mode semantic roles for OverlayChrome / static controls
function inferExtraSubModeRoles(physicalPath) {
  const roles = [];
  if (physicalPath.startsWith('OverlayChrome/Overlays/SettingsBody/Toggle')) {
    const base = physicalPath.split('/').pop();
    roles.push({ view: 'settings', role: `Stage2/Overlays/SettingsBody/${base}`, note: 'Primary speed / More settings toggle' });
    roles.push({ view: 'naming', role: `Stage2/Overlays/SettingsBody/${base}`, note: '2x3 team name adjective/noun word picker slot' });
  } else if (physicalPath.startsWith('OverlayChrome/Overlays/OverlayPlate')) {
    const idx = Number(physicalPath.match(/OverlayPlate(\d+)$/)?.[1] || 0);
    if (idx <= 2) {
      roles.push({ view: 'battle_menu', role: idx === 1 ? 'Stage2/BattleMenu/BtnBattleReplayBg' : 'Stage2/BattleMenu/BtnBattleLobbyBg', note: 'MENU_VISUALS shared plate' });
    }
    roles.push({ view: 'standings', role: `Stage2/Overlays/OverlayPlate${idx}`, note: 'Standings row backing plate (rows 1..7; row 8 uses NamePreviewBg)' });
    roles.push({ view: 'tier_unlock', role: `Stage2/Overlays/OverlayPlate${idx}`, note: idx === 1 ? 'Tier unlock die glow' : `Tier unlock die pip ${idx - 1}` });
    roles.push({ view: 'settings', role: `Stage2/Overlays/OverlayPlate${idx}`, note: 'Modal button/row plate reuse' });
    roles.push({ view: 'naming', role: `Stage2/Overlays/OverlayPlate${idx}`, note: 'Naming word/button plate reuse' });
  } else if (physicalPath === 'OverlayChrome/Overlays/NamePreviewBg') {
    roles.push({ view: 'naming', role: 'Stage2/Overlays/NamePreviewBg', note: 'Team name preview backing' });
    roles.push({ view: 'standings', role: 'Stage2/Overlays/NamePreviewBg', note: 'Reused as Standings row 8 backing plate (turtle_ui_overlays.lua:381)' });
  } else if (physicalPath === 'OverlayChrome/Overlays/ModalPaper') {
    roles.push({ view: 'settings/guide/confirm/naming/standings', role: 'Stage2/Overlays/ModalPaper', note: 'Modal dialog paper' });
    roles.push({ view: 'tier_unlock', role: 'Stage2/Overlays/ModalPaper', note: 'Reused as 128x128 white tier die face (turtle_ui_overlays.lua:1780)' });
    roles.push({ view: 'battle_menu', role: 'Stage2/BattleMenu/MenuBg', note: 'MENU_VISUALS shared plate' });
  } else if (physicalPath === 'OverlayChrome/CurtainTop' || physicalPath === 'OverlayChrome/CurtainBottom') {
    roles.push({ view: 'curtain (shop->battle / room)', role: 'Stage2/Overlays/' + physicalPath.split('/').pop(), note: 'Solo battle transition curtain leaf' });
  } else if (physicalPath.startsWith('Stage/SceneBg/RoadLower')) {
    const leaf = physicalPath.split('/').pop();
    roles.push({ view: 'shop', role: physicalPath, note: 'Shop lower shelf organic dirt road' });
    roles.push({ view: 'battle (solo_room)', role: physicalPath, note: `Reused by paint_right_scene for opponent biome (${leaf})` });
  } else if (physicalPath === 'Stage/ModalScrim') {
    roles.push({ view: 'settlement', role: physicalPath, note: 'Dimming scrim painted below PortraitPool' });
    roles.push({ view: 'petpedia', role: physicalPath, note: 'Dimming scrim painted below PortraitPool' });
    roles.push({ view: 'tier_unlock', role: physicalPath, note: 'Dimming scrim painted below PortraitPool' });
  } else if (physicalPath === 'Stage/WinVal' || physicalPath === 'Stage/Summary' || /^Stage\/Heart[1-5]$/.test(physicalPath)) {
    roles.push({ view: 'shop', role: physicalPath, note: physicalPath.includes('Heart') ? 'TopHud player lives hearts' : 'Hidden in shop' });
    roles.push({ view: 'battle', role: physicalPath, note: 'Battle bottom-left player life hearts & WinVal/Summary compact heart counts' });
    roles.push({ view: 'settlement', role: physicalPath, note: 'Settlement card hearts, WinVal, and round Summary' });
  }
  return roles;
}

// Classify binding confidence rigorously: NEVER label dynamically bound widgets as unused!
function classifyBindingConfidence(node, mappedRoles, luaBindings) {
  const { physicalPath, name, zone } = node;
  const { literalRefs, buttonHelperCalls, stretchPlatePaths } = luaBindings;

  // 1. Dynamically indexed / iterated / pool-managed widgets -> explicitly `unknown_dynamic`
  //    (cannot 100% statically prove every individual index/branch is reached at runtime without full branch trace)
  if (/^Stage\/PortraitPool\/Slot\d+\/Layer\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Bound dynamically by index loop in turtle_portrait_renderer.lua:bind_slot ("Layer"..i); upper layers (e.g. 38..44) depend on runtime art layer count of displayed species.',
      dynamicMechanism: 'turtle_portrait_renderer.lua:bind_slot -> holder:GetChild("Layer" .. i)',
    };
  }
  if (/^Stage\/PageChrome\/Tooltip\/PreviewPortrait\/Layer\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Bound dynamically by index loop in turtle_portrait_renderer.lua:bind_slot ("Layer"..i) for TooltipPreview; per-layer activation depends on inspected summon/perk art.',
      dynamicMechanism: 'turtle_ui_common.lua:758 -> bind_slot("TooltipPreview") -> GetChild("Layer" .. i)',
    };
  }
  if (/^OverlayChrome\/ShopDetail\/Layer\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Bound dynamically by index loop in turtle_portrait_renderer.lua:bind_slot ("Layer"..i) for ShopSubject; per-layer activation depends on inspected pet/food art.',
      dynamicMechanism: 'turtle_ui_common.lua:978 -> bind_slot("ShopSubject") -> GetChild("Layer" .. i)',
    };
  }
  if (/^OverlayChrome\/StandingsTable\/Row\d+/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Bound dynamically via loop ("Row" .. i .. suffix) in turtle_ui_overlays.lua:render_standings_rows for 1..8 seats.',
      dynamicMechanism: 'turtle_ui_overlays.lua -> opt(tbl, "Row" .. i .. "Rank/Text/Life/Wins")',
    };
  }
  if (/^OverlayChrome\/RankAndAimIcons\/Row\d+/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Dynamically multiplexed between standings icons ("Row"..i.."Heart/Trophy" loop) and shop_aim VFX/reticle pool (BF_AIM_DEFAULTS / AIM_RETICLE_NAMES / AIM_DOT_NAMES).',
      dynamicMechanism: 'turtle_ui_single_root.lua:build_selection + turtle_ui_overlays.lua + turtle_ui_common.lua:BF_AIM_DEFAULTS',
    };
  }
  if (/^OverlayChrome\/Overlays\/OverlayPlate\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Dynamically indexed ("OverlayPlate" .. i) across standings rows, tier_unlock pips, settings/naming plates, and battle_menu MENU_VISUALS.',
      dynamicMechanism: 'turtle_ui_overlays.lua -> opt(ov, "OverlayPlate" .. i)',
    };
  }
  if (/^Stage\/SceneBg\/RoadLower\/(?:Rim|Fill|Lobe[1-6])$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Static authored shop lower road AND dynamically mutated by sprite-name table loop in paint_right_scene (turtle_ui_common.lua:312-348) during solo_room battles.',
      dynamicMechanism: 'turtle_ui_common.lua:RIGHT_SCENE_SPRITES -> opt_child(road, spec[1])',
    };
  }
  if (/^Stage\/PageUnderlays\/Image\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Pooled underlay slot dynamically assigned per view via turtle_ui_single_root.lua:442 ("Stage/PageUnderlays/Image" .. index) and accessed via indexed logical names (TeamPad1..5, OfferFrame1..5, FoodFrame1..2, RowDieBg1..6).',
      dynamicMechanism: 'turtle_ui_single_root.lua:442 + indexed logical lookups',
    };
  }
  if (/^Stage\/PageChrome\/PageBank\d+\/(?:Image|Text|Hit)\d+$/.test(physicalPath)) {
    // Check if ALL mapped roles in this bank slot are statically directly referenced or if any role is dynamically indexed
    const hasIndexedRole = mappedRoles.some(r =>
      /(?:Team[1-5]|Offer[1-5]|Food[1-2]|CardLabel\d+|CardHit\d+|RowHead\d+|TierDie\d+|Lv[1-3]|Pop[1-4])/.test(r.role),
    );
    if (mappedRoles.length === 0) {
      return {
        confidence: 'unknown_dynamic',
        reason: 'Pooled bank slot with 0 assigned roles across all 5 views (check bank capacity math).',
        dynamicMechanism: 'turtle_ui_single_root.lua:436',
      };
    }
    if (hasIndexedRole) {
      return {
        confidence: 'unknown_dynamic',
        reason: `Pooled PageBank slot dynamically projected by turtle_ui_single_root.lua:436 and bound to dynamically indexed logical role(s): ${mappedRoles.map(r => `${r.view}:${r.role}`).join(', ')}.`,
        dynamicMechanism: 'turtle_ui_single_root.lua:build_selection + indexed Lua loops',
      };
    }
    return {
      confidence: 'static_helper_expanded',
      reason: `Pooled PageBank slot deterministically projected by turtle_ui_single_root.lua:436 to named logical role(s): ${mappedRoles.map(r => `${r.view}:${r.role}`).join(', ')}.`,
      dynamicMechanism: 'turtle_ui_single_root.lua:build_selection',
    };
  }
  if (/^Stage\/PortraitPool\/Slot\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Dynamically bound via loop ("Slot" .. i) in turtle_ui_common.lua:740-745 and scheduled at runtime by Best-Fit portrait pool.',
      dynamicMechanism: 'turtle_ui_common.lua:741 -> holder_root:GetChild("Slot" .. i)',
    };
  }
  if (/^Stage\/PortraitPool\/Slot[1-4]\/FlashOverlay$/.test(physicalPath)) {
    return {
      confidence: 'static_direct',
      reason: 'Directly queried by literal "FlashOverlay" in turtle_portrait_renderer.lua:353 on frontline slots Slot1..4.',
      dynamicMechanism: 'turtle_portrait_renderer.lua:353',
    };
  }
  if (/^Stage\/Heart[1-5]$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Dynamically indexed via loop ("Heart" .. index) in turtle_ui_common.lua:491.',
      dynamicMechanism: 'turtle_ui_common.lua:491 -> stage:GetChild("Heart" .. index)',
    };
  }
  if (/^Stage\/SceneBg\/GrassStripe[12]$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Dynamically indexed via loop ("GrassStripe" .. i) in turtle_ui_common.lua:394.',
      dynamicMechanism: 'turtle_ui_common.lua:394 -> opt_child(bg, "GrassStripe" .. i)',
    };
  }

  if (/^Stage\/PageChrome\/PageBank\d+$/.test(physicalPath)) {
    return {
      confidence: 'unknown_dynamic',
      reason: 'Pooled PageBank container dynamically traversed via "Stage/PageChrome/PageBank" .. index in turtle_ui_single_root.lua:436 (and shifted by battle world shake for battle worldBanks).',
      dynamicMechanism: 'turtle_ui_single_root.lua:436 ("Stage/PageChrome/PageBank" .. index)',
    };
  }
  if (/^OverlayChrome\/Overlays\/SettingsBody\/Toggle(?:Sound|Shake|Flash|Speed|Tips)Label$/.test(physicalPath)) {
    return {
      confidence: 'static_helper_expanded',
      reason: 'Bound via table iteration over NAME_SLOTS / SETTINGS_MORE_KEYS / SETTINGS_SPEED_KEYS + "Label" suffix (platform/turtle_ui_overlays.lua:1245-1259) and visit_modal(GetChildren) in turtle_ui_single_root.lua:408-415.',
      dynamicMechanism: 'turtle_ui_overlays.lua:1245-1259 (prefix .. "Label") + turtle_ui_common.lua:BUTTON_PARTS',
    };
  }

  // 2. Static backdrop children (painted as part of parent container which is positioned/scaled in Lua)
  if (
    physicalPath === 'OuterSky' ||
    /^Stage\/SceneBg\/(?:Clouds|MountainRidge|ForestBack|RoadUpper)\//.test(physicalPath)
  ) {
    return {
      confidence: 'static_backdrop_inherited',
      reason: 'Always-visible authored backdrop element; parent band container is repositioned/scaled per screen by turtle_ui_common.lua:set_meadow_mode.',
      dynamicMechanism: physicalPath === 'OuterSky' ? 'Always-on viewport letterbox fill' : 'Parent container transform in set_meadow_mode',
    };
  }

  // 3. Direct literal reference check
  const candidateTokens = new Set([name, physicalPath]);
  if (physicalPath.startsWith('Stage/')) candidateTokens.add(physicalPath.slice('Stage/'.length));
  if (physicalPath.startsWith('OverlayChrome/')) candidateTokens.add(physicalPath.slice('OverlayChrome/'.length));
  for (const r of mappedRoles) {
    candidateTokens.add(r.role);
    candidateTokens.add(r.role.split('/').pop());
    if (r.role.startsWith('Stage/')) candidateTokens.add(r.role.slice('Stage/'.length));
    if (r.role.startsWith('Stage2/')) candidateTokens.add(r.role.slice('Stage2/'.length));
  }

  for (const tok of candidateTokens) {
    if (literalRefs.has(tok)) {
      return {
        confidence: 'static_direct',
        reason: `Direct literal reference(s) found in solo Lua source for token "${tok}".`,
        dynamicMechanism: null,
      };
    }
  }

  // 4. Button helper / stretch plate expansion check
  for (const call of buttonHelperCalls) {
    for (const suffix of [...BUTTON_PARTS, 'Hit']) {
      if (name === call.prefix + suffix) {
        return {
          confidence: 'static_helper_expanded',
          reason: `Bound via ${call.helper}(..., "${call.prefix}") + suffix "${suffix}" (${call.file}:${call.line}).`,
          dynamicMechanism: `${call.helper} -> BUTTON_PARTS`,
        };
      }
    }
  }
  if (stretchPlatePaths.has(physicalPath.replace(/^OverlayChrome\//, 'Stage2/'))) {
    return {
      confidence: 'static_helper_expanded',
      reason: 'Bound via M.STRETCH_PLATES / M.STRETCH_PLATES_OVERLAY 9-slice expansion.',
      dynamicMechanism: 'turtle_ui_common.lua:apply_9slice_plates',
    };
  }

  // 5. Root / structural containers
  if (['AutoPetsTurtleV3', 'Stage', 'OverlayChrome', 'Stage/PageChrome', 'Stage/PageUnderlays'].includes(physicalPath)) {
    return {
      confidence: 'static_direct',
      reason: 'Core single-root hierarchy container traversed by turtle_ui_single_root.lua:native().',
      dynamicMechanism: 'turtle_ui_single_root.lua:59-69',
    };
  }

  // Fallback: never call anything unused without proving it; flag as unknown_dynamic for audit
  return {
    confidence: 'unknown_dynamic',
    reason: 'No direct literal token match found; could be accessed via parent container traversal (e.g. visit_modal/GetChildren) or inherited rendering.',
    dynamicMechanism: 'Requires runtime trace confirmation',
  };
}

function collectNodeLuaRefs(node, mappedRoles, luaBindings) {
  const { literalRefs, buttonHelperCalls, stretchPlatePaths } = luaBindings;
  const tokens = new Set([node.name]);
  if (node.physicalPath.startsWith('Stage/')) tokens.add(node.physicalPath.slice(6));
  if (node.physicalPath.startsWith('OverlayChrome/')) tokens.add(node.physicalPath.slice(14));
  for (const r of mappedRoles) {
    const leaf = r.role.split('/').pop();
    tokens.add(r.role);
    if (r.role.startsWith('Stage/')) tokens.add(r.role.slice(6));
    if (r.role.startsWith('Stage2/')) tokens.add(r.role.slice(7));
    // Avoid ultra-generic tokens like "Hit", "Paper", "Rim", "Fill", "Header", "Body" polluting unrelated nodes
    if (!['Hit', 'Rim', 'Fill', 'Header', 'Body', 'Paper', 'AtkFace', 'AtkVal', 'HpFace', 'HpVal', 'CoinIcon', 'TopRight', 'TopLeft', 'FreezeIcon', 'LvPill', 'PerkIcon', 'WinIcon', 'RoundIcon'].includes(leaf)) {
      tokens.add(leaf);
    }
  }
  // For Tooltip / ShopDetail / BattleMenu / Overlays / SceneBg leaves, only match if specific
  const refs = [];
  const seen = new Set();
  for (const tok of tokens) {
    if (['Stage', 'OverlayChrome', 'Hit', 'Rim', 'Fill', 'Header', 'Body', 'Paper', 'Image1', 'Text1', 'Hit1'].includes(tok)) continue;
    const list = literalRefs.get(tok);
    if (!list) continue;
    for (const item of list) {
      const k = `${item.file}:${item.line}:${tok}`;
      if (!seen.has(k)) {
        seen.add(k);
        refs.push({ token: tok, ...item });
      }
    }
  }
  // Check helper calls for button parts of mapped roles or direct name
  const roleLeaves = new Set([node.name, ...mappedRoles.map(r => r.role.split('/').pop())]);
  for (const call of buttonHelperCalls) {
    for (const suffix of [...BUTTON_PARTS, 'Hit']) {
      const full = call.prefix + suffix;
      if (roleLeaves.has(full)) {
        const k = `${call.file}:${call.line}:helper:${full}`;
        if (!seen.has(k)) {
          seen.add(k);
          refs.push({
            token: full,
            file: call.file,
            line: call.line,
            kind: `helper:${call.helper}`,
            snippet: call.snippet,
          });
        }
      }
    }
  }
  // Check stretch plates
  for (const r of mappedRoles) {
    if (stretchPlatePaths.has(r.role)) {
      refs.push({
        token: r.role,
        file: 'platform/turtle_ui_common.lua',
        line: 174,
        kind: 'stretch_9slice',
        snippet: `STRETCH_PLATES -> ${r.role}`,
      });
    }
  }
  return refs;
}

// Build deep runtime trace for BtnReroll (8) and BtnBattle (6, flatDouble)
function buildPocButtonDeepTrace(projection, soloLuaFiles) {
  const findLines = (relPath, regex) => {
    const entry = soloLuaFiles.find(f => f.relPath === relPath);
    if (!entry) return [];
    const hits = [];
    for (let i = 0; i < entry.lines.length; i++) {
      if (regex.test(entry.lines[i])) {
        hits.push({ file: relPath, line: i + 1, code: entry.lines[i].trim() });
      }
    }
    return hits;
  };

  const lastBankIdx = projection.views.shop.banks.length - 1;
  const lastBankName = `PageBank${lastBankIdx + 1}`;
  const shopLastBank = projection.views.shop.banks[lastBankIdx];
  const physicalSlotOf = logicalRole => {
    const idx = shopLastBank.indexOf(logicalRole);
    assert.ok(idx >= 0, `Expected ${logicalRole} in shop ${lastBankName}`);
    const kind = projection.nodes[logicalRole].kind;
    const ordinal = shopLastBank.slice(0, idx + 1).filter(r => projection.nodes[r].kind === kind).length;
    return {
      physicalPath: `Stage/PageChrome/${lastBankName}/${SLOT_NAMES[kind]}${ordinal}`,
      siblingIndexInShop: idx,
      kind,
      spec: projection.nodes[logicalRole],
    };
  };

  const makeButtonTrace = (prefix, logicalRoles) => {
    const controls = logicalRoles.map(role => {
      const info = physicalSlotOf(role);
      const leaf = role.split('/').pop();
      const assetId = info.spec.image ?? null;
      return {
        logicalRole: role,
        leafName: leaf,
        physicalPath: info.physicalPath,
        siblingIndexInShop: info.siblingIndexInShop,
        kind: info.kind,
        position: info.spec.position,
        size: info.spec.size,
        assetId,
        assetNames: assetId ? (IMG_NAMES_BY_ID.get(assetId) || []) : [],
        authoredColor: info.spec.colour ?? info.spec.text?.colour ?? null,
        textSpec: info.spec.text ?? null,
        nineSliceAtRuntime:
          leaf.endsWith('Rim') || leaf.endsWith('Lip') || leaf.endsWith('Bg')
            ? 'Enum.ImageType.Stretch (via M.apply_9slice_plates -> M.STRETCH_PLATES)'
            : info.kind === 'image'
              ? 'Enum.ImageType.Basic (default from turtle_ui_single_root.lua:29)'
              : null,
      };
    });

    const isReroll = prefix === 'BtnReroll';
    return {
      buttonName: prefix,
      controlCount: controls.length,
      breakdownByKind: {
        image: controls.filter(c => c.kind === 'image').length,
        text: controls.filter(c => c.kind === 'text').length,
        cursorArea: controls.filter(c => c.kind === 'cursorArea').length,
      },
      controls,
      runtimeOperations: {
        SetActive: [
          ...findLines('platform/turtle_ui_single_root.lua', /SetActive/),
          ...(isReroll
            ? [
                ...findLines('platform/turtle_ui_shop.lua', /BtnRerollCoin|set_btn_vis.*BtnReroll/),
                ...findLines('platform/turtle_ui_overlays.lua', /BtnRerollHit|SHOP_HITS_FOR_PETPEDIA/),
              ]
            : [
                ...findLines('platform/turtle_ui_shop.lua', /BtnBattleHit.*SetActive|set_btn_vis.*BtnBattle/),
                ...findLines('platform/turtle_ui_overlays.lua', /BtnBattleHit|SHOP_HITS_FOR_PETPEDIA/),
              ]),
          {
            file: 'platform/turtle_ui_common.lua',
            line: 527,
            code: 'M.set_btn_vis(parent, prefix, on) -> calls M.set_vis on BUTTON_PARTS + Hit (SetActive + SetVisible)',
          },
        ],
        SetVisible: [
          ...findLines('platform/turtle_ui_common.lua', /function M\.set_btn_vis|prefix \.\. "Shine"/),
          ...findLines('platform/turtle_ui_shop.lua', isReroll ? /set_btn_vis.*BtnReroll|ivis\(pips/ : /set_btn_vis.*BtnBattle/),
          ...findLines('platform/turtle_ui_overlays.lua', isReroll ? /BtnRerollRim/ : /BtnBattleRim/),
        ],
        SetAnchoredPosition_SetPosition: [
          {
            file: 'platform/turtle_ui_single_root.lua',
            line: 255,
            code: 'call(control, "SetAnchoredPosition", x, y) -- projects logical spec.position on shop view entry',
          },
          {
            file: 'platform/turtle_ui_common.lua',
            line: 535,
            code: 'M.set_btn_pos (helper exists; NOT called at runtime for BtnReroll/BtnBattle — they stay fixed at LAYOUT_COORDS)',
          },
        ],
        SetSizeDelta_SetSize: [
          {
            file: 'platform/turtle_ui_single_root.lua',
            line: 259,
            code: 'call(control, "SetSizeDelta", ...) -- projects logical spec.size on shop view entry',
          },
          {
            file: 'platform/turtle_ui_common.lua',
            line: 551,
            code: 'M.set_btn_size (helper exists; NOT called at runtime for BtnReroll/BtnBattle — fixed sizes 275x90 / 378x102)',
          },
        ],
        SetLocalScale_Hover_Press_Coach: [
          ...findLines('platform/turtle_ui_common.lua', /local BUTTON_PARTS|function M\.get_button_parts|function M\.scale_button_parts/),
          ...findLines('platform/turtle_ui.lua', /BUTTON_HOVER_SCALE|PRESS_POP_DURATION|trigger_press_pop|hovered_button|scale_button_parts/),
          ...(isReroll
            ? []
            : [
                ...findLines('platform/turtle_ui_shop.lua', /reset_battle_coach_scale|get_button_parts.*BtnBattle/),
                ...findLines('platform/turtle_ui.lua', /tick_coach.*BtnBattleHit|hovered_button\.path == "ShopFront\/BtnBattleHit"/),
              ]),
        ],
        SetColor_Style_Disabled: [
          ...findLines('platform/turtle_ui_common.lua', /function M\.apply_btn_style|lip\.imageColor|bg\.imageColor|lbl\.fontColor|prefix \.\. "Shine"/),
          ...findLines(
            'platform/turtle_ui_shop.lua',
            isReroll
              ? /apply_btn_style.*BtnReroll|BtnRerollIcon|die\.imageColor|pips\.imageColor/
              : /apply_btn_style.*BtnBattle|BtnBattleLabel|BtnBattleIcon|battle_icon\.imageColor|battle_ready/,
          ),
        ],
        SetImage_And_9Slice: [
          ...findLines('platform/turtle_ui_common.lua', isReroll ? /ShopFront\/BtnRerollBg|apply_9slice_plates|prefix \.\. "Rim"|prefix \.\. "Lip"/ : /ShopFront\/BtnBattleBg|apply_9slice_plates|prefix \.\. "Rim"|prefix \.\. "Lip"/),
          {
            file: 'platform/turtle_ui_single_root.lua',
            line: 263,
            code: 'call(control, "SetImage", Enum.ImageSource.StaticReference, spec.image) + imageType update',
          },
        ],
        OnClick_InputListeners: [
          ...findLines('platform/turtle_ui.lua', isReroll ? /ShopFront\/BtnRerollHit/ : /ShopFront\/BtnBattleHit/),
          ...findLines('platform/turtle_ui.lua', /bind_ev\(node, (?:DOWN|CLICK|ENTER|EXIT)/),
        ],
      },
      criticalInvariantsForStep4PoC: isReroll
        ? [
            'shopTooltipCut in platform/turtle_solo_layout.mjs:102 is anchored to "Stage/ShopFront/BtnRerollRim" — renaming BtnRerollRim requires updating shopTooltipCut!',
            'M.STRETCH_PLATES in turtle_ui_common.lua:186 lists "ShopFront/BtnRerollBg" and auto-applies Stretch to BtnRerollRim and BtnRerollLip (NOT BtnRerollShine, which stays Basic unless added or using non-100001/106007).',
            'M.apply_btn_style toggles BtnRerollShine visibility based on `is_primary` (`fill == orange_primary or fill == cta_battle_coach`) — if Shine is repurposed into an always-visible element (e.g., shadow), apply_btn_style must be updated or a different naming/visibility rule applied.',
            'BUTTON_PARTS in turtle_ui_common.lua:512 scales Rim, Lip, Bg, Shine, Icon, Coin, Label together during hover (1.025x) and press pop (0.96x0.94 -> 1.0 over 0.12s); Hit is excluded so hit target never shifts.',
            'BtnRerollHit MUST stay active even when gold < 1 so clicking produces domain failure feedback toast ("金币不足").',
            'SHOP_HIDE_FOR_PETPEDIA in turtle_ui_overlays.lua:845-847 explicitly hides BtnRerollRim/Lip/Bg/Shine/Label/Icon/Coin when Petpedia borrows ShopFront/Tooltip — any renamed/added sub-part MUST be added there too!',
          ]
        : [
            'M.STRETCH_PLATES in turtle_ui_common.lua:187 lists "ShopFront/BtnBattleBg" and auto-applies Stretch to BtnBattleRim and BtnBattleLip.',
            'M.apply_btn_style styles BtnBattle as flatDouble (concentric 106005/106003/106001, no BtnBattleShine) across normal (#FF6900), coach (#FF9E2C), and disabled states, and tracks active fill/ink for set_battle_press.',
            'tick_coach in turtle_ui_shop.lua pulses all parts returned by common.get_button_parts(sf, "BtnBattle") between 1.0 and 1.035x when coach.target_kind == "battle", resetting to 1.0x when hovered or pressed.',
            'BtnBattleLabel text dynamically switches between "结束回合", "等待同步…", "正在开战…", and "等待对手…" via common.set_ui_text(..., "button").',
            'BtnBattleHit:SetActive(not starting and not syncing) + can_click checks `not app.room_battle_input_blocked()` + dispatch() triggers solo battle curtain on "ShopFront/BtnBattleHit".',
            'SHOP_HIDE_FOR_PETPEDIA in turtle_ui_overlays.lua explicitly hides BtnBattleRim/Lip/Bg/Icon/Label (flatDouble, BtnBattleShine reclaimed) — any renamed/added sub-part MUST be added there too!',
          ],
    };
  };

  const rolesFor = prefix => shopLastBank.filter(r => r.startsWith(`Stage/ShopFront/${prefix}`));
  return {
    BtnReroll: makeButtonTrace('BtnReroll', rolesFor('BtnReroll')),
    BtnBattle: makeButtonTrace('BtnBattle', rolesFor('BtnBattle')),
  };
}

// Simulate PageBank rebalancing math (read-only verification of capacity options)
function evaluateReclamationScenarios(projection, bankCapacities, soloTotalControls) {
  const bankMatrix = bankCapacities.map((cap, bIdx) => {
    const perView = {};
    const maxUsed = [0, 0, 0];
    for (const view of VIEW_ORDER) {
      const roles = projection.views[view].banks[bIdx];
      const counts = SLOT_KINDS.map(k => roles.filter(r => projection.nodes[r].kind === k).length);
      perView[view] = { image: counts[0], text: counts[1], cursorArea: counts[2], total: roles.length };
      for (let k = 0; k < 3; k++) maxUsed[k] = Math.max(maxUsed[k], counts[k]);
    }
    return {
      bank: `PageBank${bIdx + 1}`,
      capacity: { image: cap[0], text: cap[1], cursorArea: cap[2], total: cap[0] + cap[1] + cap[2] },
      perView,
      maxAcrossAllViews: {
        image: maxUsed[0],
        text: maxUsed[1],
        cursorArea: maxUsed[2],
        total: maxUsed[0] + maxUsed[1] + maxUsed[2],
      },
      trueGlobalSpare: {
        image: cap[0] - maxUsed[0],
        text: cap[1] - maxUsed[1],
        cursorArea: cap[2] - maxUsed[2],
      },
    };
  });

  // Check total demand per view across all banks
  const totalsByView = {};
  for (const view of VIEW_ORDER) {
    const allRoles = projection.views[view].banks.flat();
    totalsByView[view] = {
      image: allRoles.filter(r => projection.nodes[r].kind === 'image').length,
      text: allRoles.filter(r => projection.nodes[r].kind === 'text').length,
      cursorArea: allRoles.filter(r => projection.nodes[r].kind === 'cursorArea').length,
      total: allRoles.length,
    };
  }
  const totalBankCaps = {
    image: bankCapacities.reduce((s, c) => s + c[0], 0),
    text: bankCapacities.reduce((s, c) => s + c[1], 0),
    cursorArea: bankCapacities.reduce((s, c) => s + c[2], 0),
    total: bankCapacities.reduce((s, c) => s + c[0] + c[1] + c[2], 0),
  };
  const currentBankSlotSum = totalBankCaps.total;
  const nonBankControls = soloTotalControls - currentBankSlotSum;

  // Verify Scenario: dropping TopHud/BtnCodexShine (1 image in PageBank2 for both shop & battle)
  // Shop PageBank2 images: 23 -> 22; Battle PageBank2 images: 22 -> 21; Lobby: 12; Settlement: 5; Petpedia: 1
  // => PageBank2 image cap can shrink 23 -> 22 (-1), freeing +1 image for PageBank7 (15 -> 16), Net = 0!
  const topHudCodexShineInShop = projection.views.shop.banks[1].includes('Stage/TopHud/BtnCodexShine');
  const topHudCodexShineInBattle = projection.views.battle.banks[1].includes('Stage/TopHud/BtnCodexShine');

  // Verify Scenario: dropping RowHead1..4 in Petpedia (4 logical texts)
  const petpediaRowHeads = projection.views.petpedia.banks.flat().filter(r => /RowHead[1-4]$/.test(r));

  // Programmatically simulate candidate BANK_CAPACITIES against all 5 views (read-only)
  const simulateBankCaps = (caps, dropRoles = [], extraShopBank7Images = 0) => {
    const testNodes = { ...projection.nodes };
    for (const r of dropRoles) delete testNodes[r];
    for (let i = 0; i < extraShopBank7Images; i++) {
      testNodes[`Stage/ShopFront/PoCExtraImg${i + 1}`] = { kind: 'image', position: [0, 0], size: [10, 10] };
    }
    const filterList = list => list.filter(r => !dropRoles.includes(r));
    const shopRoles = [...filterList(projection.views.shop.banks.flat()), ...Array.from({ length: extraShopBank7Images }, (_, i) => `Stage/ShopFront/PoCExtraImg${i + 1}`)];
    const battleBaseRoles = filterList(
      projection.views.battle.banks.flat().filter(r => !/^Stage\/(?:TeamFront\/Team|OfferFront\/Offer)[1-5]\/Hit$/u.test(r)),
    );
    const battleHitRoles = projection.views.shop.banks.flat().filter(r => /^Stage\/(?:TeamFront\/Team|OfferFront\/Offer)[1-5]\/Hit$/u.test(r));
    const settlementRoles = filterList(projection.views.settlement.banks.flat());
    const lobbyRoles = filterList(projection.views.lobby.banks.flat());
    const petpediaRoles = filterList(projection.views.petpedia.banks.flat());

    const runAssign = (roles, cuts) => {
      let next = 0;
      const banks = caps.map(cap => {
        const rem = [...cap];
        const slice = [];
        while (next < roles.length) {
          if (slice.length && cuts.includes(roles[next])) break;
          const t = SLOT_KINDS.indexOf(testNodes[roles[next]].kind);
          if (rem[t] === 0) break;
          slice.push(roles[next++]);
          rem[t]--;
        }
        return slice;
      });
      return { ok: next === roles.length, remaining: roles.length - next, banks };
    };

    const runCatalog = (roles, title) => {
      const ti = roles.indexOf(title);
      if (ti <= 0) return { ok: false };
      const banks = caps.map(() => []);
      banks[0] = roles.slice(0, ti);
      const fg = roles.slice(ti);
      for (const [t, k] of SLOT_KINDS.entries()) {
        if (banks[0].filter(r => testNodes[r].kind === k).length > caps[0][t]) return { ok: false };
        const pend = fg.filter(r => testNodes[r].kind === k);
        for (let i = 1; i < banks.length; i++) banks[i].push(...pend.splice(0, caps[i][t]));
        if (pend.length) return { ok: false };
      }
      return { ok: true, banks };
    };

    const rShop = runAssign(shopRoles, ['Stage/ShopFront/BtnRerollRim']);
    const rBattle = runAssign(battleBaseRoles, ['Stage/TeamFront/Team1/LvPill', 'Stage/BattleFront/BtnPrevBg']);
    const rSettlement = runAssign(settlementRoles, []);
    const rLobby = runAssign(lobbyRoles, []);
    const rPetpedia = runCatalog(petpediaRoles, 'Stage2/PetpediaFront/CodexTabs/Heading');

    const shopTooltipAfter = rShop.banks.findIndex(s => s[0] === 'Stage/ShopFront/BtnRerollRim');
    const battleWorldStart = rBattle.banks.findIndex(s => s[0] === 'Stage/TeamFront/Team1/LvPill');
    const battleTooltipAfter = rBattle.banks.findIndex(s => s[0] === 'Stage/BattleFront/BtnPrevBg');
    let battleHitsAvail = 0;
    if (battleWorldStart > 0 && battleTooltipAfter > battleWorldStart) {
      for (let i = battleWorldStart; i < battleTooltipAfter; i++) {
        battleHitsAvail += caps[i][2] - rBattle.banks[i].filter(r => testNodes[r].kind === 'cursorArea').length;
      }
    }
    const lastIdx = caps.length - 1;
    const bankSlotSum = caps.reduce((s, c) => s + c[0] + c[1] + c[2], 0);
    const maxBankChildren = Math.max(...caps.map(c => c[0] + c[1] + c[2]));
    const pageBank7Children = caps[lastIdx][0] + caps[lastIdx][1] + caps[lastIdx][2];
    const allViewsOk =
      rLobby.ok &&
      rShop.ok &&
      shopTooltipAfter === lastIdx &&
      rBattle.ok &&
      battleWorldStart === 2 &&
      battleTooltipAfter === 4 &&
      battleHitsAvail >= battleHitRoles.length &&
      rSettlement.ok &&
      rPetpedia.ok &&
      maxBankChildren <= MAX_DIRECT_CHILDREN;

    return {
      allViewsOk,
      caps,
      bankSlotSum,
      totalPhysicalControls: nonBankControls + bankSlotSum,
      deltaPhysicalControls: bankSlotSum - currentBankSlotSum,
      maxBankChildren,
      pageBank3Children: caps[2][0] + caps[2][1] + caps[2][2],
      pageBank7Children,
      invariants: {
        shopTooltipAfter,
        battleWorldStart,
        battleTooltipAfter,
        battleWorldHitsAvailable: battleHitsAvail,
        battleWorldHitsRequired: battleHitRoles.length,
        lobbyOk: rLobby.ok,
        shopOk: rShop.ok,
        battleOk: rBattle.ok && battleHitsAvail >= battleHitRoles.length,
        settlementOk: rSettlement.ok,
        petpediaOk: rPetpedia.ok,
      },
    };
  };

  const withDelta = deltas => bankCapacities.map((c, idx) => {
    const d = deltas[idx] || [0, 0, 0];
    return [c[0] + d[0], c[1] + d[1], c[2] + d[2]];
  });
  const lastCapIdx = bankCapacities.length - 1;

  const verifiedRebalanceOptions = {
    optionA_currentLayoutBaseline: {
      label: 'Option A: Current BANK_CAPACITIES with zero bank changes',
      simulation: simulateBankCaps(bankCapacities, [], 0),
    },
    optionB_zeroWidgetLossTextRebalance: {
      label: 'Option B: Rebalance BANK_CAPACITIES (-1 text Bank2, -1 text Bank3 -> +2 images last bank; ZERO logical widgets removed)',
      simulation: simulateBankCaps(withDelta({ 1: [0, -1, 0], 2: [0, -1, 0], [lastCapIdx]: [2, 0, 0] }), [], 2),
    },
    optionC_dropTopHudCodexShineSwap: {
      label: 'Option C: Remove TopHud/BtnCodexShine (-1 img Bank2 -> +1 img last bank; unifies top-right icon buttons with BtnSettings/BtnLobby)',
      simulation: simulateBankCaps(withDelta({ 1: [-1, 0, 0], [lastCapIdx]: [1, 0, 0] }), ['Stage/TopHud/BtnCodexShine'], 1),
    },
    optionD_combinedBPlusC: {
      label: 'Option D: Combine Option B + Option C (+3 images in last bank, net 0 physical controls)',
      simulation: simulateBankCaps(withDelta({ 1: [-1, -1, 0], 2: [0, -1, 0], [lastCapIdx]: [3, 0, 0] }), ['Stage/TopHud/BtnCodexShine'], 3),
    },
  };

  return {
    bankMatrix,
    totalsByView,
    totalBankCaps,
    crossViewSurplusAnalysis: {
      bankImagesGlobalSpareAcrossViews: totalBankCaps.image - Math.max(...VIEW_ORDER.map(v => totalsByView[v].image)),
      bankTextsGlobalSpareAcrossViews: totalBankCaps.text - Math.max(...VIEW_ORDER.map(v => totalsByView[v].text)),
      bankHitsGlobalSpareAcrossViews: totalBankCaps.cursorArea - Math.max(...VIEW_ORDER.map(v => totalsByView[v].cursorArea)),
      note: 'Derived dynamically from live buildTurtleSoloLayout() PageBank1..7 capacities.',
    },
    verifiedMathChecks: {
      topHudCodexShinePresentInShopBank2: topHudCodexShineInShop,
      topHudCodexShinePresentInBattleBank2: topHudCodexShineInBattle,
      removingTopHudCodexShineFreesPageBank2ImageCap: topHudCodexShineInShop && topHudCodexShineInBattle,
      petpediaRowHeadsPresent: petpediaRowHeads,
      petpediaRowHeadsAlwaysHiddenInSolo: 'platform/turtle_ui_overlays.lua (if ped.unlock_rounds / ped.tier_rows -> ivis(rh, false))',
      verifiedRebalanceOptions,
    },
  };
}

function main() {
  const { outPath, buildJsonPath } = parseArgs(process.argv.slice(2));
  const candidateBuild = buildJsonPath ? JSON.parse(fs.readFileSync(buildJsonPath, 'utf8')) : null;
  const { layout, projection } = buildTurtleSoloLayout('AutoPetsTurtleV3', 'auto_pets_turtle_v3');
  const bankCapacities = deriveBankCapacities(layout);
  const soloMetrics = countLayoutMetrics(layout);

  // Cross-check dual-group layout too
  const dualMain = buildTurtleLayout('AutoPetsTurtleV3', 'auto_pets_turtle_v3', { friendDuel: true, soloPresentation: false });
  const dualOverlay = buildTurtleOverlayLayout('AutoPetsTurtleV3Overlay', { inlineResults: false, soloPresentation: false });
  const dualMainMetrics = countLayoutMetrics(dualMain);
  const dualOverlayMetrics = countLayoutMetrics(dualOverlay);

  assert.ok(soloMetrics.total <= SOLO_WIDGET_BUDGET_CAP, `Solo layout total ${soloMetrics.total} exceeds SOLO_WIDGET_BUDGET_CAP (${SOLO_WIDGET_BUDGET_CAP})`);
  assert.ok(soloMetrics.maxChildren <= MAX_DIRECT_CHILDREN, `Solo layout maxChildren ${soloMetrics.maxChildren} exceeds MAX_DIRECT_CHILDREN (${MAX_DIRECT_CHILDREN})`);

  // Build reverse mapping: physicalPath -> [{ view, role, owner, bank, bankIndex, siblingIndex }]
  const physicalToRoles = new Map();
  const addRole = (physPath, entry) => {
    if (!physicalToRoles.has(physPath)) physicalToRoles.set(physPath, []);
    physicalToRoles.get(physPath).push(entry);
  };

  for (const view of VIEW_ORDER) {
    const v = projection.views[view];
    v.banks.forEach((bank, bIdx) => {
      const counts = { image: 0, text: 0, cursorArea: 0 };
      bank.forEach((rolePath, sibIdx) => {
        const kind = projection.nodes[rolePath].kind;
        counts[kind]++;
        const phys = `Stage/PageChrome/PageBank${bIdx + 1}/${SLOT_NAMES[kind]}${counts[kind]}`;
        addRole(phys, {
          view,
          role: rolePath,
          projectionType: 'page_bank',
          bank: `PageBank${bIdx + 1}`,
          siblingIndex: sibIdx,
        });
      });
    });
    v.underlays.forEach((rolePath, uIdx) => {
      const phys = `Stage/PageUnderlays/Image${uIdx + 1}`;
      addRole(phys, {
        view,
        role: rolePath,
        projectionType: 'page_underlay',
        underlayIndex: uIdx + 1,
      });
    });
  }

  for (const [logicalPath, physPath] of Object.entries(projection.static)) {
    const spec = projection.nodes[logicalPath];
    const owner = spec?.owner ?? null;
    addRole(physPath, {
      view: owner || 'static_shared',
      role: logicalPath,
      projectionType: owner ? `static_multiplexed:${owner}` : 'static_alias',
    });
  }

  // Parse Lua files
  const soloLuaEntries = SOLO_LUA_FILES.map(readSoloLuaLines);
  const nonSoloLuaEntries = NON_SOLO_LUA_FILES.map(readSoloLuaLines);
  const luaBindings = parseLuaBindings(soloLuaEntries);

  // Walk the entire physical tree
  const widgets = [];
  const containers = [];
  const zoneCounts = {};

  function computeSubtreeSize(node) {
    let size = 1;
    for (const c of node.children || []) size += computeSubtreeSize(c);
    return size;
  }

  let seqId = 0;
  function walk(node, parentPath, depth) {
    seqId++;
    const physicalPath = parentPath ? (parentPath === 'AutoPetsTurtleV3' ? node.name : `${parentPath}/${node.name}`) : node.name;
    const isRoot = depth === 0;
    const kind = isRoot ? 'root' : node.kind;
    const children = node.children || [];
    const zone = classifyZone(physicalPath);
    zoneCounts[zone] = (zoneCounts[zone] || 0) + 1;

    const mappedRoles = [
      ...(physicalToRoles.get(physicalPath) || []),
      ...inferExtraSubModeRoles(physicalPath).map(x => ({
        view: x.view,
        role: x.role,
        projectionType: 'runtime_submode_reuse',
        note: x.note,
      })),
    ];

    // If physicalPath is inside Tooltip, ShopDetail, BattleMenu, Overlays, StandingsTable, StandingsCrown
    // and has no explicit entry in projection.static, record its inherited logical path
    if (mappedRoles.length === 0) {
      if (physicalPath.startsWith('Stage/PageChrome/Tooltip/')) {
        const logical = 'Stage/ShopFront/Tooltip/' + physicalPath.slice('Stage/PageChrome/Tooltip/'.length);
        mappedRoles.push({ view: 'shop/battle/petpedia', role: logical, projectionType: 'static_subtree_of_Tooltip' });
      } else if (physicalPath.startsWith('OverlayChrome/')) {
        const logical = 'Stage2/' + physicalPath.slice('OverlayChrome/'.length);
        const defaultView = physicalPath.startsWith('OverlayChrome/ShopDetail')
          ? 'shop/battle'
          : physicalPath.startsWith('OverlayChrome/BattleMenu')
            ? 'battle_menu'
            : physicalPath.startsWith('OverlayChrome/Standings')
              ? 'standings (solo_room/settlement)'
              : 'overlays';
        mappedRoles.push({ view: defaultView, role: logical, projectionType: 'static_subtree_of_OverlayChrome' });
      } else if (physicalPath.startsWith('Stage/')) {
        mappedRoles.push({ view: 'all_views_stage', role: physicalPath, projectionType: 'static_stage_node' });
      }
    }

    const baseNode = {
      seqId,
      name: node.name,
      physicalPath,
      parentPath: parentPath || null,
      depth,
      kind,
      zone,
      directChildCount: kind === 'container' || kind === 'root' ? children.length : 0,
      subtreeSize: computeSubtreeSize(node),
      position: node.position ?? null,
      size: node.size ?? null,
      scale: node.scale ?? null,
      rotation: node.rotation ?? null,
      opacity: node.opacity ?? null,
      initialActive: node.active !== false,
      initialVisible: node.visible !== false,
      assetId: node.image ?? null,
      assetNames: node.image ? (IMG_NAMES_BY_ID.get(node.image) || []) : [],
      authoredColor: node.colour ?? node.text?.colour ?? null,
      textSpec: node.text ?? null,
    };

    const confidenceInfo = classifyBindingConfidence(baseNode, mappedRoles, luaBindings);
    const luaRefs = collectNodeLuaRefs(baseNode, mappedRoles, luaBindings);
    const mutualExclusionGroups = getMutualExclusionGroups(physicalPath, mappedRoles);

    const hasInputListener =
      kind === 'cursorArea' ||
      mappedRoles.some(r => projection.nodes[r.role]?.kind === 'cursorArea') ||
      luaRefs.some(r => r.kind === 'input_listener');

    const widgetEntry = {
      ...baseNode,
      mappedRoles,
      mutualExclusionGroups,
      hasInputListener,
      bindingConfidence: confidenceInfo.confidence,
      bindingReason: confidenceInfo.reason,
      dynamicMechanism: confidenceInfo.dynamicMechanism,
      luaRefCount: luaRefs.length,
      luaRefs: luaRefs.slice(0, 20), // keep JSON bounded while preserving full trace in dedicated sections
    };

    widgets.push(widgetEntry);

    if (kind === 'container' || kind === 'root') {
      const capStatus =
        children.length >= MAX_DIRECT_CHILDREN
          ? 'AT_HARD_CAP'
          : children.length >= 44
            ? 'CRITICAL_NEAR_CAP'
            : children.length >= 32
              ? 'ELEVATED'
              : 'NORMAL';
      containers.push({
        physicalPath,
        name: node.name,
        zone,
        directChildCount: children.length,
        headroomTo48Cap: MAX_DIRECT_CHILDREN - children.length,
        subtreeSize: baseNode.subtreeSize,
        capStatus,
        childrenByKind: {
          container: children.filter(c => c.kind === 'container').length,
          image: children.filter(c => c.kind === 'image').length,
          text: children.filter(c => c.kind === 'text').length,
          cursorArea: children.filter(c => c.kind === 'cursorArea').length,
        },
      });
    }

    for (const c of children) {
      walk(c, physicalPath, depth + 1);
    }
  }

  walk({ name: layout.name, kind: 'root', children: layout.controls }, null, 0);
  assert.equal(widgets.length, soloMetrics.total, `Expected ${soloMetrics.total} physical widgets, got ${widgets.length}`);

  containers.sort((a, b) => b.directChildCount - a.directChildCount || a.physicalPath.localeCompare(b.physicalPath));

  // Confidence summary
  const confidenceSummary = {};
  const unknownDynamicWidgets = [];
  for (const w of widgets) {
    confidenceSummary[w.bindingConfidence] = (confidenceSummary[w.bindingConfidence] || 0) + 1;
    if (w.bindingConfidence === 'unknown_dynamic') {
      unknownDynamicWidgets.push({
        physicalPath: w.physicalPath,
        kind: w.kind,
        zone: w.zone,
        dynamicMechanism: w.dynamicMechanism,
        reason: w.bindingReason,
        mappedRoleCount: w.mappedRoles.length,
      });
    }
  }

  // Group unknown_dynamic by family for readable reporting
  const unknownDynamicFamilies = new Map();
  for (const item of unknownDynamicWidgets) {
    let family = item.zone;
    if (/^Stage\/PortraitPool\/Slot\d+\/Layer\d+$/.test(item.physicalPath)) family = 'PortraitPool/Slot1..13/Layer1..N';
    else if (/^Stage\/PortraitPool\/Slot\d+$/.test(item.physicalPath)) family = 'PortraitPool/Slot1..13';
    else if (/^Stage\/PageChrome\/Tooltip\/PreviewPortrait\/Layer\d+$/.test(item.physicalPath)) family = 'Tooltip/PreviewPortrait/Layer1..44';
    else if (/^OverlayChrome\/ShopDetail\/Layer\d+$/.test(item.physicalPath)) family = 'ShopDetail/Layer1..44';
    else if (/^Stage\/PageChrome\/PageBank\d+\//.test(item.physicalPath)) family = 'PageBank1..7 (indexed logical roles)';
    else if (/^Stage\/PageUnderlays\/Image\d+$/.test(item.physicalPath)) family = 'PageUnderlays/Image1..13';
    else if (/^OverlayChrome\/StandingsTable\/Row\d+/.test(item.physicalPath)) family = 'StandingsTable/Row1..8*';
    else if (/^OverlayChrome\/RankAndAimIcons\/Row\d+/.test(item.physicalPath)) family = 'RankAndAimIcons/Row1..8*';
    else if (/^OverlayChrome\/Overlays\/OverlayPlate\d+$/.test(item.physicalPath)) family = 'Overlays/OverlayPlate1..7';
    else if (/^Stage\/SceneBg\/RoadLower\//.test(item.physicalPath)) family = 'SceneBg/RoadLower/*';
    else if (/^Stage\/Heart[1-5]$/.test(item.physicalPath)) family = 'Stage/Heart1..5';
    else if (/^Stage\/SceneBg\/GrassStripe[12]$/.test(item.physicalPath)) family = 'SceneBg/GrassStripe1..2';
    if (!unknownDynamicFamilies.has(family)) {
      unknownDynamicFamilies.set(family, {
        family,
        count: 0,
        dynamicMechanism: item.dynamicMechanism,
        samplePaths: [],
      });
    }
    const f = unknownDynamicFamilies.get(family);
    f.count++;
    if (f.samplePaths.length < 4) f.samplePaths.push(item.physicalPath);
  }

  // Bottom-bar bank full slot-by-slot trace across ALL 5 views
  const bottomBankPath = `Stage/PageChrome/PageBank${bankCapacities.length}`;
  const pageBank7DeepTrace = widgets
    .filter(w => w.parentPath === bottomBankPath)
    .map(w => {
      const byView = {};
      for (const view of VIEW_ORDER) {
        const hit = w.mappedRoles.find(r => r.view === view);
        byView[view] = hit ? { role: hit.role, siblingIndex: hit.siblingIndex } : null;
      }
      return {
        physicalPath: w.physicalPath,
        name: w.name,
        kind: w.kind,
        bindingConfidence: w.bindingConfidence,
        byView,
      };
    });

  // Shop view full bank trace (PageBank1..N)
  const shopBanksFullTrace = {};
  for (let b = 0; b < bankCapacities.length; b++) {
    const bankName = `PageBank${b + 1}`;
    const roles = projection.views.shop.banks[b];
    const counts = { image: 0, text: 0, cursorArea: 0 };
    shopBanksFullTrace[bankName] = {
      capacity: {
        image: bankCapacities[b][0],
        text: bankCapacities[b][1],
        cursorArea: bankCapacities[b][2],
        total: bankCapacities[b][0] + bankCapacities[b][1] + bankCapacities[b][2],
      },
      shopUsed: {
        image: roles.filter(r => projection.nodes[r].kind === 'image').length,
        text: roles.filter(r => projection.nodes[r].kind === 'text').length,
        cursorArea: roles.filter(r => projection.nodes[r].kind === 'cursorArea').length,
        total: roles.length,
      },
      slots: roles.map((role, idx) => {
        const spec = projection.nodes[role];
        counts[spec.kind]++;
        const phys = `Stage/PageChrome/${bankName}/${SLOT_NAMES[spec.kind]}${counts[spec.kind]}`;
        return {
          siblingIndex: idx,
          physicalPath: phys,
          logicalRole: role,
          kind: spec.kind,
          position: spec.position,
          size: spec.size,
          assetId: spec.image ?? null,
          assetNames: spec.image ? (IMG_NAMES_BY_ID.get(spec.image) || []) : [],
          authoredColor: spec.colour ?? spec.text?.colour ?? null,
        };
      }),
    };
  }

  const reclamationAnalysis = evaluateReclamationScenarios(projection, bankCapacities, soloMetrics.total);
  const pocButtonTrace = buildPocButtonDeepTrace(projection, soloLuaEntries);

  const buildCrossCheck = {
    buildJsonProvided: Boolean(candidateBuild),
    buildJsonPath: buildJsonPath ? path.relative(REPO_ROOT, buildJsonPath) : null,
    sourceRevision: candidateBuild?.sourceRevision ?? null,
    buildId: candidateBuild?.buildId ?? null,
    gilFilename: candidateBuild?.deliveryFilename ?? null,
    gilSha256: candidateBuild?.sha256 ?? null,
    gilBytes: candidateBuild?.bytes ?? null,
    buildProfile: candidateBuild?.buildProfile ?? null,
    uiTopology: candidateBuild?.uiTopology ?? null,
    soloLayoutMetrics: soloMetrics,
    soloBudgetCap: SOLO_WIDGET_BUDGET_CAP,
    maxDirectChildrenCap: MAX_DIRECT_CHILDREN,
    derivedBankCapacities: bankCapacities,
    matchesBuildJson: candidateBuild
      ? soloMetrics.total === candidateBuild.totalControlCount && soloMetrics.maxChildren === candidateBuild.maxChildren
      : null,
    dualGroupReferenceMetrics: {
      main: dualMainMetrics,
      mainCap: WIDGET_BUDGET_CAP,
      overlay: dualOverlayMetrics,
      overlayCap: OVERLAY_WIDGET_BUDGET_CAP,
      combinedTotal: dualMainMetrics.total + dualOverlayMetrics.total,
      combinedCap: TOTAL_WIDGET_BUDGET_CAP,
    },
  };

  const output = {
    schema: 1,
    generatedAt: new Date().toISOString(),
    generatorScript: 'scripts/extract-widget-ownership.mjs',
    buildCrossCheck,
    luaFilesAnalyzed: {
      soloIncluded: SOLO_LUA_FILES,
      excludedFromSoloBuild: NON_SOLO_LUA_FILES,
      totalClickListenersParsed: luaBindings.clickListeners.length,
      totalDynamicLookupSitesParsed: luaBindings.dynamicPatterns.length,
    },
    summary: {
      totalPhysicalControls: widgets.length,
      byKind: {
        root: widgets.filter(w => w.kind === 'root').length,
        container: widgets.filter(w => w.kind === 'container').length,
        image: widgets.filter(w => w.kind === 'image').length,
        text: widgets.filter(w => w.kind === 'text').length,
        cursorArea: widgets.filter(w => w.kind === 'cursorArea').length,
      },
      byZone: zoneCounts,
      byBindingConfidence: confidenceSummary,
      containersAtHardCap48: containers.filter(c => c.directChildCount === MAX_DIRECT_CHILDREN).map(c => c.physicalPath),
      containersNearHardCap44To47: containers
        .filter(c => c.directChildCount >= 44 && c.directChildCount < MAX_DIRECT_CHILDREN)
        .map(c => ({ physicalPath: c.physicalPath, directChildCount: c.directChildCount })),
    },
    containers,
    pageBankOccupancyMatrix: reclamationAnalysis.bankMatrix,
    pageBankViewTotals: reclamationAnalysis.totalsByView,
    pageBankTotalCapacities: reclamationAnalysis.totalBankCaps,
    crossViewSurplusAnalysis: reclamationAnalysis.crossViewSurplusAnalysis,
    verifiedMathChecks: reclamationAnalysis.verifiedMathChecks,
    pageBank7DeepTrace,
    shopBanksFullTrace,
    pocButtonRuntimeTrace: pocButtonTrace,
    unknownDynamicSummary: {
      totalCount: unknownDynamicWidgets.length,
      families: [...unknownDynamicFamilies.values()].sort((a, b) => b.count - a.count),
      allPaths: unknownDynamicWidgets,
    },
    widgets,
  };

  fs.mkdirSync(path.dirname(outPath), { recursive: true });
  fs.writeFileSync(outPath, JSON.stringify(output, null, 2) + '\n', 'utf8');

  console.log('=== Widget Ownership Extraction Complete ===');
  console.log(`Output: ${outPath}`);
  console.log(`Total physical controls: ${widgets.length} / ${SOLO_WIDGET_BUDGET_CAP} (official group limit)${candidateBuild ? ` (BUILD.json match: ${buildCrossCheck.matchesBuildJson})` : ''}`);
  console.log(`Max direct children: ${soloMetrics.maxChildren} / ${MAX_DIRECT_CHILDREN}`);
  console.log('Derived BANK_CAPACITIES:', JSON.stringify(bankCapacities));
  console.log('By kind:', output.summary.byKind);
  console.log('By zone:', output.summary.byZone);
  console.log('By bindingConfidence:', output.summary.byBindingConfidence);
  console.log('At 48-cap:', output.summary.containersAtHardCap48);
  console.log('Near 48-cap (44-47):', output.summary.containersNearHardCap44To47.length, 'containers');
  console.log('Unknown dynamic families:', [...unknownDynamicFamilies.values()].map(f => `${f.family}=${f.count}`).join(', '));
}

main();
