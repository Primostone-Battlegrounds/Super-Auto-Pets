# T07 · 《小动物自走棋》全量 106 项美术图鉴独立盲审报告

- **评审角色**：T07 独立美术总监（完全隔离上下文，零源码/开发文档阅读，纯视觉盲审）
- **对标基线**：Steam 原版《Super Auto Pets》官方商店图（`official-shop.jpg`）与对战图（`official-battle.jpg`）
- **审阅样本**：
  - 匿名图鉴 X：`docs/media/turtle-v4-atlas.png`
  - 匿名图鉴 Y：`docs/media/turtle-v3-atlas.png`
  - 重点放大核验图（草地/暖木/红土三底色 + 24px 装备槽 + 单色剪影）：
    - `docs/evidence/rollout-art/batch-a-t1-t3.png`
    - `docs/evidence/rollout-art/batch-b-t4-t6-tokens.png`
    - `docs/evidence/rollout-art/batch-c-items.png`

---

## 一、核心裁决摘要

| 评审项 | 结论 |
| :--- | :--- |
| **匿名 X vs Y 盲测胜出者** | **图鉴 X（`turtle-v4-atlas.png`）压倒性完胜**（全 7 项维度全面碾压图鉴 Y） |
| **图鉴 X 绝对品质评分（对标 Steam 原版 SAP）** | **8.6 / 10**（已跨入独立游戏成品绘本贴纸水准，104/106 项无硬伤） |
| **图鉴 Y 绝对品质评分（参考对照）** | **5.1 / 10**（明显方块原型感、无贴纸白边、扁平上色） |
| **历史问题资产 `perk.melon` 核验** | **已彻底修复通过**（圆润西瓜盔/碗造型，无越界尖刺，24px 清晰可辨） |
| **最终裁决** | **`REJECT_WITH_DEFECT_LIST`**（精准拦截 **2 项 P1 必改缺陷**：`perk.steak`、`token.zombie_cricket`；另附 3 项可选 P2 微调建议，其余 101 项直接过关） |

> **总监总评**：图鉴 X 相比图鉴 Y 是一次跨代级别的品质跃迁——从“几何积木拼装的程序员原型”真正进化到了接近 Steam 原版 SAP 的“绘本贴纸独立游戏级成品”。**但严苛逐项放大复核后，仍捉出 2 个不可放水的 P1 硬伤**：`perk.steak` 存在肉眼可见的**红色饰块穿破黑描边（破边断层）**且 24px 语义偏像豆子/桃子；`token.zombie_cricket` 与 `pet.cricket` 在 44px/66px 下**轮廓、姿态、绿色系与粉色腮红几乎雷同**，实战一眼辨识失败。只需定点修复这 2 项 P1 缺陷即可直接达到全库放行标准，无需大面积返工。

---

## 二、Steam 原版基线拆解与匿名 X / Y 七维盲测对比

### 2.1 Steam 原版《Super Auto Pets》绝对基线特征
从 `official-shop.jpg` 与 `official-battle.jpg` 提炼的核心商业级标准：
1. **统一粗黑外轮廓 + 暖白/纯白贴纸描边（Sticker Rim）**：无论草地、黄土路还是灰褐岩地，角色与食物均能“跳出画面”，零融底。
2. **圆润丰满的有机剪影**：无直角方块机械感，四肢与躯干过渡自然，小尺寸（44px）依然能在 0.2 秒内靠剪影认出物种。
3. **明快 2–3 阶赛璐璐明暗层次**：底色 + 腹/底暗部 + 顶部高光，饱和度干净讨喜，表情简洁有亲和力。

### 2.2 图鉴 X vs 图鉴 Y 七维度实证对比

| 评审维度 | 图鉴 X（`turtle-v4-atlas.png`） | 图鉴 Y（`turtle-v3-atlas.png`） | 胜出 |
| :--- | :--- | :--- | :---: |
| **1. 可爱度与神态** | 眼睛带清晰高光、统一淡粉腮红与微表情；`beaver`/`duck`/`otter`/`dog`/`cat`/`cow`/`squirrel`/`sloth`/`turtle` 极富绘本灵气，直追 Steam 原版亲和力 | 多数为呆板黑点眼、缺乏神态与层次（`sloth` 暗沉、`cat` 生硬、`leopard`/`tiger` 像胶囊踩高跷） | **X 完胜** |
| **2. 轮廓圆润度** | 全库躯干、颈部、尾羽、四肢采用流畅曲线与自然倾角（`horse`/`giraffe`/`flamingo`/`peacock`/`deer`/`dragon` 舒展生动） | 大量直角硬折与僵硬拼接（`ox` 近似棕色方块、`giraffe` 像两块积木、`gorilla` 像灰色矩形块） | **X 完胜** |
| **3. 去方块机械感** | 68 只宠物/召唤物已 **100% 去除方块积木感**；仅极少数容器类物品（`better_milk`/`chocolate_milk`/`perk.cake`）留有轻度直边 | `beaver`/`horse`/`dog`/`ox`/`giraffe`/`hippo`/`gorilla`/`boar`/`mammoth`/`crocodile`/`bus`/`cricket` 全员严重方块/竖棍化 | **X 完胜** |
| **4. 色彩层次** | 丰富的 2–3 阶体积暗部 + 腹部亮色 + 镜面高光 + 半透明翅翼/水泡层次，视觉饱满且不脏 | 基本为单色平涂（10–16 层），明暗层次扁平、质感塑料感偏重 | **X 完胜** |
| **5. 红土/暖木分离度** | 全量 106/106 项标配暖白贴纸白边（`#FFFDF5`），在 `batch-a/b/c` 的草地、暖木、红土三底色下，连深棕系（`bison`/`boar`/`mammoth`/`sloth`/`steak`/`coconut`）都清晰浮出 | 无贴纸白边，暖木底色下棕色/土黄系宠物（`beaver`/`camel`/`kangaroo`/`ox`/`deer`/`monkey`）与底色粘连明显，红土场景下分离度会更差 | **X 完胜** |
| **6. 同类辨识度** | 绝大部分近似对（`duck/chick`、`sheep/ram`、`fly/zombie_fly`、`cow/ox/bison`、`cat/leopard/tiger`、`elephant/mammoth`、9 组同名食物/装备）辨识清晰；仅 `cricket/zombie_cricket` 存在失分 | 多组近似对轮廓简陋且区分度弱（如 `perk.melon` 像卷心菜、`perk.chili` 像肉块、`leopard/tiger` 姿态雷同） | **X 胜** |
| **7. 全库风格统一性** | 从 T1 `ant` 到 `perk.coconut` 统一描边粗细、贴纸白边、高光语法、色温与绘本质感，具备成熟独立游戏完整图鉴气质 | 宠物与道具画风摇摆，几何化程度不一，整体偏“开发期占位素材” | **X 完胜** |

---

## 三、全量 106 项分区绝对品质逐项筛查（以图鉴 X + 三张放大核验图为标的）

### 3.1 T1–T3 常规宠物（30 只 · 对应 `batch-a-t1-t3.png`）
- **T1（10 只）**：`ant`, `beaver`, `cricket`, `duck`, `fish`, `horse`, `mosquito`, `otter`, `pig`, `pigeon`
  - **全部通过**。`beaver` 门牙与扁尾、`horse` 飘逸鬃毛与自然前蹄、`pigeon` 蓝绿颈环、`mosquito` 纤细口器与半透明翅膀在三底色及单色剪影下辨识度极佳。
- **T2（10 只）**：`crab`, `flamingo`, `hedgehog`, `kangaroo`, `peacock`, `rat`, `snail`, `spider`, `swan`, `worm`
  - **全部通过**。`peacock` 孔雀开屏尾羽与眼斑表现堪称本库高光；`flamingo` 单腿 S 颈、`snail` 螺旋壳、`hedgehog` 刺背均极富 SAP 气质。（注：`spider` 采用四腿 Q 版圆润化紫蛛造型，无破边且可辨，仅腿数较 Steam 原版八腿略偏卡通简化，属可接受风格选择。）
- **T3（10 只）**：`badger`, `camel`, `dodo`, `dog`, `dolphin`, `elephant`, `giraffe`, `ox`, `rabbit`, `sheep`
  - **全部通过**。`camel`、`dodo`、`giraffe`、`ox` 彻底洗刷了图鉴 Y 的方块机械感；`badger` 面部黑白条纹与 `dolphin` 跃水弧线非常干净。

### 3.2 T4–T6 常规宠物 + 稀有树懒（31 只 · 对应 `batch-b-t4-t6-tokens.png`）
- **T4（10 只）**：`bison`, `blowfish`, `deer`, `hippo`, `parrot`, `penguin`, `skunk`, `squirrel`, `turtle`, `whale`
  - **全部通过**。`blowfish` 八向尖刺描边干净无断层、`squirrel` 捧橡果卷尾、`parrot` 红蓝黄撞色、`turtle` 经典绿龟壳、`whale` 喷水花均达 Steam 级成品水准。
- **T5（10 只）**：`armadillo`, `cow`, `crocodile`, `monkey`, `rhino`, `rooster`, `scorpion`, `seal`, `shark`, `turkey`
  - **全部通过**。`cow` 挂铃铛粉鼻、`rooster` 红冠绿尾、`scorpion` 翘尾毒针、`shark` 利齿背鳍、`turkey` 扇尾在 44px 下依然清晰锐利。
- **T6（10 只）**：`boar`, `cat`, `dragon`, `fly`, `gorilla`, `leopard`, `mammoth`, `snake`, `tiger`, `wolverine`
  - **全部通过**。`gorilla` 健硕伏地、`cat` 蓝灰坐姿、`fly` 巨型红复眼 + 透白翅、`mammoth` 蓬松毛发长象牙、`wolverine` 金棕背纹全员在线。（注：`dragon` 的黄色尖折翅翼造型偏锐利闪电感，描边完整无越界，44px 识别清晰。）
- **Rare 稀有宠物（1 只）**：`sloth`
  - **通过**。正面举双爪微笑造型极其讨喜，完美还原 SAP 标志性“彩蛋萌神”气质。

### 3.3 Summon Tokens 召唤物（7 只 · 对应 `batch-a-t1-t3.png` & 图鉴 X）
- **通过（6 只）**：`bee`、`bus`（圆润玩具校车，彻底去方块）、`chick`、`dirty_rat`、`ram`、`zombie_fly`。
- **驳回（1 只 · P1 缺陷）**：
  - **`token.zombie_cricket`**：与 `pet.cricket` 在 44px/66px 下**严重撞脸**（详见第四节精确缺陷清单）。

### 3.4 Regular Foods 常规食物（18 种 · 对应 `batch-c-items.png`）
- **全部 18 种通过**：`apple`, `honey`, `cupcake`, `meat_bone`, `sleeping_pill`, `cake`, `garlic`, `salad_bowl`, `bread`, `canned_food`, `pear`, `chili`, `chocolate`, `sushi`, `melon`, `mushroom`, `pizza`, `steak`。
- 亮点：`honey` 蜂蜜罐、`salad_bowl` 沙拉碗、`sushi` 寿司卷、`melon` 西瓜切片、`pizza` 披萨、`steak` 纹路牛排在 44px/66px 下质感饱满、食欲感强、描边零破损。

### 3.5 Generated Foods 衍生食物（9 种 · 对应 `batch-c-items.png`）
- **全部 9 种无 P1 硬伤**（`bread_crumbs`, `better_apple`, `best_apple`, `milk`, `better_milk`, `best_milk`, `chocolate_milk`, `better_chocolate_milk`, `best_chocolate_milk`）。
- **P2 轻度优化观察**：`food.better_milk` 的双耳横杆与瓶肩、`food.chocolate_milk` 的方形把手/直筒轮廓相对偏直硬方块感，与 `best_milk`、`better_chocolate_milk`、`best_chocolate_milk` 的圆润绘本弧度略有风格落差；建议顺手微圆化处理。

### 3.6 Perks / Held Equipment 装备徽章（11 种 · 对应 `batch-c-items.png` & 24px 装备槽）
- **历史点名资产 `perk.melon` 专项复核**：
  - **确认彻底修复！** 在 `batch-c-items.png`（66px / 44px / 24px / 单色剪影）及 `turtle-v4-atlas.png` 中均已重绘为圆润饱满的**半切西瓜护甲碗/头盔**（深浅绿瓜皮条纹 + 浅绿白瓤边 + 粉红瓜肉与黑籽 + 左侧柔和高光），外轮廓与单色剪影完全光滑圆润，**彻底消除此前的装饰越界尖刺与卷心菜观感**，24px 装备槽一眼可认。
- **通过（10 种）**：`perk.honey`, `perk.meat_bone`, `perk.cake`（注：蛋糕体与蜡烛偏方正平直，列为 P2 可选微调）, `perk.garlic`, `perk.bread`, `perk.chili`, `perk.melon`, `perk.mushroom`, `perk.peanut`, `perk.coconut`。
- **驳回（1 种 · P1 缺陷）**：
  - **`perk.steak`**：存在明显的**右下角深红圆块穿破黑外描边（破边断层）**且 24px 语义识别偏弱（详见第四节精确缺陷清单）。

---

## 四、同族近似对 44px / 66px 一眼辨识专项核验

| 同族近似组 | 44px / 66px 辨识判定 | 视觉区分依据与问题说明 |
| :--- | :---: | :--- |
| `rat` vs `dirty_rat` | **PASS** | 淡紫灰+粉耳圆背 vs 泥棕灰+炸毛背刺+泥斑棕耳，色相与剪影背线均清晰分开 |
| **`cricket` vs `zombie_cricket`** | **FAIL（P1）** | **轮廓几乎完全重合、姿态一致、同为绿色系、甚至同样挂着可爱粉红腮红**；仅触角顶端多了个小圆点和略偏橄榄绿，在 44px 战场上无法一眼区分！ |
| `fly` vs `zombie_fly` | **PASS** | 炭蓝体+超大亮红眼+白翅 vs 病态橄榄绿体+黄绿眼+绿翅，色相与眼部特征对比强烈，44px 一眼区分（若顺手弱化 `zombie_fly` 的粉嫩嘴色/加亡灵眼纹会更佳） |
| `duck` vs `chick` | **PASS** | 卧姿长椭体+大扁鸭嘴 vs 立姿小圆球+小尖嘴+细脚，剪影完全不同 |
| `flamingo` vs `swan` | **PASS** | 亮粉红+高挑单脚立姿 S 颈 vs 纯白+矮胖浮水体，毫无混淆可能 |
| `elephant` vs `mammoth` | **PASS** | 蓝灰光滑+大招风耳 vs 深棕蓬松毛发+高拱头顶+粗长弯象牙，极易分辨 |
| `cow` vs `ox` vs `bison` | **PASS** | 白底奶牛斑+铃铛 vs 红棕大尖弯角 vs 深巧克褐巨型拱肩厚毛+小角，三者完全分开 |
| `cat` vs `leopard` vs `tiger` | **PASS** | 蓝灰竖坐尖耳 vs 金黄深斑点 vs 亮橙粗黑竖纹+白腹，三者辨识度极高 |
| `sheep` vs `ram` | **PASS** | 奶白无角绵羊 vs 灰蓝毛+巨大棕色螺旋大角，一眼区分 |
| `pig` vs `boar` | **PASS** | 粉红圆润卷尾 vs 棕褐鬃毛尖刺+白獠牙，一眼区分 |
| `badger` vs `skunk` vs `wolverine` | **PASS** | 灰黑面纹伏地 vs 黑白巨型竖卷蓬松尾 vs 棕黑金背条纹，三者清晰可分 |
| 三档苹果（`apple` / `better_apple` / `best_apple`） | **PASS（微可优化）** | 红(1叶) → 橘红(2叶) → 金黄(3叶+星光)；三档可分，其中 `better_apple` 色相若再偏明亮橙金一点会与 `apple` 拉开更快 |
| 六档牛奶（白奶 3 档 / 巧奶 3 档） | **PASS（微可优化）** | 白蓝瓶系 vs 深棕带柄壶系大类清晰；档位按瘦瓶 → 双耳/圆腹壶 → 华丽圆肚星徽壶递增，44px 可辨（仅 `better_milk`/`chocolate_milk` 把手偏直硬） |
| 9 组同名食物 vs 装备 | **8 PASS / 1 偏弱** | `honey`(罐vs滴)、`meat_bone`(带肉腿vs纯骨)、`cake`(圆樱桃蛋糕vs蜡烛块)、`garlic`(整蒜vs单瓣)、`bread`(整包vs切片)、`chili`(辣椒vs火焰)、`melon`(三角切片vs圆瓜盔)、`mushroom`(棕菇vs粉菇) 均完美区分；`steak` 虽与 `food.steak` 区分开，但 `perk.steak` 本身存在破边且语义偏弱 |

---

## 五、精确缺陷清单（Defect List）

### 必须修复的 P1 拦截缺陷（2 项）

1. **`perk.steak`（装备徽章 · 破边断层 + 24px 语义偏弱）**
   - **位置证据**：`docs/evidence/rollout-art/batch-c-items.png`（倒数第 2 行右列，66px / 44px / 24px / 单色剪影）及 `docs/media/turtle-v4-atlas.png`（Perks 行第 9 格）。
   - **问题事实**：
     1. **破边断层（核心硬伤）**：牛排主体右下方的深褐红色圆块（附带白色十字星光）直接**绘制在粗黑外描边图层之上并越界突出到黑描边之外**，导致该凸起区域完全没有黑色外描边包裹（贴纸白边和单色剪影也被顶出一个畸形鼓包），破坏绘本描边语法。
     2. **语义偏弱**：肉体主色偏浅珊瑚桃粉、中间米白折骨线条偏淡，在 24px 装备槽下容易被误看成“带褐色斑点的粉橙色腰豆/桃子”，远不如 `food.steak` 的焦褐厚切牛排直观。
   - **修复要求**：
     - 将星光/阴影/肉纹严格收敛在完整闭合的粗黑外轮廓内（严禁无描边色块压破轮廓线）；
     - 将主体肉色加深至更有食欲的焦香红褐/熟成牛排色调，强化清晰简洁的白色 T 骨或两条烤痕高光，同时保持与 `food.steak`（横向厚排）的轮廓区隔（例如保持 45° 斜置 T 骨小牛排徽章），确保 24px 一眼认出是“牛排装备”。

2. **`token.zombie_cricket`（召唤物 · 与 `pet.cricket` 在 44px/66px 下辨识度严重不足）**
   - **位置证据**：`docs/evidence/rollout-art/batch-a-t1-t3.png`（末排右列对比首排第 3 列 `cricket`）及 `docs/media/turtle-v4-atlas.png`（Summon Tokens 第 6 格对比 T1 第 3 格）。
   - **问题事实**：
     - 与 `pet.cricket` 共享几乎完全一致的身体轮廓、站姿、圆眼与**可爱的粉红色腮红**，仅把翠绿微调成橄榄绿并在触角尖加了一个浅黄圆点；在 44px 战斗栏高速交战时，玩家极难在第一时间分辨“场上剩下的是活蟋蟀还是亡灵蟋蟀”。
   - **修复要求**：
     - 彻底移除健康可爱的粉红腮红；
     - 拉开色相与明度对比（例如改为偏灰青/病态青紫或惨白灰绿亡灵色调，与活 `cricket` 的明快鲜绿形成强反差）；
     - 加入在 44px 下也一眼可见的亡灵特征（如：头部白色绷带/紫红色缝线或露脑细节、X 形亡灵眼或泛黄/泛红幽灵眼、折弯下垂的一根触角或略微佝偻姿态），达到与 `fly` vs `zombie_fly` 同等级的一眼辨识度。

### 可选顺手打磨的 P2 建议（3 项，不单独作为驳回理由）

1. **`food.better_milk` & `food.chocolate_milk`**：把手与瓶肩线条略显直角方块硬朗，建议稍微柔化倒角或加微弧度，与 `best_milk`、`better_chocolate_milk` 及宠物全库的圆润绘本风格进一步统一。
2. **`perk.cake`**：蛋糕基座与蜡烛整体偏平直矩形，建议给蛋糕顶部增加轻微奶油滴落弧线、略微圆化边角，提升可爱度。
3. **`food.better_apple`**：目前与 `food.apple` 已有色相与双叶区别，若将 `better_apple` 再略微提亮偏向橘橙/蜜桃金，三档苹果的视觉阶梯会更利落。

---

## 六、最终结论与复审放行条件

- **裁决结果**：**`REJECT_WITH_DEFECT_LIST`**
- **放行条件**：仅需定点修复上述 **2 项 P1 缺陷**（`perk.steak` 与 `token.zombie_cricket`）并重新生成全量图鉴与对应核验图；复核确认该 2 项达标后，全量 106 项美术资产即可直接获得 `APPROVE_FULL_106_ART` 成品放行！
