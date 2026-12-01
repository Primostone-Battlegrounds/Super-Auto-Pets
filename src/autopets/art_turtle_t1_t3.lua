local palette = require("autopets.art_palette")
local R, C, T, Ring, portrait = palette.R, palette.C, palette.T, palette.Ring, palette.portrait
local ink, light, warm = palette.ink, palette.highlight, palette.warm
local rim, blush = palette.sticker_rim, palette.blush

return {
    -- T1
    ant = portrait { -- Plump 3-segment ruby ant with bouncy antennae, bright warm-white sclera eye and tucked legs (33L).
        -- Seamless warm-white sticker rim
        C(-10, 0, 21, 22, rim, 18), C(0, -3, 14, 14, rim), C(11, 2, 20, 19, rim, -6),
        C(-9, -11, 8, 12, rim, 24), C(0, -12, 8, 11, rim, -4), C(8, -11, 8, 11, rim, -24),
        C(6, 13, 10, 15, rim, 16),
        C(14, 12, 8, 13, rim, -22), C(16, 16, 9, 9, rim),
        -- Tapered little ant legs & bouncy antennae
        C(-9, -11, 4, 10, ink, 24), C(0, -12, 4, 9, ink, -4), C(8, -11, 4, 9, ink, -24),
        C(7, 12, 3, 10, ink, 18), C(5, 16, 5, 5, ink),
        C(14, 12, 3, 10, ink, -22), C(16, 16, 5, 5, ink),
        -- Glossy tilted ruby abdomen with 3-value cel-shading
        C(-10, 0, 17, 18, ink, 18), C(-10, 0, 13, 14, 0xA84235, 18),
        C(-9, -3, 11, 8, 0x7A2A22, 18), C(-12, 4, 8, 5, 0xF08452, 24), C(-13, 5, 4, 2, warm, 24),
        -- Compact thorax
        C(0, -3, 10, 11, ink), C(0, -3, 7, 8, 0xA84235), C(-1, -1, 4, 3, 0xF08452),
        -- Plump expressive head, mandibles, blush & warm-white sclera glossy eye
        C(11, 2, 16, 15, ink, -6), C(11, 2, 12, 11, 0xA84235, -6),
        C(10, 5, 7, 4, 0xF08452, -10), C(15, -2, 6, 4, warm, -8),
        C(13, -1, 4, 2, blush), R(16, -3, 3, 1, ink, 20),
        C(12, 3, 6, 7, light), C(13, 3, 4, 5, ink), C(14, 4, 2, 2, light),
    },
    beaver = portrait { -- Chunky reddish-chestnut beaver with big cross-hatched paddle tail & oversized white buck teeth (35L).
        -- Seamless warm-white sticker rim
        C(-13, -3, 19, 14, rim, 24), C(-1, -7, 28, 24, rim),
        C(9, 3, 24, 22, rim), C(7, 12, 19, 10, rim), C(14, -6, 15, 13, rim),
        -- Huge broad cross-hatched paddle tail & stubby rounded paws
        C(-13, -3, 16, 11, ink, 24), C(-13, -3, 12, 8, 0x592A18, 24),
        R(-13, -3, 9, 1, 0x995B3C, 24), R(-13, -3, 1, 6, 0x995B3C, 24),
        C(-8, -15, 8, 5, ink), C(-8, -15, 5, 3, 0x6E3B25),
        C(5, -15, 8, 5, ink), C(5, -15, 5, 3, 0x6E3B25),
        -- Chubby reddish-chestnut body & soft cream belly
        C(-1, -6, 24, 18, ink), C(-1, -6, 20, 14, 0xAB633D),
        C(-3, -9, 16, 7, 0x75351A), C(2, -8, 13, 10, 0xF6D09B), C(-5, -1, 10, 5, 0xCF784A, 14),
        -- Snug round ears
        C(2, 11, 7, 7, ink), C(2, 11, 4, 4, 0xF6D09B),
        C(13, 12, 6, 6, ink), C(13, 12, 3, 3, 0xF6D09B),
        -- Big friendly head, oversized bright-white buck teeth, puffy cheeks & 3/4 sparkling dual eyes
        C(9, 3, 20, 18, ink), C(9, 3, 16, 14, 0xAB633D), C(7, 8, 9, 4, 0xCF784A, 10),
        C(13, -7, 12, 9, ink), R(11, -7, 4, 6, warm), R(15, -7, 4, 6, warm),
        C(13, -1, 13, 7, 0xF6D09B),
        C(12, 1, 5, 4, ink), C(5, 1, 4, 2, blush),
        C(6, 6, 4, 5, ink), C(7, 7, 2, 2, light),
        C(13, 6, 4, 5, ink), C(14, 7, 2, 2, light),
    },
    cricket = portrait { -- Springy emerald cricket with connected bent jumping leg and sweeping feeler (33L).
        -- Seamless warm-white sticker rim
        C(-5, -5, 27, 15, rim, -12), C(-10, 2, 9, 17, rim, 38), C(-13, -5, 8, 17, rim, -12),
        C(-12, -13, 11, 7, rim), C(2, -11, 8, 10, rim, 12), C(8, -10, 8, 10, rim, -16),
        C(10, 0, 19, 19, rim), C(12, 11, 7, 13, rim, -22), C(16, 16, 10, 6, rim, -26),
        -- Sweeping antenna & connected bent jumping leg + front legs
        C(12, 11, 3, 11, ink, -22), C(16, 16, 7, 3, ink, -26),
        C(-10, 2, 6, 14, ink, 38), C(-10, 2, 3, 10, 0x4A9E49, 38),
        C(-13, -5, 4, 14, ink, -12), C(-12, -13, 8, 4, ink),
        C(2, -11, 4, 8, ink, 12), C(8, -10, 4, 8, ink, -16),
        -- Sleek tilted emerald abdomen & bright lime wing cover
        C(-5, -5, 23, 12, ink, -12), C(-5, -5, 19, 9, 0x4A9E49, -12),
        C(-6, -7, 16, 5, 0x2F6E34, -12), C(-4, -2, 15, 6, 0xCEE46A, -12),
        C(-5, -1, 8, 3, warm, -12),
        -- Adorable round cricket head, blush, smile & bright eye
        C(10, 0, 15, 15, ink), C(10, 0, 12, 12, 0x4A9E49),
        C(8, 4, 7, 4, 0xCEE46A, 15), C(13, -3, 6, 4, warm),
        C(11, -2, 4, 2, blush), R(14, -4, 3, 1, ink, 18),
        C(12, 2, 5, 6, ink), C(13, 3, 2, 2, light),
    },
    duck = portrait { -- Chubby golden duckling with upturned tail, cozy wing and plump bill (32L).
        -- Seamless warm-white sticker rim
        T(-15, 0, 10, 11, rim, 58), C(-4, -6, 29, 20, rim), C(-7, -15, 12, 7, rim),
        C(4, -15, 12, 7, rim), C(6, 5, 22, 21, rim), T(3, 15, 8, 9, rim, 24),
        C(15, 2, 13, 10, rim, -6),
        -- Webbed orange feet & upturned tail tuft
        C(-7, -15, 9, 4, ink), C(-7, -15, 6, 2, 0xEB882E),
        C(4, -15, 9, 4, ink), C(4, -15, 6, 2, 0xEB882E),
        T(-15, 0, 8, 9, ink, 58), T(-14, 0, 5, 6, 0xF4CB4E, 58),
        -- Plump sunny body, belly shadow & layered tucked wing
        C(-4, -6, 25, 17, ink), C(-4, -6, 21, 13, 0xF4CB4E),
        C(-4, -10, 17, 6, 0xD69D2E), C(-6, -4, 15, 9, 0xEB882E, 12),
        C(-7, -3, 10, 5, 0xF4CB4E, 14), C(-8, -2, 6, 3, warm, 16),
        -- Cheeky little crown feather curl & round cheerful head
        T(3, 15, 5, 7, ink, 24), T(3, 14, 3, 4, 0xF4CB4E, 24),
        C(6, 5, 18, 17, ink), C(6, 5, 14, 13, 0xF4CB4E),
        C(4, 9, 8, 4, 0xFFF099, 14),
        -- Plump rounded orange duckbill, blush & big bright eye
        C(15, 2, 10, 7, ink, -6), C(15, 2, 7, 4, 0xEB882E, -6), C(16, 3, 4, 2, warm, -6),
        C(9, 1, 4, 3, blush),
        C(9, 6, 5, 6, ink), C(10, 7, 2, 2, light),
    },
    fish = portrait { -- Lively plump sky-blue fish with forked tail, dorsal fin and rosy cheek (32L).
        -- Seamless warm-white sticker rim
        C(-15, 5, 12, 14, rim, 34), C(-15, -5, 12, 14, rim, -34), C(-10, 0, 12, 11, rim),
        C(-1, 10, 14, 11, rim, 24), C(-1, -10, 12, 9, rim, -24), C(4, 0, 33, 23, rim),
        -- Forked tail & fins
        C(-15, 5, 9, 11, ink, 34), C(-15, 5, 5, 8, 0x3D9DCF, 34),
        C(-15, -5, 9, 11, ink, -34), C(-15, -5, 5, 8, 0x3D9DCF, -34),
        C(-10, 0, 9, 8, ink), C(-10, 0, 6, 5, 0x3D9DCF),
        C(-1, 10, 11, 8, ink, 24), C(-1, 10, 7, 5, 0x92E4ED, 24),
        C(-1, -10, 9, 6, ink, -24), C(-1, -10, 6, 3, 0x92E4ED, -24),
        -- Plump ocean-blue body with aqua belly, specular sheen & pectoral fin
        C(4, 0, 29, 19, ink), C(4, 0, 25, 15, 0x3D9DCF),
        C(5, -4, 19, 7, 0x92E4ED), C(3, 5, 15, 5, 0x6EC4EA, 8), C(1, 6, 7, 2, warm, 10),
        C(0, -2, 10, 7, 0x266F9C, -20), C(1, -2, 7, 5, 0x92E4ED, -20),
        -- Cute pursed lip, rosy blush & big sparkling eye
        C(16, -2, 6, 4, warm), R(17, -3, 3, 1, ink, 15),
        C(12, -2, 4, 3, blush),
        C(12, 3, 5, 6, ink), C(13, 4, 2, 2, light),
    },
    horse = portrait { -- Graceful chestnut pony with flowing mane, tapered legs and soft muzzle (35L).
        -- Seamless warm-white sticker rim
        C(-5, -4, 27, 17, rim), C(-17, -6, 10, 14, rim, 26),
        C(-11, -13, 10, 15, rim, 8), C(3, -13, 10, 15, rim, -8),
        C(6, 3, 12, 19, rim, -16), C(2, 11, 11, 18, rim, -16),
        C(11, 10, 19, 14, rim, -18), C(9, 16, 15, 10, rim),
        -- Flowing dark chestnut tail and tapered angled hooved legs
        C(-17, -6, 7, 11, ink, 26), C(-17, -6, 4, 8, 0x623924, 26),
        C(-11, -12, 6, 12, ink, 8), C(-11, -11, 3, 9, 0xB46A41, 8), C(-12, -16, 6, 4, ink),
        C(3, -12, 6, 12, ink, -8), C(3, -11, 3, 9, 0xB46A41, -8), C(4, -16, 6, 4, ink),
        -- Sleek body with 3-value warm chestnut shading
        C(-5, -4, 23, 14, ink), C(-5, -4, 19, 10, 0xB46A41),
        C(-5, -7, 16, 5, 0x8A4A2B), C(-7, -1, 11, 5, 0xD89162, 8),
        -- Soft layered flowing mane & gracefully angled neck
        C(1, 9, 7, 12, ink, -16), C(1, 9, 4, 9, 0x623924, -16),
        C(4, 14, 6, 7, ink, -14), C(4, 14, 3, 5, 0x623924, -14),
        C(6, 3, 9, 16, ink, -16), C(6, 3, 6, 13, 0xB46A41, -16),
        -- Perky pointed ears & expressive horse face with warm muzzle
        T(6, 17, 4, 6, ink, 16), T(12, 17, 4, 6, ink, -16),
        C(11, 10, 16, 11, ink, -18), C(11, 10, 12, 8, 0xB46A41, -18),
        C(15, 7, 8, 6, warm, -18), C(17, 7, 2, 2, 0x623924),
        C(11, 7, 4, 3, blush),
        C(10, 11, 5, 5, ink), C(11, 12, 2, 2, light),
    },
    mosquito = portrait { -- Cheeky plum mosquito with swept lavender wings, warm-white sclera eye and crisp proboscis (31L).
        -- Seamless warm-white sticker rim
        C(-11, 10, 12, 18, rim, 34), C(-3, 12, 11, 17, rim, 12),
        C(-10, -4, 17, 12, rim, 28), C(-1, 1, 16, 14, rim), C(8, 3, 18, 17, rim),
        C(-5, -8, 7, 13, rim, 16), C(3, -7, 7, 13, rim, -16),
        T(15, 1, 7, 13, rim, -100),
        -- Swept translucent-style lavender wings
        C(-11, 10, 9, 15, ink, 34), C(-11, 10, 6, 11, 0xD6D0F7, 34),
        C(-3, 12, 8, 14, ink, 12), C(-3, 12, 5, 10, 0xD6D0F7, 12), C(-4, 14, 3, 5, light, 12),
        -- Attached dangling legs & sharp needle proboscis
        C(-5, -8, 3, 11, ink, 16), C(3, -7, 3, 11, ink, -16),
        T(15, 1, 4, 11, ink, -100),
        -- Tapered striped abdomen & compact thorax
        C(-10, -4, 14, 9, ink, 28), C(-10, -4, 10, 6, 0x685881, 28),
        C(-12, -5, 3, 5, 0xD6D0F7, 28), C(-8, -3, 3, 5, 0xD6D0F7, 28),
        C(-1, 1, 13, 11, ink), C(-1, 1, 9, 8, 0x685881), C(-2, 3, 5, 3, 0x9180AD),
        -- Cute round head, warm cheek shine, blush & bright warm-white sclera eye
        C(8, 3, 15, 14, ink), C(8, 3, 11, 10, 0x685881), C(7, 6, 6, 3, 0x9180AD),
        C(9, 0, 5, 3, warm), C(8, 0, 3, 2, blush),
        C(10, 4, 7, 7, light), C(11, 4, 4, 5, ink), C(12, 5, 2, 2, light),
    },
    otter = portrait { -- Sleek river-slate blue-grey otter hugging a coral clam shell with long sweeping tail & crisp whiskers (35L).
        -- Seamless warm-white sticker rim
        C(-14, -5, 15, 10, rim, 22), C(-3, -7, 29, 20, rim),
        C(8, 4, 24, 21, rim), C(-1, 9, 8, 8, rim), C(15, 10, 8, 8, rim),
        -- Long tapered slate-grey otter tail & webbed river paws
        C(-14, -5, 13, 6, ink, 22), C(-14, -5, 9, 3, 0x556B7A, 22),
        C(-9, -14, 8, 5, ink), C(-9, -14, 5, 3, 0x556B7A),
        C(5, -14, 8, 5, ink), C(5, -14, 5, 3, 0x556B7A),
        -- Sleek cool slate-blue body, warm-cream belly & coral-pink scallop clam prop
        C(-3, -6, 25, 15, ink), C(-3, -6, 21, 11, 0x768D9E),
        C(-4, -9, 17, 5, 0x556B7A), C(2, -7, 14, 9, warm), C(-6, -2, 10, 4, 0x9EB6C7, 10),
        C(4, -8, 10, 9, ink), C(4, -8, 7, 6, 0xF2798F), C(5, -7, 4, 3, 0xFFB8C6),
        -- Low-set neat ears & friendly rounded slate-grey head
        C(-1, 9, 5, 5, ink), C(-1, 9, 2, 2, warm),
        C(15, 10, 5, 5, ink), C(15, 10, 2, 2, warm),
        C(8, 4, 20, 16, ink), C(8, 4, 16, 12, 0x768D9E), C(6, 8, 8, 4, 0x9EB6C7, 12),
        -- Broad cream cheeks, triangle nose, crisp whiskers & 3/4 sparkling dual eyes
        C(12, -1, 13, 8, ink), C(12, -1, 10, 5, warm),
        T(12, 1, 5, 4, ink, 180),
        R(17, -1, 5, 1, ink, 10), R(17, -3, 5, 1, ink, -12),
        C(6, 6, 4, 5, ink), C(7, 7, 2, 2, light),
        C(13, 6, 4, 5, ink), C(14, 7, 2, 2, light),
    },
    pig = portrait { -- Chubby rosy piglet with pink curled tail, floppy ears, oval snout & 3/4 dual eyes (34L).
        -- Seamless warm-white sticker rim
        C(-16, 0, 11, 11, rim), C(-3, -6, 29, 25, rim),
        C(8, 3, 24, 22, rim), C(15, -2, 14, 12, rim),
        C(1, 13, 10, 11, rim, 26), C(13, 13, 10, 11, rim, -26),
        -- Coiled pink piggy tail & berry trotters
        C(-16, 0, 8, 8, ink), C(-16, 0, 5, 5, 0xEF8CA6), C(-16, 0, 2, 2, ink),
        C(-9, -14, 7, 6, ink), C(-9, -15, 4, 3, 0xB44E76),
        C(4, -14, 7, 6, ink), C(4, -15, 4, 3, 0xB44E76),
        -- Round rosy body with 3-value shading
        C(-3, -5, 25, 20, ink), C(-3, -5, 21, 16, 0xEF8CA6),
        C(-3, -9, 17, 7, 0xD46888), C(-7, 0, 11, 5, 0xFFB8CB, 14),
        -- Soft folded ears
        C(1, 13, 7, 8, ink, 26), C(1, 13, 4, 5, 0xB44E76, 26),
        C(13, 13, 7, 8, ink, -26), C(13, 13, 4, 5, 0xEF8CA6, -26),
        -- Plump head, distinct oval piggy snout, two nostrils & 3/4 sparkling dual eyes
        C(8, 3, 20, 18, ink), C(8, 3, 16, 14, 0xEF8CA6), C(6, 8, 9, 4, 0xFFB8CB, 12),
        C(15, -2, 10, 9, ink), C(15, -2, 7, 6, 0xFFB8CB), C(14, 0, 4, 2, warm),
        C(13, -2, 2, 3, 0xB44E76), C(17, -2, 2, 3, 0xB44E76),
        C(5, 2, 4, 2, blush),
        C(6, 6, 4, 5, ink), C(7, 7, 2, 2, light),
        C(13, 6, 4, 5, ink), C(14, 7, 2, 2, light),
    },
    pigeon = portrait { -- Proud city pigeon with iridescent teal neck and sweeping tail (34L).
        -- Seamless warm-white sticker rim
        C(-14, -10, 14, 9, rim, 26), C(-2, -6, 27, 20, rim), C(-4, -15, 9, 8, rim),
        C(5, -15, 9, 8, rim), C(6, 3, 15, 19, rim, -10), C(9, 11, 18, 16, rim),
        T(17, 10, 9, 9, rim, -94),
        -- Dainty coral feet & sweeping slate tail
        C(-4, -15, 6, 5, ink), C(-4, -15, 3, 3, 0xD9787E),
        C(5, -15, 6, 5, ink), C(5, -15, 3, 3, 0xD9787E),
        C(-14, -10, 11, 6, ink, 26), C(-14, -10, 7, 3, 0x556482, 26),
        -- Plump slate-blue body, folded wing & wingbar
        C(-2, -6, 23, 16, ink), C(-2, -6, 19, 12, 0x7485A7),
        C(-2, -9, 16, 5, 0x556482), C(-6, -4, 15, 8, 0x99AAC9, 12),
        R(-6, -5, 10, 2, 0x556482, 12),
        -- Iridescent teal neck collar & round head
        C(6, 3, 12, 16, ink, -10), C(6, 3, 8, 13, 0x48AC9B, -10), C(5, 5, 5, 7, 0x76D4C2, -10),
        C(9, 11, 14, 13, ink), C(9, 11, 10, 9, 0x7485A7), C(8, 14, 6, 3, 0xA8B9D6, 10),
        -- Crisp beak with cere, blush & bright eye
        T(17, 10, 6, 7, ink, -94), T(16, 10, 4, 4, warm, -94), C(14, 11, 3, 2, light),
        C(12, 8, 4, 2, blush),
        C(10, 12, 5, 5, ink), C(11, 13, 2, 2, light),
    },

    -- T2
    crab = portrait { -- Snappy coral crab with warm-white eyeball stalks and cohesive raised pincer claw (35L).
        -- Seamless warm-white sticker rim
        C(-13, -11, 15, 11, rim, 32),
        C(-3, -5, 30, 22, rim), C(-5, 9, 11, 15, rim, 14), C(5, 9, 11, 15, rim, -14),
        C(11, -1, 13, 9, rim, 26), C(15, 5, 12, 10, rim, -24), C(15, -1, 11, 9, rim, 24),
        -- Scuttling legs & cohesive raised front pincer claw
        C(-15, -9, 7, 4, ink, 28), C(-11, -13, 6, 4, ink, 38), C(4, -13, 6, 4, ink, -38),
        C(11, -1, 10, 5, ink, 26), C(11, -1, 7, 3, 0xDE6048, 26),
        C(15, 5, 9, 7, ink, -24), C(15, 5, 6, 4, 0xFFAC69, -24),
        C(15, -1, 8, 6, ink, 24), C(15, -1, 5, 3, 0xDE6048, 24),
        -- Eyestalks & left warm-white sclera eyeball
        C(-5, 7, 4, 10, ink, 14), C(-5, 7, 2, 7, 0xDE6048, 14),
        C(5, 7, 4, 10, ink, -14), C(5, 7, 2, 7, 0xDE6048, -14),
        C(-6, 11, 8, 8, ink), C(-6, 11, 6, 6, light), C(-5, 11, 4, 4, ink), C(-4, 12, 2, 2, light),
        -- Glossy coral carapace with 3-value shading & blush
        C(-3, -4, 25, 16, ink), C(-3, -4, 21, 12, 0xDE6048),
        C(-3, -7, 17, 5, 0xA83D2C), C(-6, -1, 12, 5, 0xFFAC69, 10), C(-7, 0, 6, 2, warm, 10),
        C(2, -5, 4, 2, blush), R(-1, -6, 5, 1, ink),
        -- Bright right periscope eyeball with warm-white sclera
        C(6, 11, 8, 8, ink), C(6, 11, 6, 6, light), C(7, 11, 4, 4, ink), C(8, 12, 2, 2, light),
    },
    flamingo = portrait { -- Elegant S-neck pink flamingo standing on one leg with fuller head & hooked bill (34L).
        -- Seamless warm-white sticker rim
        C(-3, -13, 9, 16, rim), C(-2, -18, 10, 7, rim), C(2, -10, 11, 7, rim, -24), C(-1, -13, 10, 6, rim, 18),
        T(-16, -5, 9, 10, rim, 76), C(-5, -3, 25, 16, rim, -10),
        C(5, 4, 10, 17, rim, -24), C(8, 12, 10, 14, rim, 16),
        C(11, 15, 18, 14, rim), C(16, 12, 9, 11, rim, -12),
        -- Standing leg & iconic tucked bent leg
        C(-3, -13, 3, 12, ink), C(-3, -13, 1, 9, 0xAC3E65), C(-2, -18, 6, 3, ink),
        C(2, -10, 8, 3, ink, -26), C(-1, -13, 7, 3, ink, 18),
        -- Sleek pink body, tail & layered rose wing
        T(-15, -5, 6, 7, ink, 76), T(-14, -5, 3, 4, 0xEE7D9F, 76),
        C(-5, -3, 21, 13, ink, -10), C(-5, -3, 17, 10, 0xEE7D9F, -10),
        C(-6, -4, 13, 6, 0xAC3E65, -8), C(-7, -1, 9, 4, 0xFFB3CA, -12),
        -- Graceful S-curved neck
        C(5, 4, 7, 14, ink, -24), C(5, 4, 4, 11, 0xEE7D9F, -24),
        C(8, 12, 7, 11, ink, 16), C(8, 12, 4, 9, 0xEE7D9F, 16),
        -- Fuller flamingo head & unmistakable down-hooked black-tipped bill
        C(11, 15, 15, 12, ink), C(11, 15, 11, 9, 0xEE7D9F), C(10, 18, 5, 2, 0xFFB3CA),
        C(16, 14, 7, 5, ink, -18), C(16, 14, 4, 3, warm, -18),
        T(18, 10, 5, 7, ink, 170),
        C(12, 12, 3, 2, blush),
        C(11, 15, 5, 5, ink), C(12, 16, 2, 2, light),
    },
    hedgehog = portrait { -- Cozy spiky chestnut hedgehog with warm peach face and button nose (35L).
        -- Seamless warm-white sticker rim
        T(-14, 1, 12, 12, rim, 56), T(-12, 8, 12, 14, rim, 32), T(-5, 11, 13, 14, rim, 8),
        T(2, 10, 12, 13, rim, -16), T(8, 6, 10, 11, rim, -38),
        C(-5, -4, 28, 22, rim), C(-4, -14, 22, 8, rim),
        C(8, -4, 21, 17, rim), C(16, -6, 12, 9, rim, -12),
        -- Cozy layered chestnut quills (all filled richly)
        T(-14, 1, 9, 9, ink, 56), T(-12, 8, 9, 11, ink, 32), T(-5, 11, 10, 11, ink, 8),
        T(2, 10, 9, 10, ink, -16), T(8, 6, 7, 8, ink, -38),
        T(-13, 1, 6, 6, 0x845444, 56), T(-12, 7, 6, 8, 0x845444, 32), T(-5, 10, 6, 8, 0x845444, 8),
        T(2, 9, 6, 7, 0x845444, -16), T(7, 5, 4, 5, 0x845444, -38),
        -- Little paws & plump quill-back body
        C(-10, -14, 7, 4, ink), C(2, -14, 7, 4, ink),
        C(-5, -4, 24, 19, ink), C(-5, -4, 20, 15, 0x845444),
        C(-6, -8, 17, 6, 0x5B362A), C(-7, 0, 11, 6, 0xAD735E, 14),
        -- Warm peach face, cute ear, tapered snout, shiny button nose & bright eye
        C(7, -4, 18, 14, ink), C(7, -4, 14, 11, 0xF3B580),
        C(4, 5, 6, 6, ink), C(4, 5, 3, 3, 0xF3B580),
        C(15, -6, 9, 6, ink, -12), C(14, -6, 7, 4, warm, -12),
        C(19, -5, 4, 4, ink), C(11, -6, 4, 2, blush),
        C(10, -2, 5, 6, ink), C(11, -1, 2, 2, light),
    },
    kangaroo = portrait { -- Athletic cute kangaroo with pouch, strong tail and tall expressive ears (38L).
        -- Seamless warm-white sticker rim
        C(-14, -12, 16, 9, rim, 24), C(-1, -5, 24, 24, rim, -8),
        C(1, -16, 18, 8, rim), C(8, -3, 10, 7, rim, -16),
        C(6, 5, 11, 14, rim, -16), C(10, 9, 19, 14, rim, -12),
        C(3, 15, 8, 14, rim, 24), C(11, 15, 8, 14, rim, -14),
        -- Ground-bracing tail & springy hind foot
        C(-14, -12, 13, 6, ink, 24), C(-14, -12, 9, 3, 0xC27C43, 24),
        C(1, -16, 15, 5, ink), C(1, -16, 11, 3, 0xC27C43),
        -- Upright pear body, creamy belly & iconic pouch lip
        C(-1, -5, 20, 21, ink, -8), C(-1, -5, 16, 17, 0xC27C43, -8),
        C(-5, -6, 10, 13, 0x945729, -8), C(2, -5, 11, 14, 0xFFE0AD, -8),
        C(3, -8, 10, 6, 0xC27C43, -6), C(4, -5, 9, 2, 0x8F5327, -6),
        -- Cute tucked front paw & graceful neck
        C(8, -3, 7, 4, ink, -16), C(8, -3, 4, 2, 0xC27C43, -16),
        C(6, 5, 8, 11, ink, -16), C(6, 5, 5, 9, 0xC27C43, -16),
        -- Tall upright ears
        C(3, 15, 5, 11, ink, 24), C(3, 15, 3, 8, 0xFFE0AD, 24),
        C(11, 15, 5, 11, ink, -14), C(11, 15, 3, 8, 0xFFE0AD, -14),
        -- Sweet kangaroo head, warm muzzle, nose, blush & big bright eye
        C(10, 9, 16, 11, ink, -12), C(10, 9, 12, 8, 0xC27C43, -12),
        C(8, 11, 7, 4, 0xE09E63, -8), C(15, 7, 7, 5, warm, -12),
        C(18, 8, 3, 3, ink), C(12, 6, 4, 2, blush),
        C(11, 10, 5, 5, ink), C(12, 11, 2, 2, light),
    },
    peacock = portrait { -- Regal fan-tailed peacock with jewel eyespots, warm-white sclera eye, blush & golden beak (35L).
        -- Seamless warm-white sticker rim
        C(-11, 1, 22, 24, rim, 38), C(-2, 10, 23, 22, rim, -10),
        C(0, -10, 22, 19, rim), C(10, 1, 12, 20, rim, -8), C(12, 11, 20, 20, rim),
        -- Lush emerald scalloped tail plumes & jewel eyespots (strictly inside fan)
        C(-14, -2, 11, 15, ink, 46), C(-13, 6, 10, 16, ink, 24), C(-6, 11, 10, 17, ink, 2),
        C(2, 10, 10, 16, ink, -20),
        C(-14, -2, 8, 12, 0x71C76B, 46), C(-13, 6, 7, 13, 0x71C76B, 24), C(-6, 11, 7, 14, 0x71C76B, 2),
        C(2, 10, 7, 13, 0x71C76B, -20),
        C(-13, 5, 5, 7, 0x247F9E, 26), C(-13, 5, 3, 4, warm, 26),
        C(-6, 11, 5, 7, 0x247F9E, 4), C(-6, 11, 3, 4, warm, 4),
        C(2, 9, 5, 7, 0x247F9E, -18), C(2, 9, 3, 4, warm, -18),
        -- Feet & royal sapphire body
        C(-3, -16, 5, 4, ink), C(3, -16, 5, 4, ink),
        C(1, -9, 18, 13, ink), C(1, -9, 14, 9, 0x247F9E), C(0, -11, 11, 4, 0x16536B),
        -- Proud neck, delicate crest, fuller regal head, golden beak, blush & bright sclera eye
        C(10, 1, 9, 17, ink, -8), C(10, 1, 6, 14, 0x247F9E, -8),
        T(10, 17, 7, 6, ink),
        C(11, 10, 14, 12, ink), C(11, 10, 10, 9, 0x247F9E),
        T(18, 9, 5, 6, ink, -92), T(17, 9, 3, 4, warm, -92),
        C(13, 7, 3, 2, blush),
        C(12, 10, 6, 6, light), C(13, 10, 4, 4, ink), C(14, 11, 2, 2, light),
    },
    rat = portrait { -- Cheeky lavender-grey rat with connected curving pink tail, snug ears & 3/4 dual eyes (34L).
        -- Seamless warm-white sticker rim
        C(-15, -1, 9, 15, rim, 20), C(-13, 6, 12, 7, rim, -32), C(-4, -6, 28, 20, rim),
        C(-2, -14, 21, 7, rim), C(7, 6, 20, 13, rim),
        C(9, -1, 21, 18, rim), C(15, -5, 13, 10, rim, -10),
        -- Connected bare pink whip tail & pink paws
        C(-15, -1, 5, 12, ink, 20), C(-13, 6, 9, 4, ink, -32),
        C(-15, -1, 3, 9, 0xED9EB4, 20), C(-13, 6, 6, 2, 0xED9EB4, -32),
        C(-8, -14, 7, 4, ink), C(-8, -14, 4, 2, 0xED9EB4),
        C(3, -14, 7, 4, ink), C(3, -14, 4, 2, 0xED9EB4),
        -- Plump lavender-grey body with 3-value shading
        C(-4, -6, 24, 17, ink), C(-4, -6, 20, 13, 0x807692),
        C(-4, -10, 16, 5, 0x5B526B), C(-7, -2, 10, 5, 0xA89EBA, 14),
        -- Snug round pink-lined ears attached cleanly to head
        C(3, 6, 9, 9, ink, 16), C(3, 6, 6, 6, 0xED9EB4, 16),
        C(11, 7, 8, 8, ink, -14), C(11, 7, 5, 5, 0xED9EB4, -14),
        -- Cute tapered face, warm muzzle, pink button nose, tucked whiskers & 3/4 sparkling dual eyes
        C(9, -1, 18, 15, ink), C(9, -1, 14, 11, 0x807692),
        C(15, -5, 10, 7, ink, -10), C(14, -5, 8, 5, warm, -10),
        C(19, -4, 4, 4, 0xED9EB4), C(6, -4, 4, 2, blush),
        R(15, -6, 4, 1, ink, 10),
        C(7, 1, 4, 5, ink), C(8, 2, 2, 2, light),
        C(13, 1, 4, 5, ink), C(14, 2, 2, 2, light),
    },
    snail = portrait { -- Cozy garden snail with concentric cinnamon spiral shell and warm-white eyeball stalks (34L).
        -- Seamless warm-white sticker rim
        C(-5, 2, 28, 28, rim), C(0, -10, 39, 13, rim), C(13, -4, 18, 14, rim, -12),
        C(9, 7, 10, 16, rim, 14), C(16, 7, 11, 16, rim, -12),
        -- Gliding emerald foot & arched head/neck
        C(0, -10, 35, 10, ink), C(0, -10, 31, 6, 0x8ECD71), C(0, -12, 27, 3, 0x5D9E4A),
        -- Eye stalks & left warm-white sclera eyeball
        C(9, 5, 4, 11, ink, 14), C(9, 5, 2, 8, 0x8ECD71, 14),
        C(16, 6, 4, 12, ink, -12), C(16, 6, 2, 9, 0x8ECD71, -12),
        C(8, 11, 8, 8, ink), C(8, 11, 6, 6, light), C(9, 11, 4, 4, ink), C(10, 12, 2, 2, light),
        -- Glossy concentric spiral cinnamon shell
        C(-5, 2, 24, 24, ink), C(-5, 2, 20, 20, 0xCB7C42),
        C(-4, -1, 16, 15, 0x995528), C(-6, 3, 15, 15, 0xCB7C42),
        Ring(-5, 2, 13, 13, 0x995528), C(-5, 2, 8, 8, 0xEBA465),
        C(-5, 2, 4, 4, warm), C(-10, 8, 5, 3, light, 32),
        -- Friendly green head, blush, smile & right warm-white sclera eyeball
        C(13, -4, 15, 11, ink, -12), C(13, -4, 11, 8, 0x8ECD71, -12),
        C(14, -2, 6, 3, 0xB8E89A, -12), C(16, -6, 5, 3, warm),
        C(12, -5, 4, 2, blush), R(16, -6, 3, 1, ink, 16),
        C(16, 11, 8, 8, ink), C(16, 11, 6, 6, light), C(17, 11, 4, 4, ink), C(18, 12, 2, 2, light),
    },
    spider = portrait { -- Cute fuzzy violet spider with connected arched legs and warm-white sclera dual eyes (34L).
        -- Seamless warm-white sticker rim
        C(-14, -4, 10, 15, rim, 34), C(-9, -9, 9, 14, rim, 20),
        C(1, -10, 9, 14, rim, -12), C(11, -9, 10, 14, rim, -32),
        C(-7, 2, 25, 22, rim, 14), C(9, -2, 21, 19, rim), C(16, -5, 8, 7, rim, -18),
        -- Four firmly connected arched spider legs & tiny pedipalps
        C(-14, -4, 5, 13, ink, 34), C(-14, -4, 2, 10, 0x523670, 34),
        C(-9, -9, 5, 12, ink, 20), C(-9, -9, 2, 9, 0x523670, 20),
        C(1, -10, 5, 12, ink, -12), C(1, -10, 2, 9, 0x523670, -12),
        C(11, -9, 5, 12, ink, -32), C(11, -9, 2, 9, 0x523670, -32),
        C(16, -5, 5, 4, ink, -18), C(16, -5, 3, 2, 0xD395E4, -18),
        -- Plump glossy violet abdomen with lilac markings
        C(-7, 2, 21, 18, ink, 14), C(-7, 2, 17, 14, 0x735195, 14),
        C(-6, -1, 14, 7, 0x4E336B, 14), C(-10, 5, 9, 5, 0xD395E4, 22),
        C(-5, 3, 4, 4, 0xD395E4), C(-11, 6, 4, 2, warm, 22),
        -- Cute round cephalothorax, rosy blush & twin warm-white sclera eyes
        C(9, -2, 17, 15, ink), C(9, -2, 13, 11, 0x735195),
        C(8, 2, 7, 3, 0x9B73C2), C(11, -5, 5, 3, warm), C(6, -5, 4, 2, blush),
        C(6, 0, 6, 7, light), C(7, 0, 4, 5, ink), C(8, 1, 2, 2, light),
        C(12, -1, 6, 6, light), C(12, -1, 4, 4, ink), C(13, 0, 2, 2, light),
    },
    swan = portrait { -- Graceful ivory swan with sculpted wing plumes, S-neck, orange bill and crisp 5x5 eye (28L).
        -- Seamless warm-white sticker rim
        C(-13, -4, 12, 13, rim, 34), C(-3, -9, 32, 20, rim),
        C(8, 2, 11, 21, rim, -14), C(10, 10, 10, 14, rim, 16),
        C(11, 13, 17, 14, rim), C(17, 11, 10, 7, rim, -8),
        -- Upturned wing tail & plump ivory body with champagne shadow
        C(-13, -4, 9, 10, ink, 34), C(-13, -4, 5, 7, 0xFFF1DA, 34),
        C(-3, -9, 28, 17, ink), C(-3, -9, 24, 13, 0xFFF1DA),
        C(-3, -13, 20, 6, 0xE5CFA8), C(-7, -6, 16, 9, 0xEBD8B5, 14),
        C(-8, -5, 13, 6, 0xFFF1DA, 14), C(-9, -4, 8, 3, light, 14),
        -- Graceful S-curved neck
        C(8, 2, 8, 18, ink, -14), C(8, 2, 5, 15, 0xFFF1DA, -14),
        C(10, 10, 7, 11, ink, 16), C(10, 10, 4, 8, 0xFFF1DA, 16),
        -- Serene fuller swan head, plump orange bill, dark lore, blush & bright 5x5 eye
        C(11, 13, 14, 11, ink), C(11, 13, 10, 8, 0xFFF1DA), C(10, 16, 5, 2, light),
        C(17, 11, 8, 5, ink, -8), C(17, 11, 6, 3, 0xEC8B45, -8),
        C(16, 12, 3, 2, warm), C(15, 12, 2, 2, ink),
        C(12, 11, 3, 2, blush),
        C(10, 13, 5, 5, ink), C(11, 14, 2, 2, light),
    },
    worm = portrait { -- Cheerful S-curved coral earthworm with rosy segment bands and happy face (33L).
        -- Seamless warm-white sticker rim
        C(-14, -6, 13, 13, rim, 28), C(-7, -10, 16, 15, rim), C(2, -8, 16, 15, rim),
        C(9, -1, 15, 19, rim, -10), C(10, 7, 18, 16, rim),
        -- Undulating coral body outline
        C(-14, -6, 10, 10, ink, 28), C(-7, -10, 13, 12, ink), C(2, -8, 13, 12, ink),
        C(9, -1, 12, 16, ink, -10), C(10, 7, 15, 13, ink),
        -- Coral fills, berry bands (strictly inside outline) & sunny highlights
        C(-14, -6, 7, 7, 0xEE8B78, 28), C(-15, -5, 4, 3, 0xFFB8A8, 28),
        C(-7, -10, 10, 9, 0xEE8B78), C(-7, -12, 8, 4, 0xCC685A),
        C(-2, -9, 5, 9, 0xBC4A63, -12),
        C(2, -8, 10, 9, 0xEE8B78), C(2, -6, 6, 4, 0xFFB8A8),
        C(9, -1, 9, 13, 0xEE8B78, -10), C(9, -2, 8, 4, 0xBC4A63, -8),
        -- Plump smiling worm head, blush, smile & bright eye
        C(10, 7, 12, 10, 0xEE8B78), C(8, 10, 7, 3, 0xFFB8A8, 10),
        C(13, 4, 5, 3, warm), C(10, 4, 4, 2, blush),
        R(14, 4, 3, 1, ink, 22),
        C(12, 8, 5, 6, ink), C(13, 9, 2, 2, light),
    },

    -- T3
    badger = portrait { -- Fierce-cute striped badger with cream face, charcoal mask & warm-white sclera 3/4 dual eyes (35L).
        -- Seamless warm-white sticker rim
        C(-6, -4, 32, 22, rim), C(-5, -13, 24, 10, rim),
        C(6, 8, 17, 10, rim),
        C(9, 1, 23, 19, rim), C(15, -2, 14, 11, rim, -10),
        -- Stubby tail & sturdy charcoal paws
        C(-17, -5, 8, 6, ink, 28), C(-17, -5, 4, 3, 0x65758C, 28),
        C(-12, -13, 7, 6, ink), C(-12, -13, 4, 3, 0x3E495C),
        C(2, -13, 7, 6, ink), C(2, -13, 4, 3, 0x3E495C),
        -- Stocky slate-grey body with cream-silver back mantle & dark belly
        C(-6, -4, 26, 18, ink), C(-6, -4, 22, 14, 0x65758C),
        C(-6, -8, 18, 6, 0x3E495C), C(-8, 0, 14, 6, 0x9BB0C9, 12), C(-9, 1, 8, 3, 0xFFF0D4, 14),
        -- Snug round ears with cream tips
        C(2, 8, 7, 6, ink, 20), C(2, 8, 4, 3, 0xFFF0D4, 20),
        C(11, 8, 6, 6, ink, -16), C(11, 8, 3, 3, 0xFFF0D4, -16),
        -- Bold cream head, tapered snout & iconic charcoal face mask with warm-white sclera dual eyes
        C(9, 1, 19, 16, ink), C(9, 1, 15, 12, 0xFFF0D4),
        C(15, -2, 11, 8, ink, -10), C(14, -2, 8, 5, 0xFFF0D4, -10),
        C(9, 3, 15, 7, 0x3E495C, -6), C(9, -3, 10, 3, 0x65758C, -8),
        C(14, -3, 5, 3, warm), C(19, -2, 4, 4, ink),
        C(5, -3, 4, 2, blush),
        C(5, 3, 6, 6, light), C(6, 3, 4, 4, ink), C(7, 4, 2, 2, light),
        C(12, 3, 5, 6, light), C(13, 3, 4, 4, ink), C(14, 4, 2, 2, light),
    },
    camel = portrait { -- Gate 2 golden R2: seamless sticker rim on ears/tail/feet, fuller expressive head (35L).
        -- Warm-white sticker rim (#FFFDF5) wrapping every protrusion seamlessly
        C(-5, -4, 30, 19, rim), C(-6, 5, 24, 21, rim),
        C(9, 2, 11, 20, rim, -18), C(11, 13, 21, 16, rim, -6),
        C(-17, -3, 10, 8, rim, 35), C(-11, -14, 10, 14, rim, 6), C(4, -14, 10, 14, rim, -6),
        -- Tail and tapered angled legs with soft padded feet (100% inside sticker rim)
        C(-17, -3, 6, 5, ink, 35), C(-17, -3, 3, 3, 0xA26937, 35),
        C(-11, -12, 6, 13, ink, 6), C(-11, -12, 3, 10, 0xC78B51, 6), C(-12, -17, 7, 4, ink),
        C(4, -12, 6, 13, ink, -6), C(4, -12, 3, 10, 0xC78B51, -6), C(5, -17, 7, 4, ink),
        -- Plump body and fluffy twin humps with warm 3-value shading
        C(-11, 5, 10, 14, ink, 10), C(-1, 6, 11, 16, ink, -6), C(-5, -4, 26, 16, ink),
        C(-11, 5, 7, 11, 0xC78B51, 10), C(-1, 6, 8, 13, 0xC78B51, -6), C(-5, -4, 22, 13, 0xC78B51),
        C(-5, -7, 18, 7, 0xF9C57F), C(-11, 8, 5, 6, 0xF9C57F, 12), C(-1, 10, 6, 7, 0xF9C57F, -6),
        -- Graceful tilted neck, cute ear, fuller head, muzzle, blush and glossy eye
        C(9, 2, 8, 18, ink, -18), C(9, 2, 5, 15, 0xC78B51, -18), C(10, 1, 3, 10, 0xF9C57F, -18),
        C(7, 17, 6, 5, ink, 25), C(7, 17, 3, 2, 0xF9C57F, 25),
        C(12, 12, 16, 11, ink, -6), C(12, 12, 13, 8, 0xC78B51, -6),
        C(16, 10, 7, 6, warm, -6), C(13, 9, 4, 3, blush),
        C(11, 13, 5, 5, ink), C(12, 14, 2, 2, light),
    },
    dodo = portrait { -- Chubby slate-blue dodo with curly tail puff and heavy hooked ochre bill (35L).
        -- Seamless warm-white sticker rim
        C(-16, 2, 10, 12, rim, 42), C(-13, 7, 10, 12, rim, 18), C(-9, 9, 10, 11, rim, -4),
        C(-4, -5, 29, 24, rim), C(-7, -15, 11, 7, rim), C(4, -15, 11, 7, rim),
        C(7, 6, 21, 20, rim), C(15, 5, 12, 10, rim, -10), C(17, 1, 10, 11, rim, -12),
        -- Curly cream tail plume & sturdy ochre feet
        C(-16, 2, 7, 9, ink, 42), C(-13, 7, 7, 9, ink, 18), C(-9, 9, 7, 8, ink, -4),
        C(-14, 3, 5, 7, warm, 35), C(-11, 7, 6, 6, warm, 10),
        C(-7, -15, 8, 4, ink), C(-7, -15, 5, 2, 0xE6C36A),
        C(4, -15, 8, 4, ink), C(4, -15, 5, 2, 0xE6C36A),
        -- Plump pear-shaped slate-blue body & tucked wing
        C(-4, -5, 25, 20, ink), C(-4, -5, 21, 16, 0x739CBD),
        C(-4, -9, 17, 7, 0x4E7294), C(-7, -3, 13, 9, 0x9BC0DB, 14), C(-8, -2, 8, 4, warm, 14),
        -- Round head, iconic heavy hooked bill, blush & goofy bright eye
        C(7, 6, 17, 16, ink), C(7, 6, 13, 12, 0x739CBD), C(5, 10, 7, 4, 0xA6C6DF, 14),
        C(15, 5, 9, 7, ink, -10), C(17, 1, 7, 8, ink, -14),
        C(15, 5, 6, 4, 0xE6C36A, -10), C(17, 1, 4, 5, 0xE6C36A, -14), C(15, 6, 4, 2, warm, -10),
        C(9, 3, 4, 2, blush),
        C(9, 8, 5, 6, ink), C(10, 9, 2, 2, light),
    },
    dog = portrait { -- Loyal golden puppy with floppy cocoa ear, rounded cream muzzle, wagging tail & 3/4 dual eyes (35L).
        -- Seamless warm-white sticker rim
        C(-16, 3, 10, 15, rim, 24), C(-5, -5, 27, 19, rim),
        C(-5, -13, 22, 12, rim),
        C(9, 4, 26, 23, rim), C(-2, 4, 11, 18, rim, 14),
        C(11, 15, 9, 9, rim, -22),
        -- Wagging upright tail & sturdy paws with framed cream socks
        C(-16, 3, 7, 12, ink, 24), C(-16, 3, 4, 9, 0xC98250, 24),
        C(-11, -13, 7, 11, ink, 6), C(-11, -12, 3, 7, 0xC98250, 6), C(-11, -15, 4, 3, 0xFFF0CD),
        C(2, -13, 7, 11, ink, -6), C(2, -12, 3, 7, 0xC98250, -6), C(2, -15, 4, 3, 0xFFF0CD),
        -- Plump golden body & soft cream chest
        C(-5, -5, 23, 15, ink), C(-5, -5, 19, 11, 0xC98250),
        C(-6, -8, 15, 5, 0x9E5E35), C(1, -6, 11, 8, 0xFFF0CD), C(-8, -2, 9, 4, 0xE6A775, 12),
        -- Far ear peek & big huggable head
        C(11, 14, 6, 7, ink, -22), C(11, 14, 3, 4, 0x8A4B35, -22),
        C(8, 5, 20, 18, ink), C(8, 5, 16, 14, 0xC98250), C(7, 10, 8, 4, 0xE6A775, 10),
        -- Soft floppy cocoa ear
        C(-2, 4, 8, 15, ink, 14), C(-2, 4, 5, 12, 0x8A4B35, 14),
        -- Rounded cream muzzle, shiny dark nose, sweet tongue/blush & 3/4 warm puppy dual eyes
        C(14, 0, 11, 8, ink), C(14, 0, 8, 6, 0xFFF0CD), C(14, 1, 5, 3, warm),
        C(18, 2, 4, 3, ink), C(14, -3, 4, 3, blush),
        C(7, 7, 4, 5, ink), C(8, 8, 2, 2, light),
        C(13, 7, 4, 5, ink), C(14, 8, 2, 2, light),
    },
    dolphin = portrait { -- Joyful leaping ocean dolphin with sweeping flukes, dorsal fin and smile (33L).
        -- Seamless warm-white sticker rim
        C(-16, -2, 12, 9, rim, 48), C(-14, -10, 11, 9, rim, -22), C(-11, -5, 13, 11, rim, 34),
        T(-3, 11, 12, 13, rim, 24), C(1, -8, 11, 8, rim, 28),
        C(-1, 0, 29, 18, rim, 12), C(7, 3, 21, 19, rim), C(15, 1, 14, 9, rim, -8),
        -- Twin curved tail flukes & dorsal fin
        C(-16, -2, 9, 6, ink, 48), C(-16, -2, 5, 3, 0x529DCA, 48),
        C(-14, -10, 8, 6, ink, -22), C(-14, -10, 5, 3, 0x529DCA, -22),
        C(-11, -5, 10, 8, ink, 34), C(-11, -5, 7, 5, 0x529DCA, 34),
        T(-3, 11, 9, 10, ink, 24), T(-3, 10, 5, 6, 0x529DCA, 24),
        -- Sleek arched dolphin body, pale sky-cyan belly & pectoral flipper
        C(-1, 0, 25, 15, ink, 12), C(-1, 0, 21, 11, 0x529DCA, 12),
        C(7, 3, 18, 16, ink), C(7, 3, 14, 12, 0x529DCA),
        C(3, -3, 19, 7, 0xCAE9F4, 10), C(1, 5, 13, 4, 0x87C8EB, 14),
        C(1, -8, 8, 5, ink, 28), C(1, -8, 5, 3, 0x3473A1, 28),
        -- Sleek bottle-nose rostrum, smile, blush & sparkling eye
        C(15, 1, 11, 6, ink, -8), C(15, 1, 8, 4, 0x529DCA, -8), C(16, 0, 6, 2, warm, -8),
        R(15, 0, 4, 1, ink, 14), C(11, 0, 4, 2, blush),
        C(10, 4, 5, 6, ink), C(11, 5, 2, 2, light),
    },
    elephant = portrait { -- Beloved baby elephant with wide rosy ear, curled trunk and crisp ivory tusk (38L).
        -- Seamless warm-white sticker rim
        C(-18, -5, 8, 10, rim, 32), C(-6, -2, 29, 25, rim),
        C(-12, -13, 11, 12, rim), C(2, -13, 11, 12, rim),
        C(7, 4, 23, 22, rim), C(-2, 4, 18, 22, rim, 12),
        C(15, -1, 10, 15, rim, -18), C(17, -6, 10, 9, rim, 34),
        -- Tufted tail & plump pillar legs with cute cream toenails
        C(-18, -5, 5, 7, ink, 32), C(-18, -5, 2, 4, 0x647494, 32),
        C(-12, -13, 8, 10, ink), C(-12, -12, 5, 7, 0x8E9FBD), C(-11, -16, 4, 2, warm),
        C(2, -13, 8, 10, ink), C(2, -12, 5, 7, 0x8E9FBD), C(3, -16, 4, 2, warm),
        -- Plump round periwinkle-grey body
        C(-6, -2, 25, 21, ink), C(-6, -2, 21, 17, 0x8E9FBD),
        C(-6, -7, 17, 8, 0x677796), C(-8, 4, 12, 6, 0xB8C7E0, 14),
        -- Curled S-trunk & distinct ivory tusk
        C(15, -1, 7, 12, ink, -18), C(17, -6, 7, 6, ink, 34),
        C(15, -1, 4, 9, 0x8E9FBD, -18), C(17, -6, 4, 4, 0x8E9FBD, 34),
        T(12, -5, 5, 8, ink, -42), T(12, -5, 3, 5, warm, -42),
        -- Big sweet round head, blush & bright eye
        C(7, 4, 19, 18, ink), C(7, 4, 15, 14, 0x8E9FBD), C(6, 9, 9, 4, 0xB8C7E0, 10),
        -- Wide rosy-lined elephant ear
        C(-2, 4, 15, 19, ink, 12), C(-2, 4, 11, 15, 0x8E9FBD, 12), C(-2, 4, 8, 12, 0xF0A1B7, 12),
        C(11, 1, 4, 3, blush),
        C(11, 6, 5, 6, ink), C(12, 7, 2, 2, light),
    },
    giraffe = portrait { -- Chibi-tall golden giraffe with angled neck, organic spots and knobbed ossicones (35L).
        -- Seamless warm-white sticker rim
        C(-8, -8, 26, 16, rim),
        C(-12, -15, 8, 13, rim, 6), C(0, -15, 8, 13, rim, -6),
        C(4, 2, 11, 21, rim, -14), C(10, 11, 18, 13, rim, -12),
        C(1, 13, 9, 7, rim, 38), C(8, 16, 15, 11, rim),
        -- Tufted tail & slender hooved legs
        C(-17, -7, 5, 7, ink, 32), C(-17, -7, 2, 4, 0x985538, 32),
        C(-12, -15, 5, 11, ink, 6), C(-12, -14, 2, 8, 0xE7AE46, 6),
        C(0, -15, 5, 11, ink, -6), C(0, -14, 2, 8, 0xE7AE46, -6),
        -- Plump golden body & graceful angled neck with organic chestnut spots
        C(-7, -8, 19, 12, ink), C(-7, -8, 15, 8, 0xE7AE46), C(-7, -11, 12, 3, 0xC98D2E),
        C(-10, -7, 5, 4, 0x985538, 15), C(-4, -8, 4, 4, 0x985538, -12),
        C(4, 2, 8, 18, ink, -14), C(4, 2, 5, 15, 0xE7AE46, -14),
        C(3, -1, 4, 4, 0x985538), C(5, 5, 4, 3, 0x985538, -12),
        -- Leaf ear & twin knob-tipped ossicones (comfortably framed by white rim)
        C(1, 13, 6, 4, ink, 38), C(1, 13, 4, 2, 0xE7AE46, 38),
        C(5, 16, 4, 6, ink, 16), C(4, 18, 4, 4, 0x985538),
        C(11, 16, 4, 6, ink, -14), C(12, 18, 4, 4, 0x985538),
        -- Sweet oval golden head, creamy muzzle, blush & bright eye
        C(10, 11, 15, 10, ink, -12), C(10, 11, 11, 7, 0xE7AE46, -12),
        C(14, 9, 7, 5, warm, -12), C(17, 9, 2, 2, 0x985538),
        C(11, 8, 4, 2, blush),
        C(10, 12, 5, 5, ink), C(11, 13, 2, 2, light),
    },
    ox = portrait { -- Warm honey-tan ox with wide sweeping ivory bull horns, gold nose ring & 3/4 dual eyes (35L).
        -- Seamless warm-white sticker rim
        C(-6, -3, 32, 22, rim), C(-5, -13, 22, 11, rim),
        C(9, 0, 24, 24, rim), C(7, 6, 28, 10, rim),
        T(1, 12, 9, 13, rim, 38), T(14, 12, 9, 13, rim, -38),
        -- Swishing tail & sturdy hooved legs
        C(-17, -4, 6, 7, ink, 30), C(-17, -4, 3, 4, 0x995B22, 30),
        C(-11, -13, 7, 9, ink), C(-11, -12, 4, 6, 0xD68B42),
        C(2, -13, 7, 9, ink), C(2, -12, 4, 6, 0xD68B42),
        -- Muscular warm honey-tan body (distinct from dark espresso bison)
        C(-4, -3, 24, 18, ink), C(-4, -3, 20, 14, 0xD68B42),
        C(-4, -7, 17, 6, 0xA36124), C(-6, 2, 12, 6, 0xF2B26B, 12),
        -- Wide sweeping pointed ivory bull horns & angled ears
        T(1, 12, 7, 10, ink, 38), T(2, 11, 4, 7, 0xFFF3C8, 38),
        T(14, 12, 7, 10, ink, -38), T(13, 11, 4, 7, 0xFFF3C8, -38),
        C(-2, 6, 7, 5, ink, 32), C(16, 6, 6, 4, ink, -32),
        -- Broad friendly ox head, wide ivory muzzle, gold nose ring, blush & 3/4 sparkling dual eyes
        C(9, 2, 19, 17, ink), C(9, 2, 15, 13, 0xD68B42), C(8, 7, 8, 4, 0xF2B26B),
        C(12, -5, 14, 10, ink), C(12, -5, 11, 7, warm),
        C(9, -5, 2, 3, 0xA36124, 15), C(15, -5, 2, 3, 0xA36124, -15),
        Ring(12, -8, 6, 6, 0xF5C23B),
        C(4, 0, 4, 2, blush),
        C(5, 4, 4, 5, ink), C(6, 5, 2, 2, light),
        C(12, 4, 4, 5, ink), C(13, 5, 2, 2, light),
    },
    rabbit = portrait { -- Fluffy pastel-lilac bunny with tall rosy ears, cotton puff tail & 3/4 dual eyes (32L).
        -- Seamless warm-white sticker rim
        C(-16, -7, 12, 12, rim), C(-4, -6, 26, 22, rim), C(3, -14, 12, 8, rim),
        C(8, 2, 24, 21, rim), C(2, 13, 10, 18, rim, 16), C(11, 13, 10, 18, rim, -12),
        -- Fluffy cotton tail & tucked paws
        C(-16, -7, 9, 9, ink), C(-16, -7, 6, 6, warm), C(-17, -6, 3, 3, light),
        C(3, -14, 9, 5, ink), C(3, -14, 6, 3, 0xDEC5E7),
        -- Plump sitting lilac body & tucked haunch
        C(-4, -6, 22, 18, ink), C(-4, -6, 18, 14, 0xDEC5E7),
        C(-4, -10, 15, 6, 0xB599C4), C(-6, -8, 10, 9, 0xF2E3F7, 14),
        C(1, -8, 10, 8, warm),
        -- Tall slightly splayed ears with sweet pink inner ear
        C(2, 13, 7, 15, ink, 16), C(2, 13, 4, 12, 0xDEC5E7, 16), C(2, 13, 2, 9, 0xF397B4, 16),
        C(11, 13, 7, 15, ink, -12), C(11, 13, 4, 12, 0xDEC5E7, -12), C(11, 13, 2, 9, 0xF397B4, -12),
        -- Chubby round bunny head, warm muzzle, tiny pink nose, blush & 3/4 sparkling dual eyes
        C(8, 2, 20, 17, ink), C(8, 2, 16, 13, 0xDEC5E7), C(6, 7, 8, 4, 0xF2E3F7, 12),
        C(13, -2, 8, 6, warm), T(14, -1, 4, 3, 0xF397B4, 180),
        C(5, -1, 4, 2, blush),
        C(6, 3, 4, 5, ink), C(7, 4, 2, 2, light),
        C(13, 3, 4, 5, ink), C(14, 4, 2, 2, light),
    },
    sheep = portrait { -- Fluffy cloud-wool sheep with scalloped puffs, slate face, floppy ear & 3/4 dual eyes (35L).
        -- Seamless warm-white sticker rim
        C(-9, -14, 9, 10, rim), C(2, -14, 9, 10, rim),
        C(-12, 0, 16, 18, rim), C(-6, 7, 17, 16, rim), C(3, 6, 16, 16, rim),
        C(-5, -4, 27, 20, rim), C(11, -1, 21, 18, rim), C(10, 8, 14, 11, rim),
        -- Stubby slate-grey legs
        C(-9, -14, 6, 8, ink), C(-9, -14, 3, 5, 0x8991AB),
        C(2, -14, 6, 8, ink), C(2, -14, 3, 5, 0x8991AB),
        -- Bouncy cloud-wool scalloped body outline & warm cream fills
        C(-12, 0, 13, 15, ink), C(-6, 7, 14, 13, ink), C(3, 6, 13, 13, ink), C(-5, -4, 23, 17, ink),
        C(-12, 0, 10, 12, 0xFFF1D6), C(-6, 7, 11, 10, 0xFFF1D6), C(3, 6, 10, 10, 0xFFF1D6),
        C(-5, -4, 19, 14, 0xFFF1D6), C(-5, -8, 16, 6, 0xE3CFAF), C(-8, 4, 9, 5, light, 15),
        -- Adorable slate-grey face, wool pompadour tuft, droopy ear & 3/4 sparkling dual eyes
        C(11, -1, 17, 15, ink), C(11, -1, 13, 11, 0x8991AB), C(11, -4, 11, 5, 0x676F87),
        C(10, 7, 11, 8, ink), C(10, 7, 8, 5, 0xFFF1D6),
        C(2, 0, 7, 10, ink, 24), C(2, 0, 4, 7, 0x8991AB, 24),
        C(14, -4, 6, 4, warm), C(7, -4, 4, 2, blush),
        C(9, 0, 4, 5, ink), C(10, 1, 2, 2, light),
        C(15, 0, 4, 5, ink), C(16, 1, 2, 2, light),
    },

    -- Summons
    bee = portrait { -- Chubby striped honeybee with glossy wings, stinger and happy smile (30L).
        -- Seamless warm-white sticker rim
        T(-16, -6, 8, 9, rim, 96), C(-7, 9, 13, 16, rim, 24), C(2, 10, 13, 16, rim, -12),
        C(-3, -4, 26, 20, rim, -6), C(9, -1, 19, 17, rim), C(13, 11, 9, 12, rim, -20),
        -- Pointed stinger, glossy pale wings & cute curly antenna
        T(-16, -6, 5, 7, ink, 96),
        C(-7, 9, 10, 13, ink, 24), C(-7, 9, 6, 10, warm, 24), C(-8, 11, 3, 5, light, 24),
        C(2, 10, 10, 13, ink, -12), C(2, 10, 6, 10, warm, -12), C(1, 12, 3, 5, light, -12),
        C(12, 10, 3, 8, ink, -20), C(14, 13, 4, 4, ink),
        -- Plump golden bumblebee body with crisp cocoa stripes (strictly inside outline)
        C(-3, -4, 22, 17, ink, -6), C(-3, -4, 18, 13, 0xF8C44A, -6),
        C(-3, -7, 15, 5, 0xD69A2B, -6),
        C(-8, -4, 4, 11, 0x764724, -6), C(-2, -4, 4, 12, 0x764724, -6),
        C(-5, 0, 8, 3, 0xFFE38C, -6),
        -- Cheerful bee head, blush, smile & big bright eye
        C(9, -1, 15, 14, ink), C(9, -1, 11, 10, 0xF8C44A),
        C(8, 2, 6, 3, 0xFFE38C), C(12, -4, 5, 3, warm),
        C(9, -4, 4, 2, blush), R(13, -4, 3, 1, ink, 20),
        C(11, 0, 5, 6, ink), C(12, 1, 2, 2, light),
    },
    bus = portrait { -- Storybook honey-yellow school bus with rounded canopy, sky windows and spinning tires (33L).
        -- Seamless warm-white sticker rim
        C(-10, -12, 14, 14, rim), C(10, -12, 14, 14, rim),
        C(-3, 5, 33, 21, rim), C(0, -3, 41, 18, rim), C(13, -3, 17, 15, rim),
        -- Rounded vintage bus body & arched roof canopy
        C(-3, 5, 29, 17, ink), C(0, -3, 37, 15, ink), C(13, -3, 14, 12, ink),
        C(-3, 5, 25, 13, 0xEDAD50), C(0, -3, 33, 11, 0xEDAD50), C(13, -3, 10, 8, 0xEDAD50),
        C(-3, 10, 20, 4, 0xFFD480), C(0, -6, 30, 4, 0xC77F2C),
        -- Terracotta side stripe & glowing headlight
        R(-1, -4, 26, 2, 0xA65C26),
        C(17, -3, 5, 5, ink), C(17, -3, 3, 3, warm), C(18, -2, 1, 1, light),
        -- Glossy sky-blue passenger windows & front windshield with specular shine
        R(-10, 4, 8, 7, ink), R(-10, 4, 6, 5, 0x81C5D4), R(-11, 5, 2, 2, light),
        R(-1, 4, 8, 7, ink), R(-1, 4, 6, 5, 0x81C5D4), R(-2, 5, 2, 2, light),
        R(9, 4, 9, 7, ink), R(9, 4, 7, 5, 0x81C5D4), R(8, 5, 3, 2, light),
        -- Two chunky tires with sky-blue hubcaps & warm center bolts
        C(-10, -12, 11, 11, ink), C(-10, -12, 6, 6, 0x81C5D4), C(-10, -12, 2, 2, warm),
        C(10, -12, 11, 11, ink), C(10, -12, 6, 6, 0x81C5D4), C(10, -12, 2, 2, warm),
    },
    chick = portrait { -- Roly-poly golden baby chick with crown tuft, fluttering wing and tangerine beak (30L).
        -- Seamless warm-white sticker rim
        C(-5, -14, 10, 8, rim), C(5, -14, 10, 8, rim),
        C(-2, -4, 24, 21, rim), C(-9, -4, 11, 9, rim, 22),
        C(4, 5, 23, 21, rim), C(3, 16, 8, 9, rim, 16), C(7, 15, 7, 8, rim, -20),
        T(16, 3, 9, 9, rim, -92),
        -- Stubby tangerine feet
        C(-5, -14, 7, 5, ink), C(-5, -14, 4, 3, 0xD77A39),
        C(5, -14, 7, 5, ink), C(5, -14, 4, 3, 0xD77A39),
        -- Fluffy round golden body & tucked cozy side wing
        C(-2, -4, 20, 17, ink), C(-2, -4, 16, 13, 0xF7CE59),
        C(-2, -8, 13, 5, 0xD49F32),
        C(-8, -4, 9, 6, ink, 22), C(-8, -4, 6, 4, 0xF7CE59, 22), C(-8, -3, 4, 2, warm, 22),
        -- Two-feather crown tuft & big round baby head
        C(3, 15, 5, 7, ink, 16), C(3, 15, 2, 4, 0xD77A39, 16),
        C(7, 15, 4, 6, ink, -20),
        C(4, 5, 19, 17, ink), C(4, 5, 15, 13, 0xF7CE59), C(2, 9, 8, 4, 0xFFF2A6, 12),
        -- Cute tangerine beak, pink blush & giant sparkling baby eye
        T(16, 3, 6, 7, ink, -92), T(15, 3, 4, 5, 0xD77A39, -92),
        C(9, 2, 4, 3, blush),
        C(9, 6, 5, 6, ink), C(10, 7, 2, 2, light),
    },
    dirty_rat = portrait { -- Scruffy-cute street rat with connected bent tan tail, ragged tuft, snug ears & 3/4 dual eyes (35L).
        -- Seamless warm-white sticker rim
        C(-15, -1, 9, 15, rim, 20), C(-13, 6, 12, 7, rim, -38),
        C(-4, -5, 28, 21, rim), T(-8, 4, 10, 10, rim, 24),
        C(-2, -14, 21, 7, rim), C(6, 7, 19, 13, rim),
        C(10, -2, 24, 19, rim),
        -- Connected bent sandy-tan tail & scrappy paws
        C(-15, -1, 5, 12, ink, 20), C(-13, 6, 9, 4, ink, -38),
        C(-15, -1, 3, 9, 0xD6AF77, 20), C(-13, 6, 6, 2, 0xD6AF77, -38),
        C(-8, -14, 7, 4, ink), C(3, -14, 7, 4, ink),
        -- Hunched taupe body, scruffy back tuft & dusty-tan belly
        T(-8, 4, 7, 7, ink, 24), T(-8, 3, 4, 4, 0x786C63, 24),
        C(-4, -5, 24, 17, ink), C(-4, -5, 20, 13, 0x786C63),
        C(-4, -9, 15, 5, 0x544A43), C(-6, -8, 10, 4, 0xD6AF77), C(-7, -1, 9, 4, 0x9E9086, 14),
        -- Asymmetrical snug scruffy ears attached to head
        C(2, 6, 8, 10, ink, 22), C(2, 6, 5, 7, 0xD6AF77, 22),
        C(10, 7, 7, 8, ink, -16), C(10, 7, 4, 5, 0xD6AF77, -16),
        -- Cheeky tapered snout, whiskers, blush & 3/4 sparkling dual eyes
        C(8, -1, 18, 15, ink), C(8, -1, 14, 11, 0x786C63),
        C(15, -5, 10, 7, ink, -10), C(14, -5, 8, 5, warm, -10),
        C(19, -4, 4, 4, ink), C(5, -4, 4, 2, blush),
        R(15, -6, 4, 1, ink, 12),
        C(6, 1, 4, 5, ink), C(7, 2, 2, 2, light),
        C(12, 1, 4, 5, ink), C(13, 2, 2, 2, light),
    },
    ram = portrait { -- Sturdy heroic ram with silver cloud wool, clear side eye & decoupled coiled chestnut horn (34L).
        -- Seamless warm-white sticker rim
        C(-9, -14, 9, 11, rim), C(2, -14, 9, 11, rim),
        C(-11, 0, 16, 18, rim), C(-5, 6, 17, 16, rim), C(-5, -4, 26, 20, rim),
        C(10, -2, 21, 18, rim), C(16, -4, 12, 10, rim), C(3, 8, 17, 17, rim),
        -- Sturdy dark-hooved legs
        C(-9, -14, 6, 9, ink), C(-9, -13, 3, 6, 0x949FB5),
        C(2, -14, 6, 9, ink), C(2, -13, 3, 6, 0x949FB5),
        -- Fluffy silver-cream cloud wool body
        C(-11, 0, 13, 15, ink), C(-5, 6, 14, 13, ink), C(-5, -4, 22, 17, ink),
        C(-11, 0, 10, 12, 0xC6D0DE), C(-5, 6, 11, 10, 0xC6D0DE), C(-5, -4, 18, 13, 0xC6D0DE),
        C(-5, -8, 15, 5, 0x949FB5), C(-8, 4, 9, 5, 0xE6ECF5, 14),
        -- Proud ram head, warm muzzle, blush & bold unobstructed bright eye
        C(10, -2, 17, 15, ink), C(10, -2, 13, 11, 0xC6D0DE),
        C(16, -4, 9, 7, ink), C(15, -4, 7, 5, warm), C(19, -3, 3, 2, ink),
        C(12, -5, 4, 2, blush),
        C(14, 0, 5, 6, ink), C(15, 1, 2, 2, light),
        -- Iconic coiled golden-chestnut ram horn cleanly decoupled behind the eye
        C(3, 8, 14, 14, ink), C(3, 8, 10, 10, 0xA3704F),
        C(1, 10, 5, 3, 0xD19D73, 24),
        C(3, 8, 7, 7, ink), C(3, 8, 4, 4, 0xA3704F), C(3, 8, 2, 2, warm),
    },
    zombie_cricket = portrait { -- Hunched undead grey-teal zombie cricket with twin-leaf grave sprout, bandage wrap & expressive eerie eye (35L).
        -- Seamless warm-white sticker rim
        C(-6, -4, 24, 17, rim, 12), C(-11, 3, 9, 16, rim, 42), C(-15, -5, 8, 16, rim, -14),
        C(-13, -13, 10, 7, rim), C(1, -12, 8, 10, rim, 18), C(12, -10, 11, 7, rim, -32),
        C(11, 0, 22, 19, rim), C(8, 13, 21, 13, rim),
        -- Prominent connected twin-leaf grave sprout & broken drooping antenna
        C(8, 10, 3, 9, ink, 4),
        C(4, 14, 8, 5, ink, 34), C(4, 14, 5, 3, 0x70964C, 34),
        C(12, 14, 8, 5, ink, -34), C(12, 14, 5, 3, 0x70964C, -34),
        C(16, 4, 5, 3, ink, -22), C(18, 1, 3, 5, ink, 14),
        -- Chunky hunched hind leg & shambling outstretched front leg
        C(-11, 3, 6, 13, ink, 42), C(-11, 3, 3, 9, 0x768A8B, 42),
        C(-15, -5, 4, 13, ink, -14), C(-13, -13, 7, 4, ink),
        C(1, -12, 4, 8, ink, 18), C(12, -10, 8, 4, ink, -32),
        -- Hunched undead grey-teal body with tattered bone wing (no cute blush)
        C(-6, -4, 20, 14, ink, 12), C(-6, -4, 16, 10, 0x768A8B, 12),
        C(-6, -7, 14, 5, 0x4A5A63, 12), C(-5, -1, 13, 5, 0xE2CB86, 14),
        R(-8, -2, 2, 5, 0x4A5A63, 12),
        -- Drooping bandaged head (bandage strictly inside ink), cheek X-scar, expressive eerie eye & crooked grimace
        C(10, -1, 15, 14, ink, -10), C(10, -1, 11, 10, 0x768A8B, -10),
        R(10, 3, 8, 2, warm, -16),
        R(7, -2, 3, 1, ink, 42), R(7, -2, 3, 1, ink, -42),
        C(12, -1, 7, 7, 0xE2CB86), C(12, -1, 4, 4, ink), C(13, 0, 2, 2, light),
        R(12, -5, 5, 2, ink, -10),
    },
    zombie_fly = portrait { -- Spooky-cute mossy zombie fly with connected sprout leaf, uneven wings and dual eyes (33L).
        -- Seamless warm-white sticker rim
        C(-10, 7, 13, 18, rim, 30), C(-1, 9, 13, 16, rim, -6),
        C(-6, -5, 24, 19, rim), C(-6, -12, 8, 9, rim, 14), C(3, -12, 8, 9, rim, -14),
        C(9, -1, 21, 19, rim), C(10, 8, 6, 10, rim, -16), C(13, 12, 11, 9, rim, -32),
        -- Uneven chartreuse buzzing wings & attached legs
        C(-10, 7, 10, 15, ink, 30), C(-10, 7, 6, 11, 0xCFDC96, 30), C(-11, 9, 3, 5, light, 30),
        C(-1, 9, 10, 13, ink, -6), C(-1, 9, 6, 9, 0xCFDC96, -6),
        C(-6, -12, 4, 7, ink, 14), C(3, -12, 4, 7, ink, -14),
        -- Plump mossy-sage abdomen
        C(-6, -5, 20, 16, ink), C(-6, -5, 16, 12, 0x6E8D60),
        C(-6, -9, 13, 5, 0x49613E), C(-9, -1, 9, 5, 0x96B884, 16),
        -- Connected sprouting stem + leaf on crown
        C(10, 8, 3, 8, ink, -16),
        C(13, 12, 8, 6, ink, -32), C(13, 12, 5, 4, 0xCFDC96, -32),
        -- Round mossy head, warm grin, blush & adorable dual bug eyes
        C(9, -1, 17, 15, ink), C(9, -1, 13, 11, 0x6E8D60),
        C(11, -5, 6, 3, warm), C(9, -5, 4, 2, blush), R(12, -5, 4, 1, ink, 12),
        C(6, 2, 5, 6, ink), C(7, 3, 2, 2, light),
        C(13, 2, 6, 7, ink), C(14, 3, 2, 2, light),
    },
}
