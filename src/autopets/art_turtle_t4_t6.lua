-- Turtle Pack portraits, painted back to front on a centered 44px canvas (Y up).
local palette = require("autopets.art_palette")
local E, R, C, T, portrait = palette.E, palette.R, palette.C, palette.T, palette.portrait
local ink, glint, warm = palette.ink, palette.highlight, palette.warm
local rim, blush = palette.sticker_rim, palette.blush

return {
    -- Tier 4
    bison = portrait { -- Shaggy chestnut shoulder hump, sturdy curved cream horns, warm broad muzzle.
        -- Warm-white sticker rim (#FFFDF5)
        C(-7, -4, 24, 20, rim), C(-18, -3, 8, 9, rim, 20), C(0, 2, 28, 28, rim),
        C(10, -1, 22, 22, rim), C(13, -7, 15, 11, rim),
        C(4, 11, 9, 10, rim, 30), C(14, 11, 9, 10, rim, -28),
        C(-10, -14, 9, 10, rim), C(3, -14, 9, 10, rim),
        -- Tail and hooved sturdy legs
        C(-18, -3, 5, 6, ink, 20), C(-18, -3, 2, 3, 0x4E2B20, 20),
        C(-10, -14, 6, 8, ink), C(-10, -13, 3, 5, 0x8F5336),
        C(3, -14, 6, 8, ink), C(3, -13, 3, 5, 0x623626),
        -- Cinnamon hindquarters and shaggy dark-chestnut shoulder hump
        C(-7, -4, 20, 16, ink), C(-7, -4, 16, 12, 0x9C5D3B), C(-8, -7, 13, 5, 0x79442B),
        C(0, 2, 24, 24, ink), C(0, 2, 20, 20, 0x653827), C(0, -4, 17, 9, 0x4D291C), C(-2, 7, 14, 9, 0x864E37, 14),
        -- Sturdy curved cream horns (soft rounded crescent profile)
        C(4, 11, 6, 8, ink, 30), C(4, 11, 3, 5, warm, 30),
        C(14, 11, 6, 8, ink, -28), C(14, 11, 3, 5, warm, -28),
        -- Shaggy face, broad warm muzzle, nostrils, blush & bright eye
        C(10, -1, 18, 18, ink), C(10, -1, 14, 14, 0x5C3223), C(8, 3, 9, 6, 0x7C4733, 15),
        C(13, -7, 12, 8, ink), C(13, -7, 9, 5, 0xD79E6E),
        C(11, -6, 2, 2, 0x5C3223), C(16, -6, 2, 2, 0x5C3223),
        C(9, -4, 4, 2, blush), C(11, 1, 5, 6, ink), C(12, 2, 2, 2, glint),
    },
    blowfish = portrait { -- Puffed honey-gold orb with radiating triangular spikes & kissy lips.
        -- Warm-white sticker rim (#FFFDF5)
        C(-1, 0, 32, 32, rim), T(-17, 0, 10, 10, rim, -90), C(14, -2, 11, 10, rim),
        T(-11, 12, 8, 9, rim, 42), T(-1, 16, 8, 9, rim, 4), T(9, 13, 8, 9, rim, -38),
        T(-11, -12, 8, 9, rim, 138), T(-1, -16, 8, 9, rim, 176), T(9, -13, 8, 9, rim, -142),
        -- Tail fin and radiating triangular spines
        T(-16, 0, 7, 8, ink, -90), T(-16, 0, 4, 5, 0xD98B38, -90),
        T(-11, 12, 5, 6, ink, 42), T(-10, 11, 3, 4, 0xF7CF6B, 42),
        T(-1, 16, 5, 6, ink, 4), T(-1, 15, 3, 4, 0xF7CF6B, 4),
        T(9, 13, 5, 6, ink, -38), T(8, 12, 3, 4, 0xF7CF6B, -38),
        T(-11, -12, 5, 6, ink, 138), T(-10, -11, 3, 4, 0xD98B38, 138),
        T(-1, -16, 5, 6, ink, 176), T(-1, -15, 3, 4, 0xD98B38, 176),
        T(9, -13, 5, 6, ink, -142), T(8, -12, 3, 4, 0xD98B38, -142),
        -- Puffed golden body, cream belly, side fin, kissy lips & starry eye
        C(-1, 0, 28, 28, ink), C(-1, 0, 24, 24, 0xF0B244), C(-2, -4, 21, 16, 0xD48B32),
        C(-1, -6, 18, 11, 0xFFF2B2), C(-6, 7, 10, 5, 0xFCE088, 24), C(-7, 8, 4, 2, warm, 24),
        C(-8, 0, 8, 5, ink, 18), C(-8, 0, 5, 3, 0xF7CF6B, 18),
        C(14, -2, 8, 7, ink), C(14, -2, 5, 4, 0xE67E66), C(15, -2, 2, 2, ink),
        C(7, -1, 4, 3, blush), C(7, 4, 5, 6, ink), C(8, 5, 2, 2, glint),
    },
    deer = portrait { -- Gate 2 golden R2: tight die-cut antler rim, soulful bigger eye, refined ear.
        -- Tight warm-white sticker rim (#FFFDF5) hugging antlers, ears, tail and legs
        C(-6, -6, 26, 17, rim), C(-17, -2, 10, 9, rim, 25), C(5, 1, 11, 18, rim, -12),
        C(10, 6, 17, 15, rim, -5), C(1, 9, 11, 8, rim, 32),
        C(3, 15, 6, 13, rim, 22), C(0, 16, 6, 9, rim, 58),
        C(12, 15, 6, 13, rim, -18), C(16, 16, 6, 9, rim, -55),
        C(-12, -14, 8, 14, rim, 8), C(2, -14, 8, 14, rim, -8),
        -- Snowy tail and slender hooved legs (100% inside sticker rim)
        C(-17, -2, 7, 6, ink, 25), C(-17, -2, 4, 4, glint, 25),
        C(-12, -14, 5, 12, ink, 8), C(-12, -13, 2, 9, 0xC47649, 8),
        C(2, -14, 5, 12, ink, -8), C(2, -13, 2, 9, 0xC47649, -8),
        -- Dappled cinnamon body and graceful angled neck
        C(-6, -6, 23, 14, ink), C(-6, -6, 19, 10, 0xC47649), C(-6, -9, 15, 5, 0xFADEAC),
        C(-10, -4, 4, 3, 0xFADEAC, 15), C(-5, -3, 3, 3, 0xFADEAC), C(-1, -5, 3, 2, 0xFADEAC, -10),
        C(5, 1, 8, 16, ink, -12), C(5, 1, 5, 13, 0xC47649, -12),
        -- Forked antlers, leaf ear and expressive fawn face
        C(3, 15, 3, 10, ink, 22), C(0, 16, 3, 6, ink, 58),
        C(12, 15, 3, 11, ink, -18), C(16, 16, 3, 6, ink, -55),
        C(1, 9, 8, 5, ink, 32), C(1, 9, 5, 3, 0xFADEAC, 32),
        C(10, 6, 14, 12, ink, -6), C(10, 6, 11, 9, 0xC47649, -6),
        C(15, 4, 7, 5, warm, -8), C(18, 5, 3, 3, ink),
        C(12, 3, 4, 3, blush), C(10, 7, 5, 6, ink), C(11, 8, 2, 2, glint),
    },
    hippo = portrait { -- Chubby lilac hippo with wide rounded rosy snout, tiny tusks & round ears.
        -- Warm-white sticker rim (#FFFDF5)
        C(-6, -4, 28, 22, rim), C(-18, -3, 7, 6, rim, 25),
        C(-12, -13, 10, 10, rim), C(0, -13, 10, 10, rim),
        C(6, 3, 22, 20, rim), C(0, 13, 9, 9, rim), C(10, 13, 9, 9, rim), C(12, -5, 20, 16, rim),
        -- Tiny tail and chunky stubby legs
        C(-18, -3, 4, 3, ink, 25),
        C(-12, -13, 7, 8, ink), C(-12, -12, 4, 5, 0x8C73A8),
        C(0, -13, 7, 8, ink), C(0, -12, 4, 5, 0x9C83B8),
        -- Plump lilac body with cel shading
        C(-6, -4, 24, 18, ink), C(-6, -4, 20, 14, 0x9E84BA), C(-6, -8, 17, 6, 0x7A6196),
        C(-9, 1, 10, 5, 0xBC9FD6, 15),
        -- Paired round pink-lined ears
        C(0, 13, 6, 6, ink), C(0, 13, 4, 4, 0x9E84BA), C(0, 12, 2, 3, 0xF2A6C2),
        C(10, 13, 6, 6, ink), C(10, 13, 4, 4, 0x9E84BA), C(10, 12, 2, 3, 0xF2A6C2),
        -- Round head, wide rosy snout, nostrils, cute stubby teeth, blush & eye
        C(6, 3, 18, 16, ink), C(6, 3, 14, 12, 0x9E84BA), C(4, 7, 8, 4, 0xBC9FD6, 12),
        C(12, -5, 17, 13, ink), C(12, -5, 13, 9, 0xF0A6C2), C(12, -8, 11, 3, 0xD682A3),
        C(10, -3, 3, 2, 0x7A4B69, 12), C(16, -3, 3, 2, 0x7A4B69, -12),
        C(10, -8, 3, 3, warm), C(15, -8, 3, 3, warm),
        C(5, 1, 4, 2, blush), C(7, 5, 5, 6, ink), C(8, 6, 2, 2, glint),
    },
    parrot = portrait { -- Scarlet macaw with sweeping blue-gold tail, crest, tri-color wing & hooked beak.
        -- Warm-white sticker rim (#FFFDF5)
        C(-14, -9, 10, 22, rim, -22), C(-10, -12, 9, 18, rim, -16), C(0, -16, 12, 8, rim),
        C(-1, -4, 25, 24, rim, 12), C(6, 7, 21, 20, rim),
        C(-1, 15, 8, 12, rim, 28), C(4, 16, 7, 10, rim, 10),
        C(15, 4, 12, 11, rim, -12), T(17, 0, 8, 9, rim, 170),
        -- Angled macaw tail feathers and perched orange feet
        C(-14, -9, 7, 19, ink, -22), C(-14, -9, 4, 15, 0x2F9BC9, -22),
        C(-10, -12, 6, 15, ink, -16), C(-10, -12, 3, 11, 0xF2C249, -16),
        C(-2, -16, 5, 5, ink), C(3, -16, 5, 5, ink), C(1, -16, 7, 3, 0xF0A848),
        -- Scarlet and gold head crest plumes
        C(-1, 15, 5, 9, ink, 28), C(-1, 15, 3, 6, 0xF25C4B, 28),
        C(4, 16, 4, 7, ink, 10), C(4, 16, 2, 5, 0xF2C249, 10),
        -- Scarlet body and layered gold-turquoise wing
        C(-1, -4, 21, 20, ink, 12), C(-1, -4, 17, 16, 0xEB5747, 12), C(1, -8, 13, 8, 0xC43B33, 12),
        C(-6, -4, 13, 14, ink, -18), C(-6, -4, 10, 11, 0x2F9BC9, -18),
        C(-4, 0, 8, 6, 0xF2C249, -15), C(-8, -7, 6, 7, 0x216E94, -18),
        -- Head, cream cheek patch, curved golden hooked beak, blush & eye
        C(6, 7, 17, 16, ink), C(6, 7, 14, 13, 0xEB5747), C(3, 11, 8, 4, 0xFF836E, 18),
        C(9, 6, 11, 10, 0xFFF3D6),
        C(15, 4, 9, 8, ink, -12), T(16, 1, 6, 7, ink, 165),
        C(15, 4, 6, 5, 0xF5BE4F, -12), T(16, 2, 3, 4, 0xE09B32, 165),
        C(8, 3, 4, 2, blush), C(9, 8, 5, 6, ink), C(10, 9, 2, 2, glint),
    },
    penguin = portrait { -- Chubby emperor penguin with flapping flipper, golden neck glow & crisp beak.
        -- Warm-white sticker rim (#FFFDF5)
        C(-6, -16, 13, 8, rim), C(7, -16, 13, 8, rim), T(-13, -12, 8, 8, rim, 70),
        C(-13, -3, 11, 19, rim, -22), C(0, -4, 29, 28, rim),
        C(2, 9, 24, 22, rim), T(15, 6, 10, 11, rim, -90),
        -- Little tail and orange webbed feet
        T(-13, -12, 5, 5, ink, 70),
        C(-6, -16, 10, 5, ink), C(-6, -16, 7, 3, 0xF09B42),
        C(7, -16, 10, 5, ink), C(7, -16, 7, 3, 0xF09B42),
        -- Flapping dark-navy flipper
        C(-13, -3, 8, 16, ink, -22), C(-13, -3, 5, 13, 0x334766, -22), C(-13, 0, 3, 7, 0x526C91, -22),
        -- Plump tuxedo body with snowy cream belly
        C(0, -4, 25, 24, ink), C(0, -4, 21, 20, 0x334766), C(-3, -6, 16, 16, 0x25354E),
        C(3, -5, 16, 18, 0xFFF7E6), C(3, -10, 14, 7, 0xE6DAC3),
        -- Head, cream cheek mask, warm golden collar, beak, blush & eye
        C(2, 9, 20, 18, ink), C(2, 9, 16, 14, 0x334766), C(-1, 13, 9, 5, 0x567199, 15),
        C(6, 7, 12, 11, 0xFFF7E6), C(3, 3, 7, 3, 0xF4BA4E),
        T(14, 6, 7, 9, ink, -90), T(14, 6, 4, 6, 0xF29F3D, -90),
        C(6, 4, 4, 2, blush), C(7, 9, 5, 6, ink), C(8, 10, 2, 2, glint),
    },
    skunk = portrait { -- Fluffy indigo skunk with dramatic S-curled striped plume tail & pink nose.
        -- Warm-white sticker rim (#FFFDF5)
        C(-12, 1, 17, 22, rim, 15), C(-9, 12, 19, 15, rim, -12),
        C(-2, -7, 27, 19, rim), C(-9, -15, 9, 8, rim), C(5, -15, 9, 8, rim),
        C(10, -2, 21, 19, rim), C(16, -4, 11, 9, rim),
        C(4, 7, 9, 9, rim, 18), C(12, 7, 8, 8, rim, -18),
        -- Big curled fluffy plume tail with cream stripe
        C(-12, 1, 14, 19, ink, 15), C(-9, 12, 16, 12, ink, -12),
        C(-12, 1, 11, 16, 0x3A334D, 15), C(-9, 12, 13, 9, 0x3A334D, -12),
        C(-11, 5, 7, 14, 0xFFF5E0, 12), C(-8, 13, 9, 5, 0xFFF5E0, -12),
        -- Dainty paws
        C(-9, -15, 6, 5, ink), C(-9, -15, 3, 3, 0x52496B),
        C(5, -15, 6, 5, ink), C(5, -15, 3, 3, 0x52496B),
        -- Sleek dark body with arched cream back stripe
        C(-2, -7, 23, 15, ink), C(-2, -7, 19, 11, 0x3A334D), C(-2, -10, 16, 5, 0x292338),
        C(-3, -3, 16, 5, 0xFFF5E0, 6),
        -- Rounded pink-lined ears
        C(4, 7, 6, 6, ink, 18), C(4, 7, 3, 4, 0xE89BB5, 18),
        C(12, 7, 5, 5, ink, -18), C(12, 7, 3, 3, 0x5A5075, -18),
        -- Cute head, cream forehead blaze, rosy button nose, blush & eye
        C(10, -2, 17, 15, ink), C(10, -2, 14, 12, 0x3A334D), C(9, 2, 6, 4, 0xFFF5E0, 15),
        C(16, -4, 8, 6, ink), C(16, -4, 5, 4, 0x544B6E), C(18, -4, 3, 2, blush),
        C(10, -5, 4, 2, blush), C(11, 0, 5, 6, ink), C(12, 1, 2, 2, glint),
    },
    squirrel = portrait { -- Perky chestnut squirrel with giant curled bushy tail & tiny held acorn.
        -- Warm-white sticker rim (#FFFDF5)
        C(-12, -3, 19, 21, rim, 12), C(-10, 10, 19, 18, rim, -14),
        C(0, -8, 22, 20, rim), C(-1, -16, 16, 8, rim), C(13, -9, 11, 12, rim, -12),
        C(9, 4, 20, 19, rim), C(15, 2, 11, 9, rim),
        C(3, 13, 9, 11, rim, 14), C(11, 13, 9, 11, rim, -14),
        -- Giant curled chestnut tail with warm inner sheen
        C(-12, -3, 16, 18, ink, 12), C(-10, 10, 16, 15, ink, -14),
        C(-12, -3, 13, 15, 0xCC6E37, 12), C(-10, 10, 13, 12, 0xCC6E37, -14),
        C(-13, 1, 7, 12, 0xF5B971, 12), C(-10, 12, 8, 6, 0xFFE2A8, -14),
        -- Upright body, cream belly and paws
        C(0, -16, 13, 5, ink), C(0, -16, 10, 3, 0xB85E2C),
        C(0, -8, 18, 16, ink), C(0, -8, 15, 13, 0xCC6E37), C(-2, -11, 11, 6, 0xA85225),
        C(4, -9, 9, 10, 0xFFE5B4),
        -- Little golden acorn held in front paw
        C(13, -9, 8, 9, ink, -12), C(13, -10, 5, 6, 0xE6B15C, -12), C(12, -6, 6, 4, 0x7A492E, -12),
        C(8, -8, 5, 4, ink), C(8, -8, 3, 2, 0xCC6E37),
        -- Rounded squirrel ears with soft warm inner lining
        C(3, 13, 6, 8, ink, 14), C(3, 13, 3, 5, 0xF5B971, 14),
        C(11, 13, 6, 8, ink, -14), C(11, 13, 3, 5, 0xCC6E37, -14),
        -- Chubby face, warm cheek, button nose, blush & sparkling eye
        C(9, 4, 16, 15, ink), C(9, 4, 13, 12, 0xCC6E37), C(7, 8, 8, 4, 0xE88F51, 15),
        C(15, 2, 8, 6, 0xFFE5B4), C(18, 3, 3, 2, ink),
        C(11, 1, 4, 2, blush), C(11, 6, 5, 6, ink), C(12, 7, 2, 2, glint),
    },
    turtle = portrait { -- Gate 2 golden R2: scute-plated dome, proud smiling head, crisp blush & smile.
        -- Warm-white sticker rim (#FFFDF5)
        C(-4, 2, 32, 26, rim), C(13, 3, 18, 17, rim), C(-10, -10, 12, 11, rim),
        C(4, -10, 12, 11, rim), C(-17, -5, 9, 7, rim, 25), C(6, -2, 12, 10, rim, 22),
        -- Little pointed tail and stubby joyful legs
        T(-16, -5, 6, 7, ink, 75), T(-15, -5, 4, 4, 0xABCF57, 75),
        C(-10, -10, 9, 8, ink), C(-10, -10, 6, 5, 0xABCF57),
        C(4, -10, 9, 8, ink), C(4, -10, 6, 5, 0xABCF57),
        -- Domed emerald shell with crisp scute tile lines, specular sheen & golden rim
        C(-4, 2, 28, 22, ink), C(-4, 2, 24, 18, 0x3F955C), C(-4, -3, 22, 10, 0x2B6D43),
        C(-6, 5, 17, 11, 0x5DB86D, 8), R(-9, 3, 2, 12, 0x2B6D43, 18), R(1, 3, 2, 12, 0x2B6D43, -18),
        C(-4, 4, 10, 8, 0x6EC96E), C(-4, 4, 7, 5, 0x8EDD74), C(-7, 8, 6, 3, warm, 18),
        C(-4, -7, 25, 7, ink), C(-4, -7, 22, 4, 0xF5D68E),
        -- Arched neck, proud smiling head, cleanly separated cheek blush & bright eye
        C(7, -1, 10, 9, ink, 25), C(7, -1, 7, 6, 0xABCF57, 25),
        C(13, 3, 15, 14, ink), C(13, 3, 12, 11, 0xABCF57), C(12, 6, 7, 4, 0xD3EB85, 15),
        C(13, 0, 4, 2, blush), R(17, 0, 4, 1, ink, 18),
        C(14, 4, 5, 6, ink), C(15, 5, 2, 2, glint),
    },
    whale = portrait { -- Cheerful ocean-blue whale with twin tail flukes, ribbed belly & water spout.
        -- Warm-white sticker rim (#FFFDF5)
        C(-14, 0, 12, 10, rim, -20), C(-17, 7, 9, 13, rim, 28), C(-16, -4, 9, 11, rim, -35),
        C(3, -3, 35, 23, rim), C(2, -12, 12, 9, rim, 25),
        C(4, 10, 7, 11, rim), C(0, 15, 8, 8, rim, 30), C(9, 15, 8, 8, rim, -30),
        -- Sweeping twin tail flukes
        C(-14, 0, 9, 7, ink, -20), C(-17, 7, 6, 10, ink, 28), C(-16, -4, 6, 8, ink, -35),
        C(-17, 7, 3, 7, 0x4A7EC2, 28), C(-16, -4, 3, 5, 0x3A68A6, -35),
        -- Sparkling twin water spout droplets arching from blowhole
        C(4, 10, 4, 8, ink), C(0, 15, 5, 5, ink, 30), C(9, 15, 5, 5, ink, -30),
        C(4, 10, 2, 6, 0x9EE5F7), C(0, 15, 3, 3, 0xC8F5FF, 30), C(9, 15, 3, 3, 0xC8F5FF, -30),
        -- Streamlined ocean-blue body, pale ribbed belly, flipper, smile, blush & eye
        C(3, -3, 31, 19, ink), C(3, -3, 27, 15, 0x4A7EC2), C(0, 2, 16, 6, 0x73A8E6, 12),
        C(6, -7, 20, 7, 0xC4EFFA), R(2, -9, 1, 4, 0x7BBAD4, 15), R(7, -9, 1, 4, 0x7BBAD4, 10),
        C(2, -12, 9, 6, ink, 25), C(2, -12, 6, 3, 0x3A68A6, 25),
        R(14, -5, 7, 2, ink, 14), C(10, -3, 4, 2, blush),
        C(11, 1, 5, 6, ink), C(12, 2, 2, 2, glint),
    },

    -- Tier 5
    armadillo = portrait { -- Domed banded rose-terracotta carapace, tapered peach snout & perky ear.
        -- Warm-white sticker rim (#FFFDF5)
        T(-16, -9, 8, 9, rim, 78), C(-10, -13, 10, 9, rim), C(2, -13, 10, 9, rim),
        C(-4, 0, 30, 26, rim), C(6, 5, 9, 12, rim, -14),
        C(10, -4, 17, 14, rim, -10), C(15, -6, 13, 10, rim, -12),
        -- Little pointed tail and stubby rounded legs
        T(-16, -9, 5, 6, ink, 78), T(-15, -9, 3, 4, 0x9C657A, 78),
        C(-10, -13, 7, 6, ink), C(-10, -13, 4, 3, 0xD9A489),
        C(2, -13, 7, 6, ink), C(2, -13, 4, 3, 0xD9A489),
        -- High domed carapace with three crisp curved armor bands & specular sheen
        C(-4, 0, 26, 22, ink), C(-4, 0, 22, 18, 0xA66C80), C(-4, -5, 20, 8, 0x7A495B),
        C(-9, 0, 6, 15, 0x7A495B), C(-8, 0, 4, 14, 0xD9A489),
        C(-3, 0, 6, 16, 0x7A495B), C(-2, 0, 4, 15, 0xE6B89C),
        C(3, 0, 5, 14, 0x7A495B), C(-7, 6, 10, 4, 0xF2CEB8, 14), C(-9, 7, 4, 2, warm, 14),
        C(-4, -8, 22, 5, ink), C(-4, -8, 19, 3, 0xF0C9A8),
        -- Cozy ear, tapered warm-peach face, button nose, blush & bright eye
        C(6, 5, 6, 9, ink, -14), C(6, 5, 3, 6, 0xE8B499, -14),
        C(10, -4, 14, 11, ink, -10), C(15, -6, 10, 7, ink, -12),
        C(10, -4, 11, 8, 0xE8B499, -10), C(15, -6, 7, 4, 0xF5CEB5, -12),
        C(19, -7, 3, 2, ink), C(11, -6, 4, 2, blush),
        C(10, -2, 5, 6, ink), C(11, -1, 2, 2, glint),
    },
    cow = portrait { -- Gate 2 golden R3: 38L clean silhouette, soft horns, paired droopy ears, snout & bell.
        -- Warm-white sticker rim (#FFFDF5) wrapping body, tail, horns, both ears & snout
        C(-5, -4, 30, 23, rim), C(-17, -3, 10, 8, rim, 30), C(9, 2, 22, 22, rim), C(12, -5, 18, 14, rim),
        C(-1, 6, 11, 8, rim, 24), C(16, 6, 9, 7, rim, -26),
        C(4, 13, 8, 9, rim, 28), C(14, 13, 8, 9, rim, -28), C(-6, -15, 22, 10, rim),
        -- Tail and stubby hooved legs
        C(-17, -3, 6, 5, ink, 30),
        C(-11, -13, 7, 9, ink), C(-11, -12, 4, 6, 0xF8ECDD),
        C(1, -13, 7, 9, ink), C(1, -12, 4, 6, 0xF8ECDD),
        -- Plump cream body, organic cocoa patches and golden cowbell
        C(-5, -4, 26, 20, ink), C(-5, -4, 22, 16, 0xF8ECDD), C(-5, -8, 19, 7, 0xE6D4BC),
        C(-11, -1, 10, 9, 0x5D4147, 18), C(-2, 1, 7, 6, 0x5D4147, -15),
        C(4, -10, 7, 7, ink), C(4, -10, 4, 4, 0xF4C04E),
        -- Soft rounded cream horns and paired droopy ears
        C(4, 13, 5, 7, ink, 28), C(4, 13, 3, 4, warm, 28),
        C(14, 13, 5, 7, ink, -28), C(14, 13, 3, 4, warm, -28),
        C(-1, 6, 8, 5, ink, 24), C(-1, 6, 5, 3, 0xF39AB4, 24),
        C(16, 6, 6, 4, ink, -26),
        -- Plump cream head, forehead patch, wide rosy snout, nostrils & bright eye
        C(9, 2, 19, 19, ink), C(9, 2, 15, 15, 0xF8ECDD), C(5, 6, 8, 7, 0x5D4147, 20),
        C(12, -5, 15, 11, ink), C(12, -5, 12, 8, 0xF39AB4),
        C(9, -4, 3, 4, 0xB85272, 15), C(15, -4, 3, 4, 0xB85272, -15), C(11, -2, 5, 2, glint),
        C(10, 4, 5, 6, ink), C(11, 5, 2, 2, glint),
    },
    crocodile = portrait { -- Sleek emerald crocodile with fused dorsal scutes, hinged jaws & playful teeth.
        -- Warm-white sticker rim (#FFFDF5)
        C(-16, -2, 12, 9, rim, -16), T(-11, 3, 7, 7, rim, 15), T(-5, 5, 7, 7, rim, 5), T(1, 5, 7, 7, rim, -5),
        C(-5, -3, 28, 18, rim), C(-10, -12, 10, 9, rim), C(2, -12, 10, 9, rim),
        C(6, 5, 16, 15, rim), C(13, 0, 18, 12, rim, -4), C(11, -5, 19, 11, rim, 3),
        -- Tapered tail, fused dorsal scutes & chunky round feet
        C(-16, -2, 9, 6, ink, -16), C(-16, -2, 6, 4, 0x4E964B, -16),
        T(-11, 3, 4, 5, ink, 15), T(-5, 5, 4, 5, ink, 5), T(1, 5, 4, 5, ink, -5),
        C(-10, -12, 7, 6, ink), C(-10, -12, 4, 3, 0x4E964B),
        C(2, -12, 7, 6, ink), C(2, -12, 4, 3, 0x4E964B),
        -- Emerald body with chartreuse belly & soft scales
        C(-5, -3, 24, 14, ink), C(-5, -3, 20, 10, 0x529E4F), C(-6, -6, 17, 5, 0xC8E070),
        C(-8, 1, 9, 4, 0x76BF68, 12), C(-11, -1, 3, 2, 0x357038), C(-5, 0, 3, 2, 0x357038),
        -- Hinged rounded jaws, tucked triangular teeth, raised brow, nostril, blush & eye
        C(11, -5, 16, 8, ink, 3), C(11, -6, 12, 4, 0xC8E070, 3),
        T(12, -3, 3, 4, warm, 180), T(16, -3, 3, 4, warm, 180),
        C(6, 5, 13, 12, ink), C(13, 0, 15, 9, ink, -4),
        C(6, 5, 10, 9, 0x529E4F), C(13, 0, 12, 6, 0x529E4F, -4), C(11, 2, 7, 3, 0x76BF68, -4),
        C(18, 1, 2, 2, 0x2B5E30), C(8, 1, 4, 2, blush),
        C(7, 6, 5, 6, ink), C(8, 7, 2, 2, glint),
    },
    monkey = portrait { -- Playful chestnut monkey with curled spiral tail, round ears & peach face mask.
        -- Warm-white sticker rim (#FFFDF5)
        C(-12, -3, 10, 17, rim, 16), C(-13, 7, 14, 14, rim),
        C(-2, -9, 23, 20, rim), C(-6, -16, 10, 8, rim), C(6, -15, 10, 8, rim),
        C(8, 5, 22, 21, rim), C(6, 15, 10, 8, rim, 20),
        C(-2, 6, 12, 12, rim), C(16, 6, 10, 10, rim),
        -- Expressive curled spiral tail smoothly attached to body
        C(-12, -3, 7, 14, ink, 16), C(-13, 7, 11, 11, ink),
        C(-12, -3, 4, 11, 0xA8633B, 16), C(-13, 7, 8, 8, 0xA8633B), C(-13, 7, 4, 4, ink),
        -- Seated chestnut body, tan belly and dainty paws
        C(-6, -16, 7, 5, ink), C(-6, -16, 4, 3, 0xF5C99A),
        C(-2, -9, 19, 16, ink), C(-2, -9, 15, 12, 0xA8633B), C(-4, -12, 12, 6, 0x824829),
        C(2, -10, 9, 9, 0xF5C99A),
        C(6, -15, 7, 5, ink), C(6, -15, 4, 3, 0xF5C99A),
        -- Big round peach-lined ears & soft fur curl tuft
        C(-2, 6, 9, 9, ink), C(-2, 6, 6, 6, 0xF5C99A), C(-2, 6, 3, 3, 0xE09C70),
        C(16, 6, 7, 7, ink), C(16, 6, 4, 4, 0xF5C99A),
        C(6, 15, 7, 5, ink, 20), C(6, 15, 4, 3, 0xA8633B, 20),
        -- Round head, iconic peach face mask, cheerful smile, blush & bright eye
        C(8, 5, 18, 17, ink), C(8, 5, 15, 14, 0xA8633B), C(5, 10, 8, 4, 0xC98051, 16),
        C(10, 6, 11, 9, 0xF8D3A8), C(11, 1, 12, 8, 0xF8D3A8),
        R(12, 0, 5, 1, ink, 16), C(8, 1, 4, 2, blush),
        C(11, 6, 5, 6, ink), C(12, 7, 2, 2, glint),
    },
    rhino = portrait { -- Chubby periwinkle rhino with bold snout ivory horns & smooth armored folds.
        -- Warm-white sticker rim (#FFFDF5)
        C(-18, -3, 7, 8, rim, 25), C(-11, -13, 10, 11, rim), C(2, -13, 10, 11, rim),
        C(-6, -2, 28, 23, rim), C(8, -2, 22, 20, rim), C(13, -4, 15, 13, rim),
        C(2, 7, 9, 10, rim, 18), T(10, 6, 7, 9, rim, -12), T(15, 5, 9, 14, rim, -16),
        -- Little tail and sturdy pillar legs
        C(-18, -3, 4, 5, ink, 25),
        C(-11, -13, 7, 9, ink), C(-11, -12, 4, 6, 0x7E7BA8),
        C(2, -13, 7, 9, ink), C(2, -12, 4, 6, 0x8F8CBA),
        -- Rounded armored body with cel-shaded plate fold
        C(-6, -2, 24, 19, ink), C(-6, -2, 20, 15, 0x8B88B8), C(-6, -7, 17, 6, 0x6A6794),
        C(-7, 2, 12, 9, 0xA9A6D4, 10), R(-1, -2, 2, 13, 0x6A6794, 8),
        -- Attached perky ear, heavy rounded head & snout
        C(2, 7, 6, 7, ink, 18), C(2, 7, 3, 4, 0xC4BFE6, 18),
        C(8, -2, 18, 16, ink), C(13, -4, 12, 10, ink),
        C(8, -2, 14, 12, 0x8B88B8), C(13, -4, 9, 7, 0xA9A6D4), C(6, 2, 7, 4, 0xC4BFE6, 14),
        -- Twin bold gleaming ivory horns seated proudly on snout bridge
        T(10, 6, 4, 6, ink, -12), T(10, 6, 2, 4, 0xEFE0C6, -12),
        T(15, 5, 6, 11, ink, -16), T(15, 5, 3, 8, 0xFFF2D6, -16),
        -- Nostril, blush & determined bright eye
        C(16, -4, 2, 2, 0x57547D), C(9, -5, 4, 2, blush),
        C(9, 1, 5, 6, ink), C(10, 2, 2, 2, glint),
    },
    rooster = portrait { -- Proud terracotta rooster with sweeping teal tail plumes, crimson comb & wattle.
        -- Warm-white sticker rim (#FFFDF5)
        C(-15, 2, 11, 20, rim, 20), C(-10, 7, 11, 20, rim, 8), C(-1, -16, 15, 9, rim),
        C(-2, -6, 26, 21, rim), C(9, 4, 19, 19, rim),
        C(5, 14, 9, 10, rim, 15), C(10, 16, 9, 10, rim), C(14, 14, 8, 9, rim, -15),
        T(17, 4, 9, 10, rim, -90), C(15, -2, 8, 10, rim),
        -- Sweeping teal tail plumes & ink-outlined golden feet
        C(-15, 2, 8, 17, ink, 20), C(-15, 2, 5, 13, 0x2F8578, 20),
        C(-10, 7, 8, 17, ink, 8), C(-10, 7, 5, 13, 0x45A896, 8),
        C(-4, -15, 4, 7, ink), C(1, -15, 4, 7, ink), C(-1, -17, 12, 5, ink), C(-1, -17, 9, 3, 0xF0AC43),
        -- Iconic 3-lobed crimson comb
        C(5, 14, 6, 7, ink, 15), C(10, 16, 6, 7, ink), C(14, 14, 5, 6, ink, -15),
        C(9, 14, 11, 6, 0xE04352),
        -- Plump terracotta body & layered teal wing
        C(-2, -6, 22, 17, ink), C(-2, -6, 18, 13, 0xE37C3E), C(-2, -9, 15, 6, 0xBD5B28),
        C(-5, -4, 13, 10, ink, 12), C(-5, -4, 10, 7, 0x3D9687, 12), C(-4, -2, 6, 3, 0x62C2B0, 12),
        -- Proud head, red wattle, crisp golden beak, blush & eye
        C(9, 4, 15, 15, ink), C(9, 4, 12, 12, 0xE37C3E), C(7, 7, 7, 4, 0xF7A25E, 15),
        C(15, -2, 5, 7, ink), C(15, -2, 3, 4, 0xE04352),
        T(17, 4, 6, 8, ink, -90), T(17, 4, 3, 5, 0xF5BE4F, -90),
        C(11, 2, 4, 2, blush), C(11, 6, 5, 6, ink), C(12, 7, 2, 2, glint),
    },
    scorpion = portrait { -- Fierce-cute amber scorpion with continuous overhead tail, stinger & pincers.
        -- Warm-white sticker rim (#FFFDF5)
        C(-14, 0, 11, 18, rim, 14), C(-11, 10, 15, 11, rim, -22),
        C(-3, 12, 12, 9, rim, -18), T(1, 9, 8, 8, rim, -145),
        C(-2, -9, 26, 17, rim), C(-6, -15, 16, 8, rim),
        C(8, -6, 11, 11, rim), C(12, -2, 14, 10, rim, 14), C(13, -11, 13, 9, rim, -14),
        -- Continuous overhead arched segmented tail & amber stinger barb
        C(-14, 0, 8, 15, ink, 14), C(-11, 10, 12, 8, ink, -22),
        C(-14, 0, 5, 12, 0xA65A42, 14), C(-11, 10, 9, 5, 0xC97652, -22),
        C(-13, 6, 4, 4, 0xE6A16C),
        C(-3, 12, 9, 6, ink, -18), T(1, 9, 5, 6, ink, -145),
        C(-3, 12, 6, 3, 0xF2BD6D, -18), T(0, 9, 3, 4, warm, -145),
        -- Tucked legs
        C(-11, -15, 5, 5, ink), C(-6, -16, 5, 5, ink), C(-1, -16, 5, 5, ink),
        -- Glossy segmented carapace body
        C(-2, -9, 22, 13, ink), C(-2, -9, 18, 9, 0xA65A42), C(-2, -11, 15, 4, 0x7A3D2C),
        R(-6, -8, 2, 8, 0x7A3D2C, 8), R(0, -8, 2, 8, 0x7A3D2C, 4), C(-4, -5, 8, 3, 0xD98B5F, 8),
        -- Connected twin pincers, cheek blush & determined eye
        C(8, -6, 8, 8, ink), C(8, -6, 5, 5, 0xA65A42),
        C(12, -2, 11, 7, ink, 14), C(12, -2, 8, 4, 0xE8A866, 14),
        C(13, -11, 10, 6, ink, -14), C(13, -11, 7, 3, 0xE8A866, -14),
        C(4, -10, 4, 2, blush), C(5, -6, 5, 6, ink), C(6, -5, 2, 2, glint),
    },
    seal = portrait { -- Chubby slate-blue harbor seal with split tail flippers, puffy muzzle & soulful eye.
        -- Warm-white sticker rim (#FFFDF5)
        C(-15, -7, 13, 8, rim, 16), C(-14, -14, 14, 8, rim, -14),
        C(-3, -8, 30, 19, rim, -6), C(5, -2, 22, 23, rim), C(0, -14, 13, 8, rim, -18),
        C(10, 6, 20, 18, rim), C(15, 2, 12, 9, rim),
        -- Sweeping split tail flippers
        C(-15, -7, 10, 5, ink, 16), C(-15, -7, 7, 3, 0x7A9BB8, 16),
        C(-14, -14, 11, 5, ink, -14), C(-14, -14, 8, 3, 0x5B7B99, -14),
        -- Smooth slate-blue body, creamy chest & front flipper
        C(-3, -8, 26, 15, ink, -6), C(5, -2, 18, 19, ink),
        C(-3, -8, 22, 11, 0x7A9BB8, -6), C(5, -2, 14, 15, 0x7A9BB8),
        C(-5, -4, 11, 4, 0xA6C4DE, 12), C(7, -6, 10, 12, 0xE6F5F7),
        C(0, -14, 10, 5, ink, -18), C(0, -14, 7, 3, 0x5B7B99, -18),
        -- Round head, puffy whisker muzzle, shiny button nose, blush & big eye
        C(10, 6, 16, 14, ink), C(10, 6, 13, 11, 0x7A9BB8), C(8, 10, 7, 4, 0xA6C4DE, 14),
        C(15, 2, 9, 6, ink), C(15, 2, 7, 4, 0xE6F5F7), C(18, 3, 3, 2, ink),
        R(16, 1, 3, 1, ink, 10), R(16, 0, 3, 1, ink, -10),
        C(10, 3, 4, 2, blush), C(11, 7, 5, 6, ink), C(12, 8, 2, 2, glint),
    },
    shark = portrait { -- Sleek steel-blue shark with tall swept dorsal fin, forked tail & playful teeth.
        -- Warm-white sticker rim (#FFFDF5)
        C(-15, 5, 8, 14, rim, 24), C(-15, -6, 8, 11, rim, -26), T(-3, 11, 13, 15, rim, 16),
        C(2, -2, 36, 19, rim), C(-1, -11, 13, 8, rim, 22), C(15, 0, 12, 11, rim, -8),
        -- Crescent forked tail and tall swept dorsal fin
        C(-15, 5, 5, 11, ink, 24), C(-15, 5, 3, 8, 0x4E7EA3, 24),
        C(-15, -6, 5, 8, ink, -26), C(-15, -6, 3, 5, 0x3A6385, -26),
        T(-3, 11, 10, 12, ink, 16), T(-3, 10, 6, 8, 0x4E7EA3, 16),
        -- Streamlined body, snowy belly, gill slits, side fin, toothy grin, blush & eye
        C(2, -2, 32, 15, ink), C(15, 0, 9, 8, ink, -8),
        C(2, -2, 28, 11, 0x4E7EA3), C(15, 0, 6, 5, 0x4E7EA3, -8),
        C(-1, 2, 16, 4, 0x7BA9CC, 8), C(5, -5, 22, 6, 0xEDF6FA),
        C(-1, -11, 10, 5, ink, 22), C(-1, -11, 7, 3, 0x3A6385, 22),
        R(4, -2, 1, 5, 0x335875, -10), R(6, -2, 1, 5, 0x335875, -10),
        C(13, -5, 11, 4, ink, 6), T(11, -4, 3, 3, glint, 180), T(15, -4, 3, 3, glint, 180),
        C(9, -2, 4, 2, blush), C(11, 1, 5, 6, ink), C(12, 2, 2, 2, glint),
    },
    turkey = portrait { -- Festive plump chestnut turkey with scalloped amber tail fan & crimson wattle.
        -- Warm-white sticker rim (#FFFDF5)
        C(-14, -1, 12, 16, rim, 48), C(-11, 6, 12, 18, rim, 28),
        C(-4, 9, 12, 19, rim, 6), C(3, 7, 12, 17, rim, -16),
        C(-1, -8, 25, 17, rim), C(0, -16, 15, 9, rim),
        C(11, 2, 14, 21, rim, -6), C(12, 9, 14, 14, rim),
        C(16, 1, 8, 12, rim), T(18, 7, 7, 8, rim, -90),
        -- Layered warm-ochre semicircular tail fan
        C(-14, -1, 9, 13, ink, 48), C(-11, 6, 9, 15, ink, 28),
        C(-4, 9, 9, 16, ink, 6), C(3, 7, 9, 14, ink, -16),
        C(-13, 0, 6, 10, 0xE09E56, 48), C(-10, 6, 6, 12, 0xE09E56, 28),
        C(-4, 8, 6, 13, 0xE09E56, 6), C(2, 6, 6, 11, 0xE09E56, -16),
        C(-6, 1, 17, 11, 0x9E5947),
        -- Ink-outlined golden feet
        C(0, -15, 8, 6, ink), C(0, -17, 12, 5, ink), C(0, -17, 9, 3, 0xF0AC43),
        -- Plump chestnut body & layered wing
        C(-1, -8, 21, 13, ink), C(-1, -8, 17, 9, 0x854B4B), C(-1, -10, 14, 4, 0x5E3135),
        C(-3, -6, 11, 7, ink, 10), C(-3, -6, 8, 4, 0xB36E59, 10),
        -- Upright neck, head, crimson wattle, golden beak, blush & eye
        C(11, 2, 10, 18, ink, -6), C(12, 9, 11, 11, ink),
        C(11, 2, 7, 15, 0x854B4B, -6), C(12, 9, 8, 8, 0x9E5A5A),
        C(16, 1, 5, 9, ink), C(16, 1, 3, 6, 0xE34B60),
        T(18, 7, 4, 6, ink, -90), T(18, 7, 2, 4, 0xF5BE4F, -90),
        C(12, 6, 3, 2, blush), C(12, 10, 5, 5, ink), C(13, 11, 2, 2, glint),
    },

    -- Tier 6
    boar = portrait { -- Fierce-cute russet wild boar with spiky dark mohawk, rosy snout & gleaming tusk.
        -- Warm-white sticker rim (#FFFDF5)
        C(-18, -2, 8, 8, rim, 25), C(-10, -13, 10, 10, rim), C(3, -13, 10, 10, rim),
        T(-10, 7, 8, 9, rim, 24), T(-4, 10, 9, 10, rim, 10), T(2, 10, 8, 9, rim, -6),
        C(-5, -4, 28, 22, rim), C(6, 7, 9, 10, rim, -10),
        C(9, -3, 21, 19, rim), C(16, -5, 12, 10, rim), T(17, -1, 7, 10, rim, -18),
        -- Curly tail, spiky mohawk ridge & dark-hooved legs
        C(-18, -2, 5, 5, ink, 25), C(-18, -2, 2, 2, 0x995745),
        T(-10, 7, 5, 6, ink, 24), T(-4, 10, 6, 7, ink, 10), T(2, 10, 5, 6, ink, -6),
        C(-4, 6, 13, 6, 0x5E3328, 12),
        C(-10, -13, 7, 8, ink), C(-10, -12, 4, 5, 0x7A4235),
        C(3, -13, 7, 8, ink), C(3, -12, 4, 5, 0x7A4235),
        -- Stocky russet body & perky ear cleanly separated from mohawk
        C(-5, -4, 24, 18, ink), C(-5, -4, 20, 14, 0x9E5947), C(-5, -8, 17, 6, 0x733D30),
        C(-8, 1, 10, 5, 0xC27861, 14),
        C(6, 7, 6, 7, ink, -10), C(6, 7, 3, 4, 0xD48A77, -10),
        -- Head, upturned rosy snout, gleaming ivory tusk, blush & bright eye
        C(9, -3, 17, 15, ink), C(9, -3, 14, 12, 0x9E5947), C(7, 1, 7, 4, 0xC27861, 14),
        C(16, -5, 9, 7, ink), C(16, -5, 6, 5, 0xDF9688), C(17, -5, 2, 2, 0x733D30),
        T(17, -1, 4, 7, ink, -18), T(17, -1, 2, 5, warm, -18),
        C(9, -6, 4, 2, blush), C(10, 0, 5, 6, ink), C(11, 1, 2, 2, glint),
    },
    cat = portrait { -- Gate 2 golden R3 + soft tail-tip transition polish: 32L Tier-M fit, kitty socks.
        -- Warm-white sticker rim (#FFFDF5)
        C(-3, -8, 27, 21, rim), C(7, 2, 26, 22, rim),
        T(-1, 13, 12, 13, rim, 16), T(13, 13, 12, 13, rim, -16),
        C(-15, 2, 9, 18, rim, 15), C(-13, 11, 11, 8, rim, -15),
        -- Curled hook tail (softened tip highlight per T07) and plump body with cream belly & white kitty sock
        C(-15, 2, 6, 15, ink, 15), C(-13, 11, 9, 6, ink, -15),
        C(-15, 2, 3, 12, 0x7899C3, 15), C(-13, 11, 6, 3, 0x8CADCF, -15),
        C(-3, -7, 23, 17, ink), C(-3, -7, 19, 13, 0x7899C3), C(0, -10, 12, 8, 0xFFE4D1),
        C(-7, -14, 6, 4, ink), C(4, -14, 7, 5, ink), C(4, -14, 4, 2, 0xFFE4D1),
        -- Pointed triangular ears with rosy pink inner ear
        T(-1, 13, 9, 10, ink, 16), T(-1, 12, 6, 7, 0x7899C3, 16), T(-1, 11, 4, 5, blush, 16),
        T(13, 13, 9, 10, ink, -16), T(13, 12, 6, 7, 0x7899C3, -16), T(13, 11, 4, 5, blush, -16),
        -- Round chubby head, whiskers neatly inside rim, pink nose, blush & bright eye
        C(6, 2, 22, 19, ink), C(6, 2, 18, 15, 0x7899C3), C(5, 6, 11, 6, 0xA4C1E3, 10),
        C(9, -2, 13, 7, 0xFFE4D1), T(12, -1, 4, 3, blush, 180), C(7, -1, 4, 3, blush),
        R(15, -2, 4, 1, ink, 12), R(15, -4, 4, 1, ink, -12),
        C(10, 3, 5, 6, ink), C(11, 4, 2, 2, glint),
    },
    dragon = portrait { -- Majestic-cute emerald dragon with angular bat wings, spade tail & bold horns.
        -- Warm-white sticker rim (#FFFDF5)
        C(-14, -9, 12, 8, rim, 15), T(-16, -6, 8, 8, rim, 42),
        T(-10, 8, 13, 18, rim, 38), T(-4, 6, 11, 14, rim, 16),
        C(-6, -16, 10, 7, rim), C(5, -16, 10, 7, rim), C(-1, -8, 25, 19, rim),
        C(8, 4, 20, 19, rim), C(15, 2, 13, 11, rim),
        C(3, 13, 8, 10, rim, 32), C(11, 13, 8, 10, rim, -24),
        -- Spade-tipped tail & angular golden-membraned bat wings
        C(-14, -9, 9, 5, ink, 15), T(-16, -6, 5, 6, ink, 42), C(-14, -9, 6, 3, 0x3F9E78, 15),
        T(-10, 8, 10, 15, ink, 38), T(-4, 6, 8, 11, ink, 16),
        T(-10, 7, 6, 10, 0xF5BE4F, 38), T(-4, 5, 5, 7, 0xE6A53E, 16),
        -- Sturdy feet & plump emerald body with ribbed golden belly
        C(-6, -16, 7, 4, ink), C(5, -16, 7, 4, ink),
        C(-1, -8, 21, 15, ink), C(-1, -8, 17, 11, 0x45A880), C(-3, -11, 14, 5, 0x2F7D60),
        C(4, -9, 10, 9, 0xF5BE4F), R(4, -9, 7, 1, 0xC9882C),
        -- Bold curved golden-cream dragon horns
        C(3, 13, 5, 7, ink, 32), C(3, 13, 3, 4, warm, 32),
        C(11, 13, 5, 7, ink, -24), C(11, 13, 3, 4, warm, -24),
        -- Sculpted dragon head, bold snout, nostril, blush & glowing eye
        C(8, 4, 16, 15, ink), C(15, 2, 10, 8, ink),
        C(8, 4, 13, 12, 0x45A880), C(15, 2, 7, 5, 0x5CC296), C(6, 8, 7, 4, 0x7EDBA9, 16),
        C(18, 3, 2, 2, 0x225C46), C(9, 1, 4, 2, blush),
        C(10, 5, 5, 6, ink), C(11, 6, 2, 2, glint),
    },
    fly = portrait { -- Plump steel-blue fly with shimmering attached wings & huge glossy ruby eyes.
        -- Warm-white sticker rim (#FFFDF5)
        C(-9, 7, 15, 16, rim, 28), C(3, 8, 15, 16, rim, -22),
        C(-6, -6, 22, 20, rim), C(9, -3, 22, 21, rim),
        C(-4, -16, 14, 7, rim), C(6, -15, 10, 7, rim),
        -- Shimmering spread sky-blue wings sprouting directly from thorax
        C(-9, 7, 12, 13, ink, 28), C(3, 8, 12, 13, ink, -22),
        C(-9, 7, 9, 10, 0xB3E3F0, 28), C(3, 8, 9, 10, 0xC7EEF7, -22),
        C(-10, 9, 4, 6, glint, 28), C(2, 10, 4, 6, glint, -22),
        -- Tiny tucked legs
        C(-7, -16, 4, 5, ink), C(-1, -16, 4, 5, ink), C(6, -15, 4, 5, ink),
        -- Fuzzy segmented abdomen & dark-slate head
        C(-6, -6, 18, 16, ink), C(-6, -6, 14, 12, 0x435773), C(-7, -9, 11, 5, 0x2F3F57),
        C(-10, -5, 3, 9, 0x6A84A8, 10), C(-5, -4, 3, 10, 0x6A84A8, 6),
        C(9, -3, 18, 17, ink), C(9, -3, 14, 13, 0x435773),
        -- Huge glossy ruby-crimson compound eyes & soft blush
        C(14, -1, 10, 12, ink), C(14, -1, 7, 9, 0xC74469), C(15, 1, 3, 4, 0xF07A99), C(15, 2, 2, 2, glint),
        C(6, 0, 11, 13, ink), C(6, 0, 8, 10, 0xC74469), C(7, 2, 3, 4, 0xF07A99), C(7, 3, 2, 2, glint),
        C(11, -8, 4, 2, blush),
    },
    gorilla = portrait { -- Mighty-cute silverback gorilla with grounded rounded arms & mauve face mask.
        -- Warm-white sticker rim (#FFFDF5)
        C(-5, -1, 28, 25, rim), C(-13, -7, 15, 22, rim, 8), C(-12, -15, 14, 10, rim),
        C(5, -7, 19, 19, rim), C(12, -14, 15, 11, rim),
        C(6, 7, 21, 19, rim), C(-3, 7, 8, 8, rim), C(11, 1, 18, 14, rim),
        -- Grounded back arm, broad muscular torso & silverback saddle
        C(-13, -7, 12, 19, ink, 8), C(-12, -15, 11, 7, ink),
        C(-13, -7, 8, 16, 0x4E435C, 8), C(-12, -15, 8, 4, 0x675A78),
        C(-4, -2, 24, 21, ink), C(-4, -2, 20, 17, 0x4E435C), C(-4, -7, 17, 8, 0x393045),
        C(-7, 4, 13, 8, 0x9990AB, 24), C(4, -5, 11, 11, 0x7A6985),
        -- Grounded muscular front arm & knuckle
        C(11, -9, 11, 14, ink, -12), C(12, -14, 12, 8, ink),
        C(11, -9, 8, 11, 0x5B4E6B, -12), C(12, -14, 9, 5, 0x756687),
        -- Ear, domed head, warm mauve-tan face mask, nostrils, gentle smile, blush & eye
        C(-3, 7, 5, 5, ink), C(-3, 7, 3, 3, 0xC9988E),
        C(6, 7, 17, 15, ink), C(6, 7, 14, 12, 0x4E435C), C(4, 11, 8, 4, 0x746587, 14),
        C(11, 1, 15, 11, ink), C(11, 1, 12, 8, 0xCFA096), C(10, 5, 10, 6, 0xCFA096),
        C(12, 2, 2, 2, 0x6B4845), C(16, 2, 2, 2, 0x6B4845), R(13, -1, 5, 1, 0x6B4845, 10),
        C(8, 2, 4, 2, blush), C(10, 6, 5, 6, ink), C(11, 7, 2, 2, glint),
    },
    leopard = portrait { -- Sleek golden leopard with connected dark-tipped tail, rosettes & framed muzzle.
        -- Warm-white sticker rim (#FFFDF5)
        C(-15, -1, 10, 15, rim, 22), C(-14, 6, 11, 8, rim, -18),
        C(-10, -13, 9, 11, rim, 6), C(4, -13, 9, 11, rim, -6),
        C(-4, -5, 29, 19, rim), C(10, 2, 22, 19, rim), C(14, -2, 15, 12, rim),
        C(3, 9, 9, 9, rim, 16), C(14, 9, 9, 9, rim, -16),
        -- Smoothly connected dark-tipped tail & agile legs
        C(-15, -1, 7, 12, ink, 22), C(-14, 6, 8, 5, ink, -18),
        C(-15, -1, 4, 9, 0xE89F38, 22), C(-14, 6, 5, 3, 0x6E412F, -18),
        C(-10, -13, 6, 9, ink, 6), C(-10, -12, 3, 6, 0xE89F38, 6),
        C(4, -13, 6, 9, ink, -6), C(4, -12, 3, 6, 0xE89F38, -6),
        -- Lithe golden-amber body, cream belly & organic cocoa rosettes (strictly inside outline)
        C(-4, -5, 25, 15, ink), C(-4, -5, 21, 11, 0xE89F38), C(-4, -8, 17, 5, 0xFFEBC2),
        C(-7, -1, 10, 4, 0xFFC966, 12),
        C(-11, -4, 4, 4, 0x6E3D2A), C(-6, -2, 4, 4, 0x6E3D2A), C(-2, -6, 4, 3, 0x6E3D2A), C(2, -3, 3, 3, 0x6E3D2A),
        -- Snug rounded feline ears
        C(3, 9, 6, 6, ink, 16), C(3, 9, 3, 3, 0xFFEBC2, 16),
        C(14, 9, 6, 6, ink, -16), C(14, 9, 3, 3, 0xFFEBC2, -16),
        -- Round head, forehead rosette, ink-framed cream muzzle, pink nose, blush & eye
        C(10, 2, 18, 15, ink), C(14, -2, 12, 9, ink),
        C(10, 2, 15, 12, 0xE89F38), C(7, 6, 4, 3, 0x6E3D2A, 15),
        C(14, -2, 9, 6, 0xFFEBC2), T(16, -1, 4, 3, blush, 180),
        C(10, -2, 4, 2, blush), C(12, 4, 5, 6, ink), C(13, 5, 2, 2, glint),
    },
    mammoth = portrait { -- Adorable woolly mammoth with fused shaggy crown, curling trunk & curved tusk.
        -- Warm-white sticker rim (#FFFDF5)
        C(-18, -4, 7, 8, rim, 25), C(-11, -13, 10, 11, rim), C(0, -13, 10, 11, rim),
        C(-6, -2, 26, 25, rim), C(5, 5, 22, 22, rim), C(4, 14, 13, 9, rim, 14),
        C(13, -1, 11, 16, rim, -16), C(10, -7, 15, 9, rim, -10), C(16, -5, 9, 12, rim, -28),
        -- Little tail & sturdy pillar legs with cream toenails
        C(-18, -4, 4, 5, ink, 25),
        C(-11, -13, 7, 9, ink), C(-11, -12, 4, 6, 0x8F5648), C(-10, -16, 3, 2, warm),
        C(0, -13, 7, 9, ink), C(0, -12, 4, 6, 0x9E6252), C(1, -16, 3, 2, warm),
        -- Shaggy woolly body, high domed crown, fluffy tuft & cozy floppy ear
        C(-6, -2, 22, 21, ink), C(-6, -2, 18, 17, 0x9E6252), C(-6, -7, 16, 8, 0x6E3E36),
        C(-9, 3, 9, 6, 0xC48470, 18),
        C(4, 14, 10, 6, ink, 14), C(5, 5, 18, 18, ink), C(5, 5, 15, 15, 0x9E6252),
        C(4, 12, 9, 5, 0xC48470, 14),
        C(-1, 3, 9, 11, ink, 12), C(-1, 3, 6, 8, 0xB87765, 12),
        -- Seamlessly attached curling trunk, sweeping curved ivory tusk, blush & kind eye
        C(13, -1, 8, 13, ink, -16), C(13, -1, 5, 10, 0x9E6252, -16), C(14, -6, 4, 3, 0x7A453B),
        C(10, -7, 12, 6, ink, -10), C(16, -5, 6, 9, ink, -28),
        C(10, -7, 9, 3, 0xFFF0C7, -10), C(16, -5, 3, 6, warm, -28),
        C(7, 1, 4, 2, blush), C(9, 5, 5, 6, ink), C(10, 6, 2, 2, glint),
    },
    snake = portrait { -- Charming coiled emerald snake with golden belly scales & forked crimson tongue.
        -- Warm-white sticker rim (#FFFDF5)
        T(-17, -11, 8, 8, rim, 78), C(-1, -12, 36, 15, rim), C(-2, -6, 27, 14, rim),
        C(-2, 2, 14, 18, rim, -8), C(7, 10, 22, 16, rim, -4), C(18, 7, 8, 7, rim),
        -- Tail tip & layered emerald coils with golden belly pattern
        T(-17, -11, 5, 5, ink, 78),
        C(-1, -12, 32, 11, ink), C(-1, -12, 28, 7, 0x56A34B), C(0, -14, 22, 3, 0x3D7A38),
        C(-1, -11, 22, 4, 0xF0D86E),
        C(-2, -6, 23, 10, ink), C(-2, -6, 19, 6, 0x62B354), C(-3, -5, 13, 3, 0xF0D86E),
        C(-9, -6, 4, 3, 0x8CD973),
        C(-2, 2, 11, 15, ink, -8), C(-2, 2, 7, 12, 0x62B354, -8), C(0, 2, 3, 10, 0xF0D86E, -8),
        -- Forked crimson tongue, cute rounded head, nostril, blush & bright eye
        R(16, 7, 6, 2, ink), R(16, 7, 5, 1, 0xEB4D67),
        T(19, 8, 3, 3, 0xEB4D67, -60), T(19, 6, 3, 3, 0xEB4D67, -120),
        C(7, 10, 18, 12, ink, -4), C(7, 10, 14, 8, 0x62B354, -4),
        C(4, 12, 8, 3, 0x8CD973, 8), C(9, 7, 10, 3, 0xF0D86E, -4),
        C(13, 10, 2, 2, 0x2F632C), C(6, 7, 4, 2, blush),
        C(9, 11, 5, 6, ink), C(10, 12, 2, 2, glint),
    },
    tiger = portrait { -- Proud vibrant tangerine tiger with crisp stripes, connected tail & framed cheeks.
        -- Warm-white sticker rim (#FFFDF5)
        C(-15, 0, 9, 16, rim, 18), C(-14, 7, 11, 8, rim, -16),
        C(-10, -13, 10, 10, rim), C(5, -13, 10, 10, rim),
        C(-4, -5, 28, 19, rim), C(9, 3, 23, 21, rim), C(13, -1, 17, 12, rim),
        C(2, 11, 9, 9, rim, 18), C(14, 11, 9, 9, rim, -18),
        -- Swishing connected dark-tipped tail & sturdy paws
        C(-15, 0, 6, 13, ink, 18), C(-14, 7, 8, 5, ink, -16),
        C(-15, 0, 3, 10, 0xF29438, 18), C(-14, 7, 5, 3, 0x4D2A22, -16),
        C(-10, -13, 7, 8, ink), C(-10, -13, 4, 5, 0xF29438),
        C(5, -13, 7, 8, ink), C(5, -13, 4, 5, 0xFFF4E0),
        -- Muscular tangerine body, cream belly & tapered stripes strictly inside outline
        C(-4, -5, 24, 15, ink), C(-4, -5, 20, 11, 0xF29438), C(-4, -9, 16, 5, 0xFFF4E0),
        T(-10, -2, 3, 6, 0x4D2A22, 180), T(-5, -1, 3, 7, 0x4D2A22, 180), T(0, -2, 3, 6, 0x4D2A22, 180),
        -- Snug rounded tiger ears
        C(2, 11, 6, 6, ink, 18), C(2, 11, 3, 3, 0xFFF4E0, 18),
        C(14, 11, 6, 6, ink, -18), C(14, 11, 3, 3, 0xFFF4E0, -18),
        -- Broad tiger head, ink-framed white muzzle, forehead stripes, pink nose, blush & eye
        C(9, 3, 19, 17, ink), C(13, -1, 14, 9, ink),
        C(9, 3, 16, 14, 0xF29438), C(6, 7, 8, 4, 0xFFB866, 14),
        T(9, 8, 3, 5, 0x4D2A22, 180), T(4, 3, 5, 3, 0x4D2A22, -90),
        C(13, -1, 11, 6, 0xFFF4E0), T(16, 0, 4, 3, blush, 180),
        C(9, 0, 4, 2, blush), C(11, 5, 5, 6, ink), C(12, 6, 2, 2, glint),
    },
    wolverine = portrait { -- Stocky espresso-chestnut wolverine with golden flank band, brush tail & claws.
        -- Warm-white sticker rim (#FFFDF5)
        C(-16, 1, 10, 13, rim, 22), C(-10, -13, 13, 9, rim), C(7, -13, 14, 9, rim),
        C(-6, -3, 26, 20, rim), C(2, 0, 23, 22, rim),
        C(7, 6, 8, 8, rim, 15), C(14, 5, 8, 8, rim, -15),
        C(11, -2, 20, 17, rim), C(16, -5, 11, 9, rim),
        -- Fluffy brush tail & sturdy wide clawed paws
        C(-16, 1, 7, 10, ink, 22), C(-16, 1, 4, 7, 0x54362B, 22),
        C(-10, -13, 10, 6, ink), C(-10, -13, 7, 3, 0x452B22), C(-7, -14, 2, 2, warm),
        C(7, -13, 11, 6, ink), C(7, -13, 8, 3, 0x452B22), C(11, -14, 2, 2, warm), C(9, -15, 2, 2, warm),
        -- Deep arched muscular body with iconic golden-tan side stripe
        C(-6, -3, 22, 16, ink), C(2, 0, 19, 18, ink),
        C(-6, -3, 18, 12, 0x6E4636), C(2, 0, 15, 14, 0x6E4636), C(-3, -7, 18, 6, 0x4A2E24),
        C(-4, -1, 18, 6, 0xE6AD63, 14),
        -- Snug rounded ears placed cleanly on head
        C(7, 6, 5, 5, ink, 15), C(7, 6, 3, 3, 0xE6AD63, 15),
        C(14, 5, 5, 5, ink, -15), C(14, 5, 3, 3, 0x8F5E48, -15),
        -- Head, pale brow mask, snout, button nose, blush & determined eye
        C(11, -2, 16, 13, ink), C(11, -2, 13, 10, 0x6E4636), C(9, 2, 10, 4, 0xE6AD63, 10),
        C(16, -5, 8, 6, ink), C(16, -5, 6, 4, 0xC4956A), C(19, -4, 3, 2, ink),
        C(10, -5, 4, 2, blush), C(12, 0, 5, 6, ink), C(13, 1, 2, 2, glint),
    },

    -- Rare
    sloth = portrait { -- Heartwarming mascot sloth with cozy hugging arms, sweet eye masks & serene smile.
        -- Warm-white sticker rim (#FFFDF5)
        C(-13, 2, 11, 20, rim, -16), C(-10, 11, 12, 10, rim, 20),
        C(13, 2, 11, 20, rim, 16), C(10, 11, 12, 10, rim, -20),
        C(0, -7, 27, 22, rim), C(-7, -16, 10, 8, rim), C(7, -16, 10, 8, rim),
        C(1, 0, 25, 22, rim),
        -- Soft curved hugging tawny arms with gentle cream claws & tucked feet
        C(-13, 2, 8, 17, ink, -16), C(-10, 11, 9, 7, ink, 20),
        C(-13, 2, 5, 14, 0xA87A5C, -16), C(-10, 11, 6, 4, 0xA87A5C, 20), C(-7, 11, 3, 3, warm, 20),
        C(13, 2, 8, 17, ink, 16), C(10, 11, 9, 7, ink, -20),
        C(13, 2, 5, 14, 0xA87A5C, 16), C(10, 11, 6, 4, 0xA87A5C, -20), C(7, 11, 3, 3, warm, -20),
        C(-7, -16, 7, 5, ink), C(7, -16, 7, 5, ink),
        -- Plump warm-cocoa body with soft belly
        C(0, -7, 23, 18, ink), C(0, -7, 19, 14, 0xA87A5C), C(0, -11, 16, 6, 0x825A42),
        C(1, -9, 11, 7, 0xD9B391),
        -- Sweet big round cream face, cocoa teardrop eye masks, twin glossy eyes, smile & blush
        C(1, 0, 21, 18, ink), C(1, 0, 18, 15, 0xB88A6B), C(2, -1, 16, 12, 0xFAE2C0),
        C(-2, 0, 7, 5, 0x7A503E, 18), C(7, 0, 7, 5, 0x7A503E, -18),
        C(-1, 0, 4, 5, ink), C(0, 1, 2, 2, glint), C(7, 0, 4, 5, ink), C(8, 1, 2, 2, glint),
        C(3, -3, 3, 2, ink), R(3, -5, 5, 1, ink),
        C(-4, -3, 3, 2, blush), C(9, -3, 3, 2, blush),
    },
}
