-- Turtle Pack item portraits (27 foods + 11 perks), ordered back to front on a 44x44 canvas with Y up.
-- Upgraded to Gate 2 v4 Pure 2D Storybook Sticker spec (apple 9.3/10 benchmark).
local palette = require("autopets.art_palette")
local R, C, T, S4 = palette.R, palette.C, palette.T, palette.S4
local ink, light, warm = palette.ink, palette.highlight, palette.warm
local rim = palette.sticker_rim
local food_def, perk_def = palette.food, palette.perk

local food = {
    apple = food_def { -- Gate 2 golden R2 (9.3/10 benchmark): glassy soft specular, warm bounce light, separated stem & leaf.
        -- Warm-white sticker rim (#FFFDF5)
        C(-6, -4, 23, 28, rim, 8), C(6, -4, 23, 28, rim, -8), C(0, -8, 22, 18, rim),
        C(-1, 13, 7, 12, rim, 16), C(9, 13, 16, 10, rim, 28),
        -- Curved woody stem and tilted leaf with vein
        C(-1, 13, 4, 10, ink, 16), C(-1, 13, 2, 8, 0x7D4D32, 16),
        C(9, 13, 13, 7, ink, 28), C(9, 13, 10, 4, 0x75AA49, 28),
        C(8, 14, 6, 2, 0xA9DA68, 28), R(9, 12, 7, 1, 0x4E7A30, 28),
        -- Plump twin-lobe apple body with soft translucent specular and bottom bounce light
        C(-6, -4, 20, 25, ink, 8), C(6, -4, 20, 25, ink, -8),
        C(-6, -4, 16, 21, 0xE45158, 8), C(6, -4, 16, 21, 0xE45158, -8), C(0, -6, 18, 17, 0xE45158),
        C(6, -9, 13, 11, 0xB83240, -18), C(3, -13, 9, 3, 0xF57B72, 12, 130), C(0, 6, 7, 4, 0x9C2836),
        C(-8, 1, 10, 12, 0xF57B72, 16), C(-9, 3, 5, 7, warm, 22, 165),
        C(-10, 5, 3, 5, light, 22), C(-8, -2, 2, 2, light),
    },
    honey = food_def { -- Plump glass honey pot with cork lid, oozing golden honey drip & soft jar shine.
        -- Warm-white sticker rim
        C(0, -5, 36, 26, rim), C(0, 6, 24, 14, rim), C(0, 12, 28, 9, rim), C(0, 16, 22, 8, rim),
        -- Pot ink contours
        C(0, -5, 32, 22, ink), C(0, 6, 20, 11, ink), C(0, 12, 24, 6, ink), C(0, 16, 18, 5, ink),
        -- Amber honey body, shade, lip & cork lid
        C(0, -5, 28, 18, 0xECA842), C(0, 6, 16, 9, 0xECA842), C(5, -9, 17, 9, 0xC38232, -10),
        C(0, 12, 20, 3, 0xC38232), C(0, 16, 14, 3, 0xD89A58), C(-2, 16, 8, 2, warm),
        C(0, -12, 14, 3, 0xFFD06A, 0, 130),
        -- Oozing golden honey glaze and drips
        C(0, 4, 21, 9, 0xFFE390), C(6, -1, 5, 11, 0xFFE390), C(-6, 1, 4, 7, 0xFFE390), C(6, -5, 3, 3, 0xFFE390),
        -- Glassy jar speculars
        C(-8, -3, 7, 10, warm, 18, 160), C(-9, -1, 4, 6, light, 18), C(-8, -7, 2, 2, light), C(6, 0, 2, 4, light, 0, 190),
    },
    cupcake = food_def { -- Fluted golden baking cup, twin-tier berry buttercream swirl & glossy cherry.
        -- Warm-white sticker rim
        C(0, -13, 27, 12, rim), R(0, -8, 27, 14, rim), C(0, 3, 36, 19, rim),
        C(0, 10, 25, 16, rim), C(-2, 16, 11, 10, rim),
        -- Fluted paper cup with smooth rounded base
        R(0, -8, 23, 12, ink), C(0, -13, 23, 8, ink),
        R(0, -8, 19, 10, 0xEDB86E), C(0, -13, 19, 5, 0xEDB86E),
        R(-5, -9, 2, 9, 0xB56847, -6), R(5, -9, 2, 9, 0xB56847, 6), R(0, -9, 2, 9, 0xC88352),
        -- Swirled berry frosting dome
        C(0, 3, 32, 15, ink), C(0, 10, 21, 12, ink),
        C(0, 3, 28, 11, 0xD384B8), C(0, 10, 17, 9, 0xD384B8),
        C(6, 1, 16, 7, 0xB06096, -8), C(-6, 5, 11, 6, 0xE6A5CE, 12),
        C(-4, 11, 8, 5, warm, 16, 165), C(-8, 6, 5, 3, light, 18),
        -- Glossy coral cherry & festive sprinkles
        C(-2, 16, 8, 7, ink), C(-2, 16, 5, 4, 0xF2996E), C(-3, 17, 2, 2, light),
        C(7, 5, 3, 2, warm, -25), C(-1, 3, 3, 2, 0xF2996E, 20),
    },
    meat_bone = food_def { -- Plump anime roast ham-on-the-bone with marbled cut end & protruding bone.
        -- Warm-white sticker rim
        C(-5, 0, 31, 28, rim, 6), R(10, 0, 14, 12, rim), C(15, 5, 12, 12, rim), C(15, -5, 12, 12, rim),
        -- Protruding twin-knob bone
        R(10, 0, 12, 9, ink), C(15, 5, 9, 9, ink), C(15, -5, 9, 9, ink),
        R(10, 0, 12, 5, 0xFFF0C9), C(15, 5, 6, 6, 0xFFF0C9), C(15, -5, 6, 6, warm), C(15, 6, 3, 2, light),
        -- Juicy roast ham shank & marbled cut face
        C(-5, 0, 27, 24, ink, 6), C(-5, 0, 23, 20, 0xC9644C, 6),
        C(-1, -6, 17, 10, 0x9D4738, -10), C(3, 0, 9, 14, 0xF2D5B1), C(3, 0, 6, 10, 0xB55040), C(3, 0, 3, 5, 0xFFF0C9),
        -- Warm roast glaze & crisp speculars
        C(-9, 4, 10, 10, 0xDC7A5E, 14), C(-10, 5, 6, 7, warm, 18, 160),
        C(-11, 6, 3, 4, light, 20), C(-9, 1, 2, 2, light), C(-5, -8, 9, 3, 0xE48266, 8, 130),
    },
    sleeping_pill = food_def { -- Tilted glossy two-tone gelatin capsule (lavender + warm pearl cream).
        -- Warm-white sticker rim
        C(-6, -4, 22, 22, rim), C(6, 4, 22, 22, rim), R(0, 0, 15, 22, rim, 32),
        -- Capsule ink contour
        C(-6, -4, 18, 18, ink), C(6, 4, 18, 18, ink), R(0, 0, 15, 18, ink, 32),
        -- Lavender lower-left half
        C(-6, -4, 14, 14, 0x9273B8), R(-3, -2, 8, 14, 0x9273B8, 32),
        C(-4, -7, 10, 5, 0x6F5196, 32), C(-7, -1, 7, 5, 0xB396DA, 32, 160),
        -- Pearl-cream upper-right half
        C(6, 4, 14, 14, 0xFFEFDD), R(3, 2, 8, 14, 0xFFEFDD, 32), C(8, 1, 9, 5, warm, 32),
        -- Center capsule joint & glassy specular streak
        R(0, 0, 2, 15, ink, 32), C(-1, 4, 15, 4, light, 32, 175),
        C(-6, 0, 5, 3, light, 32), C(5, 7, 5, 3, light, 32),
        C(-9, -3, 2, 2, light), C(3, -3, 12, 2, warm, 32, 130),
    },
    cake = food_def { -- Whole festive frosted berry-cream layer cake with dripping icing & ruby cherry.
        -- Warm-white sticker rim
        R(0, -6, 38, 22, rim), C(0, -14, 38, 12, rim), C(0, 4, 40, 20, rim),
        C(0, 14, 13, 13, rim), C(6, 15, 10, 7, rim, 25),
        -- Cake sponge body & berry stripes
        R(0, -6, 34, 18, ink), C(0, -14, 34, 9, ink), C(0, 4, 36, 16, ink),
        R(0, -6, 30, 15, 0xE1849E), C(0, -14, 30, 6, 0xE1849E),
        R(0, -8, 30, 3, 0xFFD8A0), R(0, -12, 30, 3, 0xBC5678), C(9, -8, 11, 12, 0xBC5678, 0, 110),
        -- Dripping vanilla-buttercream frosting crown
        C(0, 4, 32, 12, 0xFFD8A0), C(-10, -1, 8, 9, 0xFFD8A0), C(-1, -2, 9, 10, 0xFFD8A0),
        C(9, -1, 8, 8, 0xFFD8A0), C(-2, 6, 22, 6, warm, 0, 190), C(-8, 7, 8, 3, light, 8),
        -- Ruby cherry & mint leaf topper
        C(6, 15, 7, 4, ink, 25), C(6, 15, 4, 2, 0x75AA49, 25),
        C(0, 14, 9, 9, ink), C(0, 14, 6, 6, 0xB44662), C(-1, 15, 2, 2, light), C(1, 12, 4, 2, 0xE1849E, 0, 150),
    },
    garlic = food_def { -- Whole plump 3-clove storybook garlic bulb with papery lavender furrows & curled stem.
        -- Warm-white sticker rim
        C(-8, -5, 21, 25, rim, 12), C(8, -5, 21, 25, rim, -12), C(0, -3, 24, 29, rim),
        C(0, 11, 11, 14, rim, -12), C(3, 15, 10, 8, rim, 22),
        -- Curled papery stem
        C(0, 11, 7, 11, ink, -12), C(3, 15, 7, 5, ink, 22),
        C(0, 11, 4, 9, 0xA997BC, -12), C(3, 15, 4, 2, 0xC8B8D8, 22),
        -- Three plump cloves with lavender shadows
        C(-8, -5, 17, 21, ink, 12), C(8, -5, 17, 21, ink, -12), C(0, -3, 20, 25, ink),
        C(-8, -5, 13, 17, 0xE6D3BE, 12), C(8, -5, 13, 17, 0xF5E6CE, -12),
        C(-5, -7, 7, 15, 0xA997BC, 10, 180), C(6, -7, 7, 14, 0xA997BC, -10, 170),
        C(0, -3, 15, 21, 0xF5E6CE), C(2, -10, 9, 6, 0xA997BC, 0, 135), C(-2, -11, 6, 3, warm, 0, 160),
        -- Pearly specular highlights & subtle root base
        C(-3, 0, 6, 11, warm, 10, 180), C(-4, 2, 3, 7, light, 10),
        C(-10, -2, 3, 6, light, 14, 190), C(0, -13, 5, 2, 0x7A5F52),
    },
    salad_bowl = food_def { -- Warm flared wooden salad bowl piled with crisp lettuce leaves, cherry tomato & crouton.
        -- Warm-white sticker rim (tight uniform bowl rim)
        C(-11, 7, 16, 17, rim, 24), C(0, 10, 17, 18, rim), C(11, 7, 16, 15, rim, -24),
        C(0, -1, 42, 12, rim), C(0, -7, 35, 19, rim),
        -- Crisp three-leaf salad pile & garnishes
        C(-11, 7, 12, 14, ink, 24), C(11, 7, 12, 12, ink, -24), C(0, 10, 13, 15, ink),
        C(-11, 7, 9, 10, 0x519142, 24), C(11, 7, 9, 8, 0x68AC56, -24), C(0, 10, 10, 12, 0x68AC56),
        C(-2, 12, 5, 6, 0x9BD870, 12), C(-8, 6, 6, 6, 0xE55B54), C(-9, 7, 2, 2, light),
        C(7, 6, 6, 5, 0xF3BE5B, -18), C(-1, 14, 3, 2, light),
        -- Flared warm wooden bowl
        C(0, -7, 31, 15, ink), C(0, -1, 38, 8, ink),
        C(0, -7, 27, 12, 0xE9A960), C(4, -10, 19, 7, 0xBD783B, -6),
        C(0, -1, 34, 5, 0xE9A960), C(-6, -1, 16, 2, warm), C(-9, -6, 6, 4, warm, 18, 150), C(-11, -1, 5, 2, light),
    },
    bread = food_def { -- Crusty artisan bakery boule loaf with 3 diagonal golden-butter slash scores.
        -- Warm-white sticker rim (uniform oval bakery loaf)
        C(0, 0, 42, 27, rim), C(0, -6, 40, 17, rim),
        -- Baked loaf ink & warm crust volume
        C(0, 0, 38, 23, ink), C(0, -6, 36, 13, ink),
        C(0, 0, 34, 19, 0xB9723D), C(0, -6, 32, 10, 0xB9723D),
        C(2, -9, 26, 7, 0x8F4D28), C(-2, 3, 28, 12, 0xD28A4E),
        -- Three diagonal bakery slash scores
        C(-9, 3, 5, 10, 0x8F4D28, -28), C(-10, 4, 4, 8, 0xFFCF84, -28),
        C(0, 4, 5, 11, 0x8F4D28, -28), C(-1, 5, 4, 9, 0xFFCF84, -28),
        C(9, 2, 5, 10, 0x8F4D28, -28), C(8, 3, 4, 8, 0xFFCF84, -28),
        -- Crust flour sheen & bounce light
        C(-8, 6, 10, 4, warm, 10, 165), C(-11, 6, 4, 2, light, 15), C(-1, 7, 4, 2, light, 10),
        C(8, 5, 3, 2, warm), C(0, -10, 14, 2, 0xD28A4E, 0, 120),
    },
    canned_food = food_def { -- Glossy steel-blue tin can with golden wrap label & lifted pull-tab ring.
        -- Warm-white sticker rim
        R(0, -2, 30, 29, rim), C(0, -14, 30, 12, rim), C(0, 10, 30, 12, rim), C(5, 15, 14, 10, rim, -12),
        -- Cylinder body & shadow
        C(0, -14, 26, 9, ink), R(0, -2, 26, 25, ink),
        C(0, -14, 22, 6, 0x3A6B8F), R(0, -2, 22, 23, 0x5890BB), R(6, -2, 8, 22, 0x3A6B8F, 0, 150),
        -- Golden paper label & food emblem
        R(0, -3, 22, 12, 0xEBAF57), R(6, -3, 8, 12, 0xCF8F3E, 0, 150), R(-5, -3, 4, 12, warm, 0, 180),
        C(0, -3, 6, 5, 0xC9644C), C(-1, -2, 2, 2, warm),
        -- Silver lid, lifted pull tab & crisp reflections
        C(0, 10, 26, 9, ink), C(0, 10, 22, 6, 0x9EBCCC), C(0, 10, 16, 4, 0xC6DCE8),
        C(5, 15, 11, 7, ink, -12), C(5, 15, 7, 4, 0xC6DCE8, -12), C(5, 15, 3, 2, ink, -12),
        R(-7, -2, 3, 20, light, 0, 180), C(-7, 11, 5, 2, light, 8), C(3, 16, 3, 1, light, -12), C(0, -15, 10, 2, 0x7BAED0, 0, 140),
    },
    pear = food_def { -- Lush storybook green-gold pear with woody stem, tilted veined leaf & juicy specular.
        -- Warm-white sticker rim
        C(0, -7, 30, 25, rim), C(-1, 4, 21, 22, rim, 8), C(-1, 15, 7, 11, rim, 15),
        C(8, 14, 15, 9, rim, 26),
        -- Curved stem & tilted veined leaf
        C(-1, 15, 4, 9, ink, 15), C(-1, 15, 2, 7, 0x7D4D32, 15),
        C(8, 14, 12, 6, ink, 26), C(8, 14, 9, 3, 0x728944, 26),
        C(7, 15, 5, 2, 0xA8C858, 26), R(8, 13, 6, 1, 0x4E6A2C, 26),
        -- Plump pear body, velvety olive shade, warm blush & juicy highlights
        C(-1, 4, 17, 19, ink, 8), C(0, -7, 26, 21, ink),
        C(-1, 4, 13, 15, 0xAFC652, 8), C(0, -7, 22, 17, 0xAFC652),
        C(5, -10, 13, 9, 0x728944, -18, 155), C(2, -14, 10, 3, 0xD2E67A, 10, 145),
        C(-5, -3, 10, 11, 0xCBE06E, 14), C(5, -4, 6, 6, 0xF0BC68, -12, 115),
        C(-7, -2, 5, 8, warm, 18, 175), C(-8, 0, 3, 5, light, 18), C(-6, -6, 2, 2, light),
        C(-3, 7, 3, 4, warm, 12, 150), C(0, -15, 4, 2, 0x5A412A),
    },
    chili = food_def { -- Glossy curved red chili pepper with green calyx, bent stem & fiery highlight.
        -- Warm-white sticker rim
        C(-11, 10, 11, 12, rim, 26), C(-8, 2, 22, 21, rim, 20), C(1, -5, 22, 16, rim, -10),
        C(10, -5, 16, 11, rim, 24), T(13, -1, 11, 13, rim, -30),
        -- Bent stem & leafy green calyx
        C(-12, 10, 5, 10, ink, 28), C(-12, 10, 3, 7, 0x64A055, 28),
        C(-9, 7, 13, 8, ink, 24), C(-9, 7, 9, 5, 0x64A055, 24), C(-10, 8, 5, 2, 0x92CC74, 24),
        -- Sweeping curved crimson pepper body
        C(-8, 1, 18, 17, ink, 20), C(1, -5, 19, 12, ink, -10), C(10, -5, 13, 8, ink, 24), T(13, -1, 8, 10, ink, -30),
        C(-8, 1, 14, 13, 0xE25446, 20), C(1, -5, 16, 9, 0xE25446, -10), C(10, -5, 10, 5, 0xE25446, 24), T(13, -1, 5, 7, 0xE25446, -30),
        -- Deep crimson shadow & glossy curved highlights
        C(1, -8, 14, 4, 0xB32F2F, -10), C(-9, 2, 8, 8, 0xF57B63, 18),
        C(-10, 3, 5, 5, warm, 20, 175), C(-11, 4, 3, 3, light, 20), C(2, -2, 8, 2, light, -12, 175),
    },
    chocolate = food_def { -- Chunky bitten chocolate bar with beveled squares & golden foil wrapper cuff.
        -- Warm-white sticker rim
        R(-5, 2, 24, 36, rim), R(7, -6, 18, 20, rim), R(3, 5, 16, 16, rim), R(0, -11, 34, 15, rim),
        -- Bitten cocoa bar ink & fill
        R(-5, 2, 20, 32, ink), R(7, -6, 14, 16, ink), R(3, 5, 12, 12, ink),
        R(-5, 2, 16, 28, 0x80523E), R(7, -6, 10, 12, 0x80523E), R(3, 5, 8, 8, 0x80523E),
        -- Beveled chocolate pip grid & glossy facets
        R(-3, 5, 16, 2, ink), R(0, -3, 24, 2, ink), R(-3, 2, 2, 28, ink),
        R(-9, 12, 6, 4, 0xA86E52), R(-9, 13, 5, 2, warm, 0, 175), R(-10, 14, 3, 1, light),
        R(3, 8, 6, 3, 0xA86E52), R(-9, 1, 6, 4, 0xA86E52),
        -- Caramel-gold foil wrapper cuff
        R(0, -11, 30, 12, ink), R(0, -11, 26, 8, 0xDFA16D), R(6, -11, 12, 8, 0xBA7846, 0, 140),
        R(0, -7, 26, 2, warm), R(-8, -11, 5, 7, warm, 0, 160), R(-9, -9, 2, 4, light),
    },
    sushi = food_def { -- Plump nori maki roll with fluffy white rice crown, marbled salmon & avocado core.
        -- Warm-white sticker rim
        C(0, -7, 32, 18, rim), R(0, -1, 32, 16, rim), C(0, 6, 34, 20, rim),
        -- Dark nori seaweed roll body
        C(0, -7, 28, 14, ink), R(0, -1, 28, 14, ink),
        C(0, -7, 24, 10, 0x4E725B), R(0, -1, 24, 12, 0x4E725B),
        C(6, -6, 12, 10, 0x345240, 0, 160), R(-7, -3, 4, 11, 0x719477, 0, 170),
        -- Oval top crown: nori rim, fluffy rice, marbled salmon & avocado
        C(0, 6, 30, 16, ink), C(0, 6, 26, 13, 0x4E725B),
        C(0, 6, 23, 11, light), C(2, 5, 19, 8, warm, 0, 140),
        C(-2, 6, 13, 7, 0xF0A078), C(-3, 7, 8, 4, 0xFFA686, 8), C(-1, 6, 9, 1, light, -15, 200),
        C(6, 5, 5, 4, 0x77B858), C(6, 6, 2, 2, 0xB8E686),
        C(-5, 8, 3, 2, light), C(-9, 7, 3, 2, light), C(-7, -8, 6, 2, 0x719477, 10, 150), C(2, -10, 12, 2, 0x2A4133, 0, 140),
    },
    melon = food_def { -- Fresh upright triangular watermelon wedge slice (seamless curved green rind, distinct from perk.melon).
        -- Warm-white sticker rim
        T(0, 3, 38, 30, rim), C(0, -10, 38, 15, rim), C(0, 14, 8, 8, rim),
        -- Ink outline (triangle sides flow seamlessly into curved rind)
        C(0, -10, 34, 11, ink), T(0, 3, 34, 26, ink), C(0, 14, 4, 4, ink),
        -- Curved green outer rind & cream inner pith
        C(0, -10, 30, 8, 0x66AB61), C(0, -12, 20, 3, 0x3D7A42), C(0, -8, 28, 6, warm),
        -- Juicy coral-pink flesh & highlights
        T(0, 3, 28, 22, 0xE9777C), C(0, -6, 25, 5, 0xE9777C), T(4, 0, 13, 13, 0xC84E5A, 0, 115),
        C(-4, 4, 7, 9, 0xFF9AA0, 20, 160), C(-4, 6, 3, 6, light, 22), C(-2, 0, 2, 2, light),
        C(-7, -8, 6, 2, light, -10, 180),
        -- Six neat black seeds strictly inside flesh
        C(0, 8, 2, 3, ink), C(-4, 2, 2, 3, ink, 18), C(4, 2, 2, 3, ink, -18),
        C(-6, -4, 2, 3, ink, 24), C(0, -4, 2, 3, ink), C(6, -4, 2, 3, ink, -24),
    },
    mushroom = food_def { -- Classic storybook terracotta-red toadstool with wide polka-dot cap & plump cream stem.
        -- Warm-white sticker rim
        C(0, -9, 20, 20, rim), R(0, -10, 18, 14, rim), C(0, 5, 40, 25, rim), C(0, 0, 38, 13, rim),
        -- Plump cream stem
        C(0, -8, 16, 19, ink), C(0, -13, 17, 10, ink),
        C(0, -8, 12, 15, 0xFFE0AA), C(0, -13, 13, 7, 0xFFE0AA),
        C(3, -10, 6, 11, 0xD2A072, 0, 180), C(-3, -9, 3, 8, light, 0, 170),
        C(0, -3, 11, 3, 0x7A3832, 0, 170),
        -- Wide domed cap, shaded gills & creamy spots
        C(0, 5, 36, 21, ink), C(0, 0, 34, 10, ink),
        C(0, 0, 30, 7, 0xA04D44), C(0, 6, 32, 18, 0xBC6958),
        C(7, 2, 18, 10, 0x94443C, -10, 170), C(-6, 9, 14, 9, 0xD8836E, 14),
        C(-8, 9, 8, 6, warm, 16), C(7, 10, 7, 5, 0xFFE0AA, -14), C(1, 12, 5, 3, 0xFFE0AA),
        C(10, 4, 4, 3, warm, -18), C(-9, 10, 4, 3, light, 16), C(-11, 4, 3, 2, light, 20, 180),
    },
    pizza = food_def { -- Appetizing triangular pepperoni pizza slice with puffed golden crust, melty cheese & basil.
        -- Warm-white sticker rim (crisp pointed slice tip, zero bottom knob)
        T(0, -2, 36, 32, rim, 180), C(0, 11, 40, 14, rim),
        -- Ink outline
        T(0, -2, 32, 28, ink, 180), C(0, 11, 36, 10, ink),
        -- Golden crust & melty mozzarella wedge
        T(0, -1, 27, 24, 0xE59944, 180), T(0, 0, 25, 22, warm, 180),
        C(0, 11, 32, 7, 0xE59944), C(4, 9, 22, 4, 0xC6782E, 0, 160),
        C(-6, 13, 14, 3, 0xFFCF84, 4), C(-8, 13, 6, 2, light, 4),
        -- Three glossy pepperoni rounds & fresh basil speck
        C(-4, 4, 6, 6, 0xA83D2D), C(-4, 4, 5, 5, 0xCE5A43), C(-5, 5, 2, 2, light, 0, 190),
        C(4, 3, 6, 6, 0xA83D2D), C(4, 3, 5, 5, 0xCE5A43), C(3, 4, 2, 2, light, 0, 190),
        C(0, -4, 5, 5, 0xA83D2D), C(0, -4, 4, 4, 0xCE5A43), C(-1, -3, 2, 2, light, 0, 190),
        C(1, 6, 4, 2, 0x68AC56, 28), C(-3, -1, 3, 2, light, 20, 180),
    },
    steak = food_def { -- Sizzling seared ribeye slab with cream T-marbling, diagonal grill marks & butter glaze.
        -- Warm-white sticker rim
        C(-7, -2, 26, 24, rim, 10), C(7, 2, 27, 26, rim, -8), C(1, -7, 24, 15, rim, -6), C(0, 4, 22, 18, rim),
        -- Seared steak ink & rich caramelized meat body
        C(-7, -2, 22, 20, ink, 10), C(7, 2, 23, 22, ink, -8), C(1, -7, 20, 11, ink, -6),
        C(-7, -2, 18, 16, 0xB65B57, 10), C(7, 2, 19, 18, 0xB65B57, -8), C(1, -7, 16, 8, 0xB65B57, -6),
        C(5, -6, 17, 10, 0x8C373D, -12), C(-8, 1, 13, 11, 0xCC6E64, 12),
        -- Creamy marbling, diagonal grill marks & glossy butter sheen
        C(-6, 3, 9, 4, 0xF6CAA0, -18), C(3, 4, 11, 4, 0xF6CAA0, 22), C(3, -1, 4, 9, 0xF6CAA0, -10), C(2, 3, 5, 4, warm),
        R(-8, -3, 9, 2, 0x6B292E, 32), R(-2, -5, 10, 2, 0x6B292E, 32), R(7, -2, 9, 2, 0x6B292E, 32),
        C(-10, 4, 6, 4, warm, 16, 175), C(-11, 5, 3, 2, light, 16), C(8, 7, 4, 2, light, -15, 190), C(0, -10, 10, 2, 0xD87D72, 0, 120),
    },

    -- Generated foods: leaf crowns (1/2/3) and cap/silhouette steps make tiers instantly readable.
    better_apple = food_def { -- Tier 2 vibrant warm tangerine-orange deluxe apple with TWO splayed leaves.
        -- Warm-white sticker rim
        C(-6, -4, 24, 27, rim, 8), C(6, -4, 24, 27, rim, -8), C(0, -8, 22, 18, rim),
        C(0, 13, 7, 11, rim), C(-9, 13, 15, 9, rim, -28), C(9, 13, 15, 9, rim, 28),
        -- Center stem & twin splayed leaves
        C(0, 13, 4, 9, ink), C(0, 13, 2, 7, 0x7D4D32),
        C(-9, 13, 12, 6, ink, -28), C(-9, 13, 9, 3, 0x91B44B, -28), C(-8, 14, 5, 2, 0xC4E26D, -28),
        C(9, 13, 12, 6, ink, 28), C(9, 13, 9, 3, 0x91B44B, 28), C(8, 14, 5, 2, 0xC4E26D, 28),
        -- Plump warm tangerine-apricot body with coral cheek blush (distinct 44px tier step from red apple)
        C(-6, -4, 20, 24, ink, 8), C(6, -4, 20, 24, ink, -8),
        C(-6, -4, 16, 20, 0xF5943B, 8), C(6, -4, 16, 20, 0xF5943B, -8), C(0, -6, 18, 16, 0xF5943B),
        C(6, -7, 13, 12, 0xDF7653, -16), C(6, -10, 11, 8, 0xC45628, -18, 165), C(3, -13, 9, 3, 0xFFC066, 12, 145),
        C(0, 5, 7, 4, 0xB85424), C(-8, 1, 10, 12, 0xFFB854, 16), C(-9, 3, 5, 7, warm, 22, 180), C(-10, 5, 3, 5, light, 22),
    },
    best_apple = food_def { -- Tier 3 radiant golden royal apple with THREE crown leaves & star sparkle.
        -- Warm-white sticker rim
        C(-6, -5, 24, 26, rim, 8), C(6, -5, 24, 26, rim, -8), C(0, -9, 22, 17, rim),
        C(-10, 12, 14, 9, rim, -34), C(0, 14, 10, 14, rim), C(10, 12, 14, 9, rim, 34),
        -- Three-leaf emerald crown
        C(-10, 12, 11, 6, ink, -34), C(-10, 12, 8, 3, 0x789D46, -34), C(-9, 13, 4, 2, 0xB4DA68, -34),
        C(10, 12, 11, 6, ink, 34), C(10, 12, 8, 3, 0x789D46, 34), C(9, 13, 4, 2, 0xB4DA68, 34),
        C(0, 14, 7, 11, ink), C(0, 14, 4, 8, 0x789D46), C(0, 15, 2, 5, 0xB4DA68),
        -- Radiant golden apple body & cheek star gleam
        C(-6, -5, 20, 23, ink, 8), C(6, -5, 20, 23, ink, -8),
        C(-6, -5, 16, 19, 0xEFB742, 8), C(6, -5, 16, 19, 0xEFB742, -8), C(0, -7, 18, 15, 0xEFB742),
        C(6, -10, 13, 10, 0xC68324, -18), C(3, -13, 9, 3, 0xFFE080, 12, 140), C(0, 4, 7, 4, 0xB2701C),
        C(-8, 0, 10, 11, 0xFFD966, 16), C(-9, 2, 5, 7, warm, 22, 175), C(-10, 4, 3, 5, light, 22),
        S4(7, 1, 7, 7, light),
    },
    bread_crumbs = food_def { -- Trio of crunchy golden toasted bread crumbs with tight individual die-cut rims.
        -- Warm-white sticker rim (tight cluster, zero white puddle)
        C(-10, -4, 16, 14, rim, 15), C(-1, 6, 15, 17, rim, -12), C(9, -3, 19, 20, rim, 14),
        -- Small left toasted crumb
        C(-10, -4, 12, 10, ink, 15), C(-10, -4, 8, 6, 0xC78744, 15), C(-11, -3, 5, 3, 0xF7CC80, 15), C(-11, -3, 2, 1, light, 15),
        -- Tall middle crumb
        C(-1, 6, 11, 13, ink, -12), C(-1, 6, 7, 9, 0xC78744, -12), C(0, 3, 5, 4, 0x995A2A, -12),
        C(-2, 8, 4, 5, 0xF7CC80, -12), C(-3, 9, 2, 2, light),
        -- Large golden right chunk
        C(9, -3, 15, 16, ink, 14), C(9, -3, 11, 12, 0xC78744, 14), C(11, -6, 8, 6, 0x995A2A, 10),
        C(8, 0, 8, 8, 0xE2A55A, 14), C(7, 1, 5, 5, 0xF7CC80, 14), C(6, 2, 3, 3, warm, 14),
        C(6, 3, 2, 2, light), C(10, -4, 2, 2, 0x995A2A), C(7, -5, 2, 1, 0x995A2A),
    },
    milk = food_def { -- Tier 1 classic slim glass milk bottle with 1-tier sky-blue cap & single stripe.
        -- Warm-white sticker rim
        R(0, -10, 26, 20, rim), C(0, -3, 26, 22, rim), R(0, 9, 14, 14, rim), R(0, 16, 19, 9, rim),
        -- Classic bottle silhouette & creamy fill
        R(0, 9, 10, 13, ink), C(0, -3, 22, 19, ink), R(0, -10, 22, 16, ink),
        R(0, 9, 6, 12, 0xF6EDDC), C(0, -3, 18, 15, 0xF6EDDC), R(0, -10, 18, 13, 0xF6EDDC),
        R(5, -10, 6, 13, 0xDDD0BC, 0, 165),
        -- 1-tier sky-blue cap & single belly stripe
        R(0, 16, 15, 6, ink), R(0, 16, 11, 3, 0x5DADD9), R(-2, 17, 5, 1, light, 0, 190),
        R(0, -7, 18, 5, 0x5DADD9), R(5, -7, 6, 5, 0x3D8BB8, 0, 160), C(0, 5, 6, 3, 0xDFEEF5, 0, 160),
        -- Glass bottle highlights
        R(-5, -10, 3, 12, warm, 0, 175), C(-5, 0, 4, 7, light, 14, 210), R(-5, -9, 2, 7, light, 0, 220),
        C(-2, 10, 2, 5, light, 0, 190), R(0, -15, 12, 2, warm, 0, 140),
    },
    better_milk = food_def { -- Tier 2 stout twin-handled ceramic milk jug with rounded shoulders & 2-step blue cap.
        -- Warm-white sticker rim (softened ceramic jug silhouette)
        C(0, -6, 27, 26, rim), C(0, 3, 27, 16, rim), C(-13, 3, 12, 12, rim), C(13, 3, 12, 12, rim),
        C(0, 11, 23, 9, rim), C(0, 16, 17, 9, rim), C(0, -14, 26, 11, rim),
        -- Twin side jug handles
        C(-13, 3, 9, 9, ink), C(13, 3, 9, 9, ink), C(-13, 3, 5, 5, 0x4F9EC9), C(13, 3, 5, 5, 0x4F9EC9),
        -- Rounded cream ceramic jug body
        C(0, -6, 23, 22, ink), C(0, 3, 23, 13, ink), C(0, -14, 22, 8, ink),
        C(0, -6, 19, 18, 0xF6EDDC), C(0, 3, 19, 10, 0xF6EDDC), C(0, -14, 18, 5, 0xF6EDDC),
        C(5, -6, 7, 17, 0xDDD0BC, 0, 165),
        -- Soft rounded 2-stepped cap & two curved ceramic blue bands
        C(0, 11, 19, 6, ink), C(0, 16, 13, 6, ink),
        C(0, 11, 15, 3, 0x4F9EC9), C(0, 16, 9, 3, 0x4F9EC9),
        C(0, -2, 17, 4, 0x4F9EC9), C(0, -8, 17, 4, 0x4F9EC9),
        -- Jug gloss reflections
        C(-5, -6, 4, 13, warm, 8, 175), C(-5, 2, 3, 6, light, 10, 220),
        C(-2, 16, 4, 2, light, 0, 200), C(-13, 4, 2, 2, light, 0, 190),
    },
    best_milk = food_def { -- Tier 3 footed royal dairy carafe with 3-stepped crown cap & star medallion.
        -- Warm-white sticker rim
        C(-8, -15, 11, 10, rim), C(8, -15, 11, 10, rim), C(0, -4, 34, 27, rim),
        R(0, 9, 25, 8, rim), R(0, 14, 19, 7, rim), R(0, 18, 13, 6, rim),
        -- Footed royal dairy urn body
        C(-8, -15, 8, 7, ink), C(8, -15, 8, 7, ink), C(-8, -15, 5, 4, 0xFFF1D5), C(8, -15, 5, 4, 0xFFF1D5),
        C(0, -4, 30, 24, ink), C(0, -4, 26, 20, 0xFFF1D5), C(6, -8, 15, 12, 0xE2CFAF, -12, 170),
        -- 3-stepped royal-blue crown cap
        R(0, 9, 21, 6, ink), R(0, 14, 15, 5, ink), R(0, 18, 9, 4, ink),
        R(0, 9, 17, 3, 0x4284BD), R(0, 14, 11, 3, 0x4284BD), R(0, 18, 6, 2, 0x6AA8DC),
        -- Royal blue belly medallion, star crest & highlights
        C(0, -5, 24, 10, 0x4284BD), C(0, -5, 14, 8, 0x2F6699), S4(0, -5, 8, 8, 0xFFF1D5),
        C(-8, 1, 7, 8, warm, 20, 170), C(-9, 2, 4, 5, light, 20),
        R(-5, 9, 5, 2, light, 0, 190), C(-2, 18, 3, 1, light), C(0, -12, 12, 2, warm, 0, 150),
    },
    chocolate_milk = food_def { -- Tier 1 milk-chocolate bottle with softly curved C-handle & rounded plum-cocoa cap.
        -- Warm-white sticker rim (soft curved rim around handle, base & cap)
        C(9, -1, 16, 19, rim), C(-3, -4, 24, 26, rim), C(-3, -13, 23, 12, rim), C(-3, 15, 20, 10, rim),
        -- Rounded right C-handle
        C(10, 4, 9, 4, ink), C(10, -6, 9, 4, ink), C(12, -1, 5, 14, ink), C(12, -1, 2, 10, 0x684754),
        -- Milk-chocolate bottle body with soft rounded bottom
        C(-3, -4, 20, 22, ink), C(-3, -13, 19, 9, ink), R(-3, 7, 14, 12, ink),
        C(-3, -4, 16, 18, 0xBD855F), C(-3, -13, 15, 6, 0xBD855F), R(-3, 7, 10, 10, 0xBD855F),
        C(1, -8, 10, 12, 0x945D3E, 0, 160),
        -- Rounded 1-step plum cap & curved belly band
        C(-3, 15, 16, 7, ink), C(-3, 15, 12, 4, 0x684754), C(-3, -6, 15, 6, 0x684754),
        C(-3, -6, 6, 4, 0xE6B08A), C(-5, 16, 5, 2, light, 0, 185),
        -- Glossy highlights
        C(-7, -2, 5, 10, warm, 10, 165), C(-8, 0, 3, 6, light, 10),
        C(-6, -11, 4, 3, warm, 0, 150), C(-6, 7, 2, 4, light, 0, 180),
    },
    better_chocolate_milk = food_def { -- Tier 2 stout cocoa pitcher with tall handle, 2-step caramel cap & plum band.
        -- Warm-white sticker rim (clean rectangular wrap around handle corners)
        R(10, 0, 15, 22, rim), C(-4, -6, 27, 28, rim), R(-4, 6, 18, 13, rim),
        R(-4, 12, 22, 8, rim), R(-4, 17, 16, 7, rim),
        -- Tall pitcher handle
        R(8, 7, 12, 4, ink), R(8, -7, 12, 4, ink), R(13, 0, 4, 18, ink), R(13, 0, 2, 14, 0xE8B27C),
        -- Plump cocoa pitcher body
        C(-4, -6, 23, 24, ink), R(-4, 6, 14, 11, ink),
        C(-4, -6, 19, 20, 0xAD765A), R(-4, 6, 10, 10, 0xAD765A), C(1, -10, 13, 12, 0x824E3B, -12, 165),
        -- 2-stepped caramel cap & plum-cocoa label
        R(-4, 12, 18, 6, ink), R(-4, 17, 12, 5, ink), R(-4, 12, 14, 3, 0xE8B27C), R(-4, 17, 8, 2, warm),
        R(-4, -6, 18, 8, 0x684754), C(-4, -6, 10, 6, 0xE8B27C), C(-4, -6, 5, 3, 0x684754),
        -- Highlights
        C(-9, -1, 5, 9, warm, 18, 165), C(-10, 1, 3, 5, light, 18),
        R(-7, 12, 5, 2, light, 0, 190), C(-4, -14, 8, 2, 0xD29B7B, 0, 130), C(13, 2, 1, 5, light, 0, 170),
    },
    best_chocolate_milk = food_def { -- Tier 3 grand royal dark-cocoa carafe with spout, 3-step gold crown cap & star crest.
        -- Warm-white sticker rim (clean rectangular wrap around grand handle)
        R(10, -1, 16, 23, rim), C(-14, 6, 11, 9, rim, -20), C(-3, -6, 30, 29, rim),
        R(-3, 10, 24, 7, rim), R(-3, 14, 18, 6, rim), R(-3, 18, 12, 6, rim),
        -- Grand golden handle & left pouring spout
        R(9, 7, 13, 4, ink), R(9, -8, 13, 4, ink), R(14, -1, 4, 19, ink), R(14, -1, 2, 15, 0xF3C088),
        C(-14, 6, 8, 6, ink, -20), C(-14, 6, 5, 3, 0xF3C088, -20),
        -- Rich royal dark-cocoa belly
        C(-3, -6, 26, 25, ink), R(-3, 5, 16, 11, ink),
        C(-3, -6, 22, 21, 0x8A574E), R(-3, 5, 12, 10, 0x8A574E), C(2, -10, 15, 12, 0x613634, -12, 175),
        -- 3-stepped golden crown cap
        R(-3, 10, 20, 5, ink), R(-3, 14, 14, 5, ink), R(-3, 18, 8, 4, ink),
        R(-3, 10, 16, 3, 0xF3C088), R(-3, 14, 10, 3, 0xF3C088), R(-3, 18, 5, 2, warm),
        -- Golden 4-star emblem & glossy highlights
        S4(-3, -6, 11, 11, 0xF3C088), C(-3, -6, 4, 4, light),
        C(-9, -1, 6, 10, warm, 18, 165), C(-10, 1, 3, 6, light, 18),
    },
}

local perk = {
    honey = perk_def { -- Plump golden honey teardrop badge (smooth tangent silhouette, instant 24px read).
        -- Warm-white sticker rim
        C(0, -4, 34, 32, rim), T(0, 10, 32, 22, rim),
        -- Smooth tangent teardrop ink & golden honey volume
        C(0, -4, 30, 28, ink), T(0, 10, 27, 16, ink),
        C(0, -4, 26, 24, 0xFFCE65), T(0, 9, 23, 14, 0xFFCE65), C(4, -9, 18, 11, 0xE5A238, -10),
        -- Amber honey swirl rings strictly inside droplet
        C(0, -7, 17, 4, 0xC38232), C(0, -12, 11, 3, 0xC38232), C(0, -14, 9, 2, 0xFFE898, 0, 150),
        -- Liquid golden gloss
        C(-5, 2, 10, 12, 0xFFE28A, 16), C(-6, 2, 6, 10, warm, 20, 175),
        C(-7, 4, 3, 6, light, 20), C(-5, -4, 2, 3, light), C(5, -2, 2, 3, warm, -15, 160),
    },
    meat_bone = perk_def { -- Tilted classic symmetric dog bone with terracotta meat band (distinct from ham food).
        -- Warm-white sticker rim
        R(0, 0, 28, 13, rim, 24), C(-13, 0, 14, 14, rim), C(-9, -9, 14, 14, rim),
        C(9, 9, 14, 14, rim), C(13, 0, 14, 14, rim),
        -- Bone ink silhouette
        R(0, 0, 26, 9, ink, 24), C(-13, 0, 10, 10, ink), C(-9, -9, 10, 10, ink),
        C(9, 9, 10, 10, ink), C(13, 0, 10, 10, ink),
        -- Ivory bone fill, terracotta wrap & knob highlights
        R(0, 0, 24, 6, 0xFFF0C9, 24), C(-13, 0, 7, 7, 0xFFF0C9), C(-9, -9, 7, 7, warm),
        C(9, 9, 7, 7, 0xFFF0C9), C(13, 0, 7, 7, warm),
        R(0, 0, 7, 6, 0xCD745B, 24), R(-5, -1, 6, 2, light, 24, 200),
        C(-13, 1, 3, 2, light), C(8, 10, 3, 2, light),
    },
    garlic = perk_def { -- Single sleek curved pearly garlic clove shield (smooth tangent taper, distinct from 3-clove bulb).
        -- Warm-white sticker rim
        C(-4, -4, 28, 30, rim, 15), T(3, 5, 25, 22, rim, -38),
        -- Curved clove ink & ivory body
        C(-4, -4, 24, 26, ink, 15), T(3, 5, 22, 20, ink, -38),
        C(-4, -4, 20, 22, 0xFFF0D1, 15), T(2, 4, 18, 16, 0xFFF0D1, -38),
        -- Lavender crease shading & pearly gloss strictly inside outline
        C(0, -6, 10, 13, 0xA799CE, 12, 185), C(2, -3, 3, 6, 0x8A7BB5, 18, 150),
        C(-2, -5, 7, 12, warm, 14, 175), C(-5, -1, 5, 13, 0xFFF8E6, 18, 170),
        C(-8, 0, 5, 9, light, 18), C(1, 5, 4, 6, light, -25, 190), C(-7, -8, 2, 2, light),
    },
    cake = perk_def { -- Birthday cake slice with soft plush icing, glowing lit candle & teardrop flame.
        -- Warm-white sticker rim (softened storybook cake & icing contours)
        R(0, -8, 35, 16, rim), C(0, -14, 35, 11, rim), C(0, 0, 39, 13, rim),
        C(0, 7, 11, 14, rim), C(0, 14, 13, 13, rim), T(0, 17, 11, 10, rim),
        -- Softly rounded frosted pink cake base
        R(0, -8, 31, 14, ink), C(0, -14, 31, 8, ink),
        R(0, -8, 27, 12, 0xF69FC1), C(0, -14, 27, 5, 0xD47595), R(0, -6, 27, 3, warm),
        C(0, 0, 35, 9, ink), C(0, 0, 31, 6, warm), C(-8, -3, 7, 5, warm), C(7, -3, 7, 5, warm), C(-7, 1, 10, 2, light),
        -- Rounded golden candle & bright teardrop flame
        C(0, 7, 7, 12, ink), C(0, 7, 4, 9, 0xFFC570),
        C(0, 14, 9, 9, ink), T(0, 16, 8, 8, ink),
        C(0, 14, 6, 6, 0xFF8C42), T(0, 16, 5, 6, 0xFFC570), C(0, 14, 4, 5, 0xFFC570), C(-1, 14, 2, 3, light),
    },
    bread = perk_def { -- Iconic upright sandwich toast slice (distinct from horizontal artisan bread loaf).
        -- Warm-white sticker rim
        R(0, -6, 28, 26, rim), C(-6, 7, 21, 21, rim), C(6, 7, 21, 21, rim),
        -- Toasted brown crust
        R(0, -6, 24, 22, ink), C(-6, 7, 17, 17, ink), C(6, 7, 17, 17, ink),
        R(0, -6, 20, 18, 0xB1744A), C(-6, 7, 13, 13, 0xB1744A), C(6, 7, 13, 13, 0xB1744A),
        -- Soft golden crumb, butter glow & toast pores
        R(0, -5, 16, 16, 0xFFD18A), C(-5, 6, 10, 10, 0xFFD18A), C(5, 6, 10, 10, 0xFFD18A),
        C(4, -7, 10, 10, 0xE8B268, 0, 140), C(-4, 4, 8, 7, warm, 12, 180),
        C(-5, 6, 4, 4, light, 15), C(4, -5, 3, 2, 0xC88A52), C(-3, -7, 2, 2, 0xC88A52),
    },
    chili = perk_def { -- Blazing 3-tongue splash-damage flame emblem (distinct from curved chili pepper food).
        -- Warm-white sticker rim
        C(0, -4, 30, 29, rim), T(1, 7, 26, 27, rim, -6), T(-9, 3, 14, 18, rim, 20), T(10, 1, 12, 16, rim, -22),
        -- Flame ink contour
        C(0, -4, 26, 25, ink), T(1, 7, 22, 23, ink, -6), T(-9, 3, 10, 14, ink, 20), T(10, 1, 9, 12, ink, -22),
        -- Coral-red outer flame
        C(0, -4, 22, 21, 0xFB755A), T(1, 7, 18, 19, 0xFB755A, -6), T(-9, 3, 7, 10, 0xFB755A, 20), T(10, 1, 6, 8, 0xFB755A, -22),
        -- Golden inner flame & white-hot heart
        C(0, -6, 15, 16, 0xFFE08A), T(0, 2, 13, 15, 0xFFE08A, -5),
        C(0, -8, 10, 10, warm), T(0, -3, 8, 9, warm), C(-1, -7, 5, 6, light), C(2, 6, 3, 4, 0xFFE08A, -8, 190),
    },
    melon = perk_def { -- T07 FIXED: smooth rounded watermelon bowl armor, stripes strictly inside green arc (zero 6 o'clock spike).
        -- Warm-white sticker rim (pure smooth round bowl, no downward triangle spike)
        C(0, 4, 38, 22, rim), C(0, -3, 35, 29, rim),
        -- Smooth watermelon bowl silhouette & dark green stripes strictly inside arc
        C(0, 4, 34, 18, ink), C(0, -3, 31, 25, ink),
        C(0, 4, 30, 14, 0x75CA7B), C(0, -3, 27, 21, 0x75CA7B), C(4, -8, 18, 10, 0x4EA35A, -8, 150),
        C(-8, -3, 4, 13, 0x2E7A48, 20), C(8, -3, 4, 13, 0x2E7A48, -20), C(0, -4, 4, 14, 0x2E7A48),
        -- Sliced watermelon top rim (ink divider + lime pith + pink flesh + 3 seeds)
        C(0, 6, 30, 13, ink), C(0, 6, 26, 10, 0xD9ED87), C(0, 7, 21, 7, 0xF06E78),
        C(-5, 7, 2, 3, ink, 18), C(0, 8, 2, 3, ink), C(5, 7, 2, 3, ink, -18),
        -- Glossy armor highlight & 4-star sparkle inside rim
        C(-8, -2, 5, 8, warm, 22, 180), C(-9, 0, 2, 4, light, 22), S4(8, 9, 6, 6, light),
    },
    mushroom = perk_def { -- Magic 1-Up revive mushroom badge with peach cap, rose aura cloud & star sparkle.
        -- Warm-white sticker rim
        C(0, 7, 32, 23, rim), R(0, -4, 15, 21, rim), C(-8, -11, 18, 13, rim, 12), C(8, -11, 18, 13, rim, -12),
        -- Rose revive cloud base & glowing cream stem
        C(-8, -11, 14, 10, ink, 12), C(8, -11, 14, 10, ink, -12),
        C(-8, -11, 10, 6, 0xD97580, 12), C(8, -11, 10, 6, 0xD97580, -12),
        R(0, -4, 11, 19, ink), R(0, -4, 7, 17, warm),
        -- Glowing peach magic cap, twin spots & 1-Up star sparkle
        C(0, 7, 28, 19, ink), C(0, 7, 24, 15, 0xF5AD87), C(4, 3, 17, 7, 0xD97580, -8),
        C(-5, 9, 7, 5, warm, 16), C(5, 10, 5, 4, warm, -16), C(-6, 10, 3, 2, light, 16),
        C(-9, -10, 4, 2, 0xF5AD87, 12, 180), C(9, -10, 4, 2, 0xF5AD87, -12, 180), S4(0, 8, 6, 6, light),
    },
    steak = perk_def { -- T07 P1 FIXED: deep seared crimson-brown prime T-bone chop, all details strictly inside ink outline.
        -- Warm-white sticker rim (clean organic prime chop silhouette)
        C(2, 2, 34, 28, rim, 16), C(-7, -5, 25, 23, rim, 16),
        -- Ink outline & deep seared mahogany-crimson steak body
        C(2, 2, 30, 24, ink, 16), C(-7, -5, 21, 19, ink, 16),
        C(2, 2, 26, 20, 0x9E3D3A, 16), C(-7, -5, 17, 15, 0x9E3D3A, 16),
        -- Deep char underside shadow & caramelized glaze strictly inside meat fill
        C(4, -2, 15, 8, 0x6E2324, 16), C(-2, 5, 11, 6, 0xF48F69, 16, 175),
        -- Bold ivory T-bone & dark grill sear marks (crisp contrast at 24px)
        C(-1, 3, 15, 4, 0xFFE1A5, -24), C(0, -1, 4, 10, 0xFFE1A5, 22), C(-1, 3, 6, 4, warm),
        R(-9, -4, 7, 2, 0x4E1B1D, 48), R(7, 4, 7, 2, 0x4E1B1D, 48), R(7, -1, 6, 2, 0x4E1B1D, 48),
        -- Butter sheen & +20 power sparkle strictly inside upper-right meat
        C(-9, -2, 4, 3, light, 18, 210), C(2, 8, 5, 2, light, 16, 220), S4(8, 7, 5, 5, light),
    },
    peanut = perk_def { -- Iconic tilted figure-8 peanut-in-shell with toasted shell grooves & gloss.
        -- Warm-white sticker rim
        C(5, 7, 22, 21, rim), C(-5, -7, 24, 22, rim), C(0, 0, 17, 20, rim, -35),
        -- Peanut shell ink & golden tan body
        C(5, 7, 18, 17, ink), C(-5, -7, 20, 18, ink), C(0, 0, 13, 17, ink, -35),
        C(5, 7, 14, 13, 0xFFE0A4), C(-5, -7, 16, 14, 0xFFE0A4), C(0, 0, 9, 15, 0xFFE0A4, -35),
        C(1, -6, 11, 12, 0xD8A76E, -35, 165),
        -- Toasted shell seams, cross-hatch ribs & highlights strictly inside shell
        C(2, 5, 3, 10, 0xBA814E, -35), C(-2, -6, 3, 11, 0xBA814E, -35),
        R(6, 7, 8, 1, 0xBA814E, 55), R(-5, -7, 9, 1, 0xBA814E, 55),
        C(3, 9, 6, 5, warm, -25, 185), C(2, 10, 3, 3, light, -25),
        C(-8, -4, 5, 4, warm, -25, 175), C(-9, -4, 3, 2, light, -25),
    },
    coconut = perk_def { -- Half-cracked armored coconut shield with gleaming white meat ring & star sparkle.
        -- Warm-white sticker rim
        C(0, -3, 36, 29, rim), C(0, 5, 38, 22, rim),
        -- Sturdy brown outer coconut shell
        C(0, -3, 32, 25, ink), C(0, 5, 34, 18, ink),
        C(0, -3, 28, 21, 0xC38A58), C(0, 5, 30, 14, 0xC38A58),
        C(4, -8, 19, 10, 0x98633F, -10), C(-7, -6, 6, 4, 0x98633F, 22, 170),
        -- Thick white coconut meat ring & deep hollow cavity
        C(0, 6, 30, 13, ink), C(0, 6, 26, 10, 0xFFF0CF), C(0, 6, 17, 6, warm),
        C(0, 5, 13, 5, 0x704432), C(1, 4, 8, 3, 0x4E2E22),
        C(-7, 8, 7, 2, light, 8), C(7, 8, 4, 2, light, -8, 190),
        -- Shield gloss, bounce light & invincibility star sparkle
        C(-8, -2, 5, 8, warm, 20, 160), C(-9, -1, 2, 4, light, 20),
        S4(8, 9, 7, 7, light), C(0, -11, 10, 2, 0xDDA674, 0, 130),
    },
}

return {food = food, perk = perk}
