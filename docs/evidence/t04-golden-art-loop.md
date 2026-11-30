# T04 · Gate 2 动物与素材黄金样板纯 2D 收敛报告（Dream-Loop）

> **角色**：T04 · 动物与素材美术总监（Gate 2 黄金样板）  
> **工作分支**：`feat/turtle-v3-miliastra`（基线 `b08258a`）  
> **对标标准**：Gate 1 预算账本（`docs/evidence/turtle-v4-budget-ledger.md`）、T07 独立盲审裁决（`docs/evidence/t07-gate1-design-selection.md`）与 Steam 原版《Super Auto Pets》（`official-shop.jpg`、`official-battle.jpg`）  
> **方法说明**：核查本机环境未安装独立 `dream-loop` `SKILL.md`，按指令严格执行基于 `C:\Users\Administrator\.codex\skills\design-iterator\SKILL.md` 的等效纯 2D 收敛闭环（**目标特征 → 原生矢量图元 → 多背景/多尺寸/剪影实绘 → 肉眼差距诊断 → 定向精修 → 再渲染**），共计完成 **3 轮收敛迭代** + **Beyond Simulator 真实原生实绘一致性验证**。

---

## 1. 全新统一 v4 绘本风纯 2D 美术语言（Golden Style Spec）

为彻底告别旧版 16 层“硬边几何 / 方形机械感”并根治 T07 指出的红土峡谷边缘粘连问题，本轮确立 6 条可批量复用于全 106 资产的纯 2D 美术规范：

1. **零外链纯原生矢量图元（`100001..100006` + `rotZ` + `alpha`）**：
   - 7 项黄金样板全部使用千星内置原生矢量图元（`100001` 矩形、`100002` 圆/椭圆、`100003` 三角形、`100004` 四角星、`100005` 五角星、`100006` 圆环），配合整数 `rotZ`（Y-up 逆时针 `-360..360°`）与可选 `alpha`（`0..255`）。
   - `art_palette.lua` 保持 100% 向下兼容旧版 8 元数组与 `106025`，并新增 `C`/`circle`、`T`/`tri`、`S4`、`S5`、`Ring`、`sticker_rim = 0xFFFDF5`、`blush = 0xF596A8`、`shadow_tint = 0x4A3228`、`palette.food`、`palette.perk` 及旋转安全盒校验（44×44 安全盒零溢出）。
   - 在 Beyond Simulator 离线环境下实测 **`nonPrimitiveSpriteCount = 0`**，无需任何远程贴图即可在任意缩放下呈现锐利抗锯齿矢量画质。
2. **底置无缝暖白贴纸外描边（`#FFFDF5` · `sticker_rim`）**：
   - 全部 `#FFFDF5` 贴纸外扩层（单边外扩约 `2px` 母版单位，在 66px 实机显示下约 `3px`）统一置于最底层（Layer Group 1），与所有躯干、耳、角、尾、足轮廓严密贴合。
   - 由于白边全部位于暗色描边之下，**绝不切断内部结构线**，形成一体成型的模切贴纸效果，在阳光草地（`#BDE9A1`）、暖木托盘（`#F3CF93`）与红土峡谷（`#D4956A`）三种背景上均实现 10/10 轮廓跳脱度。
3. **暖可可粗描边（`#1E1512`）+ 三阶绘本明暗**：
   - 主体采用暖棕黑粗轮廓（而非死黑），内部结合基础主色 + 左上柔光受光面 + 右下暖调暗部，呈现圆润立体的桌面绘本手感。
4. **Steam 独游级圆润 Q 版比例与生动表情**：
   - 用倾斜 `rotZ` 椭圆替代垂直棍腿与直立颈部，用 `100003` 锐利三角塑造猫耳/尾尖/盾锋，统一配备圆亮大眼（`#1E1512` + `#FFF9E8` 眼神高光）与 `#F596A8` 粉嫩腮红。
5. **色彩资产继承（100% 保留 `ART_BIBLE.md` 主辅色标）**：
   - 所有样板完整保留原有物种辨识色标（如 `camel` `#C78B51`/`#F9C57F`、`apple` `#E45158`/`#75AA49`、`melon` `#75CA7B`/`#D9ED87`），通过全部自动化色板断言。
6. **严守 Gate 1 分层肖像池硬红线**：
   - `turtle`（32L）与 `cat`（32L）精准控制在 **Tier-M ≤ 32L**；`camel`（37L）、`cow`（38L）、`deer`（38L）控制在 **Tier-C 32–38L**；`apple`（23L）与 `melon`（20L）控制在 **Tier-S ≤ 24L**。

---

## 2. 七项 Gate 2 黄金样板最终规格表

| 资产 ID | 类别 | 预算定位 | 旧版层数 | **v4 最终层数** | 使用原生图元 | `rotZ` / `alpha` | 核心视觉升级要点 |
| --- | --- | --- | ---: | ---: | --- | :---: | --- |
| **`turtle`** | 宠物（T4 吉祥物） | Tier-M（26–34L / ≤32L） | 14L | **32L** | `R(100001)`, `C(100002)`, `T(100003)` | `rotZ` | 明快嫩绿头足 + 祖母绿圆穹龟壳 + 分格壳纹缝线 + 奶油高光 + 暖金腹甲底边 + 翘头微笑腮红 + 暖白贴纸边 |
| **`camel`** | 宠物（T3 · T07 点名） | Tier-C（32–38L） | 16L | **37L** | `C(100002)` | `rotZ` | 告别僵硬棍腿直颈；`-18°` 优雅斜颈 + 毛茸双峰浅色顶毛 + 斜向软垫蹄足 + 小圆耳 + 饱满俏皮吻部与腮红 + 全包裹暖白边 |
| **`cow`** | 宠物（T5 · T07 点名） | Tier-C（32–38L） | 16L | **38L** | `C(100002)` | `rotZ` | 告别方形躯干与怪异黑条耳；圆润奶油身 + 有机可可斑 + 柔和弯角 + 成对耷拉柔耳 + 宽粉嫩大鼻吻与双鼻孔 + 金色小牛铃 |
| **`deer`** | 宠物（T4 · T07 点名） | Tier-C（32–38L） | 16L | **38L** | `C(100002)` | `rotZ` | 告别仙人掌粗黑枝；精致分叉鹿角配紧贴模切白边 + 优雅斜颈 + 温润梅花背斑 + 尖叶小耳 + 灵动大眼小黑鼻 + 雪白短尾 |
| **`cat`** | 宠物（T6 · 蓝方块重制） | Tier-M（26–34L / ≤32L） | 16L | **32L** | `R(100001)`, `C(100002)`, `T(100003)` | `rotZ` | `100003` 三角尖耳配粉红内耳 + 圆鼓奶油腮帮 + 倒三角粉鼻 + 收敛胡须 + 白色小猫袜 + 灵动弯钩尾 + 大眼高光腮红 |
| **`apple`** | 食物（T1） | Tier-S（18–24L） | 10L | **23L** | `R(100001)`, `C(100002)` | `rotZ` + `alpha` | 饱满双瓣红苹果 + `+28°` 翘叶与叶脉 + 弯曲木茎 + 顶窝暗影 + 半透明果皮光泽 + 左上双层高光 + 底部反光 |
| **`melon`** | 装备（T6 西瓜盾） | Tier-S（14–20L） | 12L | **20L** | `C(100002)`, `T(100003)`, `S4(100004)` | `rotZ` + `alpha` | 彻底重构为厚重盾形西瓜护甲：深绿条纹瓜皮 + 顶切嫩绿内皮与粉红瓜瓤 + 3 粒黑籽 + 半透高光 + 四角星闪光 + 暖白边 |

---

## 3. 纯 2D Dream-Loop 三轮收敛迭代日志

### Baseline（基线诊断）
- **实绘产物**：`docs/evidence/golden-art/baseline-before-after.png`
- **诊断问题**：
  1. `turtle` 仅 14L，头壳同色发闷，壳面仅有一道竖绿条，无微笑与层次。
  2. `camel` 垂直黑矩形棍腿 + 90° 僵硬垂直颈部，在暖木/红土背景边缘完全粘连。
  3. `cow` 头部上方横穿一条 `32×7` 黑色长椭圆充当耳朵，矩形腿呆板，粉鼻无鼻孔。
  4. `deer` 鹿角呈粗黑十字仙人掌，身体像褐色土豆，与红土峡谷撞色严重。
  5. `cat` 椭圆耳像兔子包，缺三角尖耳、内耳粉、胡须与猫鼻，整体呈扁平灰蓝块。
  6. `apple` 平放椭圆叶 + 僵直矩形柄，果面高光生硬。
  7. `melon` 形似绿色高脚罐/白菜，完全无法一眼辨识为西瓜护甲盾。

### Round 1（结构重建与贴纸语言建立）
- **实绘产物**：`docs/evidence/golden-art/round1-before-after.png`
- **实施变更**：升级 `art_palette.lua` 并引入底置 `#FFFDF5` 暖白贴纸层、斜向 `rotZ` 形态、三阶绘本明暗、腮红与眼神光；7 项样板全部改用 `100001..100004` 原生矢量图元重建。
- **肉眼审图差距分析（发现的 7 项具体瑕疵）**：
  1. `turtle`：微笑黑块稍粗，刚好切在腮红中间；壳面 3 个椭圆略显孤立，缺少分格壳纹缝线。
  2. `camel`：小圆耳与尾巴尖端超出白边范围出现“裸露黑边”；脚底白边偏薄；头部略扁小。
  3. `cow`：三角牛角过尖略显凶；右侧缺少对称小耳；尾巴略微探出白边外缘。
  4. `deer`：鹿角后方的 2 个大圆白块像“棉花团”，不够贴合分叉鹿角轮廓；眼睛可更大更水灵。
  5. `cat`：左右脚掌是纯黑椭圆缺白袜细节；右侧胡须略微探出白边。
  6. `apple`：左上暖米色高光不透明度 100%，略显像块状贴片，缺果皮半透明质感与底部反光。
  7. `melon`：盾牌底尖过长偏像热气球/萝卜，顶部瓜瓤与瓜皮之间缺少清晰分界。

### Round 2（贴纸轮廓精修、表情与材质升维）
- **实绘产物**：`docs/evidence/golden-art/round2-before-after.png`
- **实施变更**：
  - `turtle`：头部抬高 `1px`，腮红左移至眼下与上扬细微笑完全分离，新增斜向深绿壳纹分格线与多层龟甲高光（32L）。
  - `camel`：为耳朵、尾尖、脚底补齐完整暖白贴纸包裹，加厚头部圆润度与吻部层次（38L）。
  - `cow`：将尖三角角改为柔和斜椭圆圆角，补全成对耷拉柔耳与尾尖白边（39L）。
  - `deer`：将鹿角白边重构为 4 条紧贴主干与分叉的模切细胶囊白边，增大水灵黑眼至 `5×6`（39L）。
  - `cat`：增加奶白小猫袜并缩短胡须（34L）。
  - `apple`：暖光层改用 `alpha = 165` 呈现玻璃感通透高光，新增底部暖红反光层（23L）。
  - `melon`：重构为宽肩稳重的盾形西瓜护甲，增加深色分界弧线包裹嫩绿内皮与粉红瓜瓤（20L）。
- **肉眼审图差距分析（最终收敛前微调点）**：
  1. `cow`（39L）与 `deer`（39L）超出目标上限 38L 仅 1 层。
  2. `camel` 与 `deer` 腹部中央的后远腿底部未被白边覆盖，在红土峡谷上露出 1 个微小无白边暗点。
  3. `cat`（34L）右侧胡须尖端仍轻触白边边缘，且优化至 `32L` 可 100% 适配 Tier-M 32L 槽位上限。

### Round 3（最终黄金定版 · 100% 预算与像素双收敛）
- **最终实绘产物**：
  - Python 高清多背景/多尺寸/剪影对比图：`docs/evidence/golden-art/golden-before-after.png`
  - Beyond Simulator 原生实绘验证图：`docs/evidence/golden-art/golden-sim-native.png`
- **实施变更**：
  - `camel`（38L → **37L**）与 `deer`（39L → **38L**）：移除腹部下方无白边包裹的远侧杂腿，底缘贴纸轮廓 100% 干净无缝。
  - `cow`（39L → **38L**）：精简远侧右耳内粉冗余层并微调耳位，右颊轮廓更利落。
  - `cat`（34L → **32L**）：胡须进一步内收至 `w=4` 完全位于白边内，精简不可见的 1×1 辅光与后脚内衬，完整保留白袜前爪、三角粉耳、粉鼻腮红与弯钩尾，**精准落入 Tier-M ≤ 32L**。
- **收敛判定**：7 项样板在 44px / 66px / 110px、三套背景（草地/暖木/红土）、左右镜像与单色剪影下均达到 Steam 独立游戏级清晰度与可爱度，**停止迭代，定版放行**。

---

## 4. Beyond Simulator 真实原生实绘与双 Lua 测试验证

### 4.1 Beyond Simulator 原生渲染一致性验证
通过 `python scripts/render-golden-art.py --tag golden --sim-native`（全程 `MILIASTRA_ALLOW_LIVE_WRITE=0`，在系统临时目录构建多脚本 `.gil` 并驱动真实 `platform/turtle_portrait_renderer.lua`）：
- **MCP 客户端脚本静态检查**：`checkErrors = 0`, `checkWarnings = 0`。
- **界面控件总数**：`955`（4 行 × 7 槽，含草地右向 110px、暖木右向 110px、红土镜像 110px、米底 66px，单组 `< 1,000` 硬上限）。
- **原生矢量图元核验**：`nonPrimitiveSpriteCount = 0`（7 项资产 100% 为原生内置矢量图元，零贴图缺失）。
- **肉眼像素级一致性对比**（`golden-before-after.png` vs `golden-sim-native.png`）：
  - `SetLocalRotation(0, 0, rot)` 逆时针旋转方向 100% 一致（龟尾、骆驼斜颈、鹿角分叉、猫耳尖、苹果叶、西瓜条纹零偏差）。
  - `SetLocalScale(-1, 1, 1)` 镜像翻转（红土峡谷整行）100% 精确镜像，颜色、透明度与层级遮挡关系零偏差。

### 4.2 双 Lua 5.3 / 5.4 与依赖纯净性回归
- **`lua5.4` 全部美术测试**：`test_art_a.lua`（37）、`test_art_b.lua`（31）、`test_art_c.lua`（27+11）、`test_art_106.lua`（106）全部通过。
- **`lua5.3` 全部美术测试**：上述 4 套测试全部通过。
- **`scripts/check-turtle.sh --fast`**：纯 Lua 依赖审计与全量回归通过（`art_palette.lua` 及全部 `art_turtle*.lua` 零平台/IO/禁区依赖）。

---

## 5. 产物清单
- 代码文件：
  - `src/autopets/art_palette.lua`
  - `src/autopets/art_turtle_t1_t3.lua`（仅精绘 `camel`）
  - `src/autopets/art_turtle_t4_t6.lua`（仅精绘 `turtle`、`deer`、`cow`、`cat`）
  - `src/autopets/art_turtle_items.lua`（仅精绘 `food.apple`、`perk.melon`）
  - `tests/turtle/test_art_106.lua`、`test_art_a.lua`、`test_art_b.lua`、`test_art_c.lua`
  - `scripts/render-golden-art.py`
- 视觉证据与迭代快照：
  - `docs/evidence/golden-art/baseline-before-after.png`
  - `docs/evidence/golden-art/round1-before-after.png`
  - `docs/evidence/golden-art/round2-before-after.png`
  - `docs/evidence/golden-art/golden-before-after.png`
  - `docs/evidence/golden-art/golden-sim-native.png`
- 本报告：`docs/evidence/t04-golden-art-loop.md`
