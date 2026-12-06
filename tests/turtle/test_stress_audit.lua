local argv, output, lines = arg, print, {}
local versions = {["Lua 5.3"] = "lua5.4", ["Lua 5.4"] = "lua5.3"}
local other = assert(versions[_VERSION], "expected Lua 5.3 or Lua 5.4")

-- Exercise the CLI dispatcher with the same arguments on both runtimes.
-- Loading the chunk avoids relying on io.popen, which Fengari does not provide.
arg = {[0] = "scripts/play-turtle.lua", "--audit", "16"}
print = function(line) lines[#lines + 1] = line end
local ok, reason = pcall(dofile, arg[0])
arg, print = argv, output
assert(ok, reason)

local report = table.concat(lines, "\n")
assert(report:match("^Arena runs=16 "), report)
for _, style in ipairs({"balanced", "summon", "scaling", "snipe"}) do
    assert(report:match("\n" .. style .. " wins=[0-4]/4\n"), report)
end
for _, sample in ipairs({"arena", "all"}) do
    local fights, maximum, average = report:match("\n" .. sample .. " battles=(%d+) max_ms=([%d.]+) avg_ms=([%d.]+)")
    assert(fights and tonumber(fights) >= 16 and tonumber(maximum) < 50
        and tonumber(average) <= tonumber(maximum), report)
end
local fuses, actions, hash = report:match("\nAudit rooms=8 nodes=106/106 fuses=(%d+) actions=(%d+) illegal=0 digest=(%x+)$")
assert(fuses and tonumber(fuses) == 0 and tonumber(actions) > 0 and #hash == 8, report)

if arg[1] == "--compare" then
    assert(_VERSION == arg[2], "unexpected comparison runtime")
    assert(hash == arg[3], ("%s determinism mismatch: %s ~= %s"):format(_VERSION, hash, tostring(arg[3])))
else
    assert(#arg == 0, "unexpected test arguments")
    local target = other:gsub("^lua", "Lua ")
    local passed, kind, code = os.execute(('%s tests/turtle/test_stress_audit.lua --compare "%s" %s')
        :format(other, target, hash))
    assert(passed, ("%s comparison failed (%s %s)"):format(other, tostring(kind), tostring(code)))
end
print(report)
print(_VERSION .. " audit passed, digest=" .. hash)
