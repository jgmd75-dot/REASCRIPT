-- @description GFX Rack - export unit (the CLOSED face of GFX Rack as its own plug-in)
-- @author GardenFX
-- by JGWizrad / Garden FX (GFX)
-- @version 1.0

local GMEM = "GFXRack"
local RACK = "gfx-lab-rack.jsfx"

reaper.gmem_attach(GMEM)

local function find_rack(dir, depth)
  local i = 0
  while true do
    local f = reaper.EnumerateFiles(dir, i)
    if not f then break end
    if f:lower() == RACK then return dir end
    i = i + 1
  end
  if depth > 4 then return nil end
  i = 0
  while true do
    local d = reaper.EnumerateSubdirectories(dir, i)
    if not d then break end
    local r = find_rack(dir .. "/" .. d, depth + 1)
    if r then return r end
    i = i + 1
  end
  return nil
end

local function slug(s)
  local t = s:lower():gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
  if t == "" then t = "unit" end
  return t
end

local function num(v)
  local s = string.format("%.6f", v):gsub("0+$", ""):gsub("%.$", "")
  if s == "-0" then s = "0" end
  return s
end

local function main()
  if reaper.gmem_read(1) ~= 1 or reaper.gmem_read(0) < 1 then
    reaper.MB("Nothing to export yet.\n\nOpen GFX Rack, go to the CLOSE page, set the face, then click EXPORT. Then run this action again.", "GFX Rack - export unit", 0)
    return
  end
  local nlen = math.floor(reaper.gmem_read(14) + 0.5)
  local name = ""
  for i = 0, nlen - 1 do name = name .. string.char(math.floor(reaper.gmem_read(15 + i) + 0.5)) end
  if name == "" then name = "My Rack" end

  local ok, got = reaper.GetUserInputs("GFX Rack - export unit", 1, "Name of the new unit:,extrawidth=160", name)
  if not ok then return end
  got = got:gsub("[%c\"<>{}]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if got ~= "" then name = got end

  local root = reaper.GetResourcePath() .. "/Effects"
  local dir = find_rack(root, 0)
  if not dir then
    reaper.MB("Could not find " .. RACK .. " in the REAPER Effects folder.\n\nInstall GFX Rack first.", "GFX Rack - export unit", 0)
    return
  end
  local fh = io.open(dir .. "/" .. RACK, "r")
  if not fh then reaper.MB("Could not read " .. RACK .. ".", "GFX Rack - export unit", 0) return end
  local src = fh:read("*a")
  fh:close()

  local vals = {}
  local cnt = math.floor(reaper.gmem_read(99) + 0.5)
  for i = 1, cnt do vals[i] = reaper.gmem_read(100 + i) end

  local look = math.floor(reaper.gmem_read(2) + 0.5)
  local pal = math.floor(reaper.gmem_read(3) + 0.5)
  local nf = math.floor(reaper.gmem_read(4) + 0.5)
  local uh = math.floor(reaper.gmem_read(11) + 0.5)
  local face = {}
  for i = 0, 5 do face[#face + 1] = string.format("60320[%d] = %d;", i, i < nf and math.floor(reaper.gmem_read(5 + i) + 0.5) or 0) end

  local out = {}
  for raw in (src .. "\n"):gmatch("([^\n]*)\n") do
    local line = raw
    local n, pre, rest = line:match("^slider(%d+):([%a_][%w_]*=)[%-%d%.]+(<.*)$")
    if not n then
      n, rest = line:match("^slider(%d+):[%-%d%.]+(<.*)$")
      pre = ""
    end
    if line:match("^desc:") then
      line = "desc:" .. name .. " [rack unit] (GFX Lab)"
    elseif line:match("^options:gmem") then
      line = nil
    elseif n and vals[tonumber(n)] then
      local k = tonumber(n)
      if k == 84 then
        line = "slider" .. n .. ":" .. pre .. "0" .. rest
      else
        line = "slider" .. n .. ":" .. pre .. num(vals[k]) .. rest
      end
    elseif line:match("^@gfx 1240 660") then
      line = "@gfx 900 " .. uh
    elseif line:match("ui_dflt = 1;%s*$") and line:match("^!ui_dflt") then
      line = line .. "\ngr_unit = 1; gr_uw = 900; gr_uh = " .. uh .. "; gr_started = 1; gr_page = 3; gr_fmode = 1;" ..
        " gr_look = " .. look .. "; gr_pal = " .. pal .. "; " .. table.concat(face, " ") ..
        ' #gr_name = "' .. name .. '";'
    end
    if line then out[#out + 1] = line end
  end

  local file = "gfx-rack-unit-" .. slug(name) .. ".jsfx"
  local path = dir .. "/" .. file
  local test = io.open(path, "r")
  if test then
    test:close()
    if reaper.MB(file .. " is already there.\n\nReplace it?", "GFX Rack - export unit", 4) ~= 6 then return end
  end
  local w = io.open(path, "w")
  if not w then reaper.MB("Could not write " .. path, "GFX Rack - export unit", 0) return end
  w:write(table.concat(out, "\n"))
  w:close()
  reaper.MB("Saved: " .. path .. "\n\nIn the FX browser press F5 (refresh), then look for:\n" .. name .. " [rack unit] (GFX Lab)", "GFX Rack - export unit", 0)
end

main()
