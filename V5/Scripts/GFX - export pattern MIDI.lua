-- @description GFX - export pattern MIDI (a GFX drum pattern to a MIDI item)
-- @author GardenFX
-- by JGWizrad / Garden FX (GFX)
-- @version 1.1

local GMEM = "GFX_Export"
local SECTION = "GFX_Export_pattern"
local BAR_CHOICES = { 1, 2, 4, 8, 16 }

reaper.gmem_attach(GMEM)

local function get_bars()
  local b = tonumber(reaper.GetExtState(SECTION, "bars")) or 4
  for _, v in ipairs(BAR_CHOICES) do if v == b then return b end end
  return 4
end
local bars_pick = get_bars()

local function unit_name()
  local s = ""
  for i = 10, 72 do
    local c = math.floor(reaper.gmem_read(i) + 0.5)
    if c <= 0 or c > 255 then break end
    s = s .. string.char(c)
  end
  return s
end

local function has_unit(track, name)
  if name == "" then return false end
  local lname = name:lower()
  for fx = 0, reaper.TrackFX_GetCount(track) - 1 do
    local _, fxn = reaper.TrackFX_GetFXName(track, fx, "")
    if fxn:lower():find(lname, 1, true) then return true end
  end
  return false
end

local function target_track(name)
  local sel = reaper.GetSelectedTrack(0, 0)
  if sel and has_unit(sel, name) then return sel end
  for i = 0, reaper.CountTracks(0) - 1 do
    local tr = reaper.GetTrack(0, i)
    if has_unit(tr, name) then return tr end
  end
  return sel
end

local last = { msg = "WAITING", bars = 0, notes = 0, track = "", unit = "" }

local function export()
  if math.floor(reaper.gmem_read(2) + 0.5) ~= 1 then last.msg = "NO PATTERN YET"; return end
  local loop_qn = reaper.gmem_read(3)
  local bar_qn = reaper.gmem_read(4)
  local n = math.floor(reaper.gmem_read(5) + 0.5)
  if loop_qn <= 0 or bar_qn <= 0 then last.msg = "NO PATTERN YET"; return end
  local name = unit_name()
  local track = target_track(name)
  if not track then last.msg = "ADD A TRACK"; return end

  local want = math.floor(reaper.gmem_read(6) + 0.5)
  local bars = (want >= 1 and want <= 64) and want or bars_pick
  local total = bars * bar_qn
  reaper.Undo_BeginBlock()
  local pos = reaper.GetCursorPosition()
  local qn0 = reaper.TimeMap2_timeToQN(0, pos)
  local item = reaper.CreateNewMIDIItemInProj(track, pos, reaper.TimeMap2_QNToTime(0, qn0 + total), false)
  local take = reaper.GetActiveTake(item)
  reaper.GetSetMediaItemTakeInfo_String(take, "P_NAME", (name ~= "" and name .. " " or "") .. "pattern", true)

  local notes = 0
  local k = 0
  while k * loop_qn < total - 0.000001 do
    for i = 0, n - 1 do
      local o = 100 + i * 5
      local q = reaper.gmem_read(o) + k * loop_qn
      if q < total - 0.000001 then
        local len = math.min(reaper.gmem_read(o + 1), total - q)
        local p1 = reaper.MIDI_GetPPQPosFromProjQN(take, qn0 + q)
        local p2 = reaper.MIDI_GetPPQPosFromProjQN(take, qn0 + q + len)
        if p2 <= p1 then p2 = p1 + 1 end
        local ch = math.floor(reaper.gmem_read(o + 2) + 0.5)
        local nt = math.floor(reaper.gmem_read(o + 3) + 0.5)
        local vel = math.floor(reaper.gmem_read(o + 4) + 0.5)
        reaper.MIDI_InsertNote(take, false, false, p1, p2, ch, nt, vel, true)
        notes = notes + 1
      end
    end
    k = k + 1
  end
  reaper.MIDI_Sort(take)
  reaper.UpdateArrange()
  reaper.Undo_EndBlock("GFX: export pattern MIDI", -1)
  local _, tn = reaper.GetTrackName(track)
  last.msg, last.bars, last.notes, last.track, last.unit = "EXPORTED", bars, notes, tn, name
end

local K = { s = 1, ox = 0, oy = 0, down = false, was = false, clicked = false, held = nil }

local function col(c, a)
  gfx.set(((c >> 16) & 255) / 255, ((c >> 8) & 255) / 255, (c & 255) / 255, a or 1)
end
local function mul(c, f)
  local r = math.min(255, math.floor(((c >> 16) & 255) * f))
  local g = math.min(255, math.floor(((c >> 8) & 255) * f))
  local b = math.min(255, math.floor((c & 255) * f))
  return (r << 16) | (g << 8) | b
end
local function X(v) return K.ox + v * K.s end
local function Y(v) return K.oy + v * K.s end
local function S(v) return v * K.s end

local function rr(x, y, w, h, r, c, a)
  col(c, a)
  x, y, w, h, r = X(x), Y(y), S(w), S(h), math.max(1, S(r))
  r = math.min(r, w / 2, h / 2)
  local yy = math.floor(y)
  local y1 = math.floor(y + h + 0.5)
  while yy < y1 do
    local d = 0
    local cy = yy + 0.5
    if cy < y + r then local t = y + r - cy; d = r - math.sqrt(math.max(0, r * r - t * t))
    elseif cy > y + h - r then local t = cy - (y + h - r); d = r - math.sqrt(math.max(0, r * r - t * t)) end
    gfx.rect(math.floor(x + d + 0.5), yy, math.floor(w - 2 * d + 0.5), 1, 1)
    yy = yy + 1
  end
end

local FONT = 'Trebuchet MS'
local MONO = 'Courier New'
local function font(slot, face, size, bold) gfx.setfont(slot, face, math.max(6, math.floor(S(size) + 0.5)), bold and string.byte('b') or 0) end
local function text(x, y, s, c, align, a)
  col(c, a)
  local w = gfx.measurestr(s)
  gfx.x = X(x) - (align == 1 and w / 2 or align == 2 and w or 0); gfx.y = Y(y)
  gfx.drawstr(s)
end

local function mouse_frame()
  K.mx, K.my = (gfx.mouse_x - K.ox) / K.s, (gfx.mouse_y - K.oy) / K.s
  K.was, K.down = K.down, (gfx.mouse_cap & 1) == 1
  K.pressed = K.down and not K.was
  K.released = K.was and not K.down
  if not K.down and not K.released then K.held = nil end
end
local function over(x, y, w, h) return K.mx >= x and K.mx < x + w and K.my >= y and K.my < y + h end

local function key(id, label, x, y, w, h, bg, fg, lit)
  local hov = over(x, y, w, h)
  if hov and K.pressed then K.held = id end
  local dn = K.held == id and K.down and hov
  local dy = dn and 2 or 0
  rr(x + 1, y + 3, w, h, 7, 0x000000, 0.33)
  rr(x, y + dy, w, h, 7, mul(bg, 0.72))
  rr(x + 2, y + dy + 1, w - 4, h - 5, 6, hov and mul(bg, 1.08) or bg)
  gfx.setfont(2)
  local _, th = gfx.measurestr(label)
  text(x + w / 2, y + dy + (h - 4) / 2 - th / K.s / 2, label, fg, 1)
  if lit ~= nil then
    if lit then col(0xFF5A2A) else col(0x000000, 0.2) end
    gfx.circle(X(x + w - 8), Y(y + dy + 7), S(3), 1, 1)
  end
  if K.remote == id then K.remote = nil; return true end
  local hit = K.released and K.held == id and hov
  if hit and K.pick and id ~= 'gfx_key' then K.pick = false; K.make(id, label); return false end
  return hit
end

local function fonts()
  if K.fs == K.s then return end
  K.fs = K.s
  font(2, FONT, 15, true)
  font(4, FONT, 13, true)
  font(5, FONT, 19, true)
  font(6, MONO, 34, true)
  font(7, MONO, 19, true)
  font(8, MONO, 14, true)
end

local KEY_NAME, KEY_EXT = 'GFX Export', SECTION
local KEY_FILE = GFX_MAIN or select(2, reaper.get_action_context())
local key_session = false
local function key_poll()
  if key_session and reaper.PromptForAction(0, 0, 0) ~= 0 then
    reaper.PromptForAction(-1, 0, 0); key_session = false
  end
end
function K.make(id, label)
  local dir = KEY_FILE:match('^(.*)[/\\]') .. '/GFX shortcuts'
  reaper.RecursiveCreateDirectory(dir, 0)
  local nice = ((K.names and K.names[id]) or label):gsub('#', 'sharp'):gsub('=', 'equals'):gsub('/', '-')
  nice = nice:gsub('[^%w%+%- ]', '')
  local path = dir .. '/' .. KEY_NAME .. ' - ' .. nice .. '.lua'
  local f = io.open(path, 'w')
  if not f then return end
  f:write(string.format('GFX_MAIN = %q\n'
    .. 'if not reaper.file_exists(GFX_MAIN) then\n'
    .. '  local want = GFX_MAIN:match("([^/\\\\]+)$")\n'
    .. '  local function look(d, n)\n'
    .. '    if reaper.file_exists(d .. "/" .. want) then return d .. "/" .. want end\n'
    .. '    if n == 0 then return end\n'
    .. '    local i = 0\n'
    .. '    while true do\n'
    .. '      local s = reaper.EnumerateSubdirectories(d, i)\n'
    .. '      if not s or s == "" then return end\n'
    .. '      local p = look(d .. "/" .. s, n - 1)\n'
    .. '      if p then return p end\n'
    .. '      i = i + 1\n'
    .. '    end\n'
    .. '  end\n'
    .. '  GFX_MAIN = look(reaper.GetResourcePath() .. "/Scripts", 4) or GFX_MAIN\n'
    .. 'end\n'
    .. 'reaper.SetExtState(%q, "remote", %q, false)\ndofile(GFX_MAIN)\n', KEY_FILE, KEY_EXT, id))
  f:close()
  local cmd = reaper.AddRemoveReaScript(true, 0, path, true)
  if cmd ~= 0 and reaper.PromptForAction then
    if key_session then reaper.PromptForAction(-1, 0, 0) end
    reaper.PromptForAction(1, cmd, 0); key_session = true
  else
    reaper.Main_OnCommand(40605, 0)
  end
end
function K.remote_start(headless)
  local id = reaper.GetExtState(KEY_EXT, 'remote')
  if id == '' then return false end
  reaper.SetExtState(KEY_EXT, 'remote', '', false)
  if reaper.GetExtState(KEY_EXT, 'running') == '1' then reaper.SetExtState(KEY_EXT, 'press', id, false); return true end
  if headless[id] then headless[id](); return true end
  K.remote = id
  return false
end
function K.remote_poll()
  local id = reaper.GetExtState(KEY_EXT, 'press')
  if id ~= '' then reaper.SetExtState(KEY_EXT, 'press', '', false); K.remote = id end
end

local FACE = 0xF2D2C9
local function case(DW, DH, title, sub)
  col(FACE); gfx.rect(0, 0, gfx.w, gfx.h, 1)
  K.s = math.max(0.5, math.min(gfx.w / DW, gfx.h / DH))
  K.ox, K.oy = math.floor((gfx.w - DW * K.s) / 2), math.floor((gfx.h - DH * K.s) / 2)
  fonts()
  col(mul(FACE, 0.8)); gfx.rect(0, gfx.h - S(3), gfx.w, S(3), 1); gfx.rect(gfx.w - S(3), 0, S(3), gfx.h - S(3), 1)
  local x0, w0 = 16, DW - 32
  gfx.setfont(4); text(x0, 12, 'GFX', 0x3B3B3F)
  gfx.setfont(5); text(x0, 28, title, 0xC0392B)
  local tw = gfx.measurestr(title) / K.s
  gfx.setfont(4); text(x0 + tw + 10, 33, sub, 0x3B3B3F)
  local sx = x0 + w0 - 84
  rr(sx, 10, 84, 34, 3, 0x3A2A1E)
  col(0x5A4636); for i = 1, 2 do gfx.rect(X(sx + i * 28), Y(12), math.max(1, S(1)), S(30), 1) end
  if key('gfx_key', K.pick and 'PICK' or 'KEY', sx - 60, 11, 52, 32, 0x6F6F76, 0xF4F1E8, K.pick) then
    if K.key_default then K.make(K.key_default, K.key_default) else K.pick = not K.pick end
  end
  key_poll()
end

local function lcd(x, y, w, h)
  rr(x, y, w, h, 8, 0x2A2A2C)
  rr(x + 8, y + 8, w - 16, h - 16, 3, 0x9FAE8C)
end
local function lcd_text(slot, x, y, s, cells)
  gfx.setfont(slot)
  text(x, y, string.rep('8', cells), 0x1C2416, 0, 0.06)
  text(x, y, s, 0x1C2416)
end

local DW, DH = 440, 350
local shown, running = false, true
K.names = { again = 'Export again', b1 = '1 bar', b2 = '2 bars', b4 = '4 bars', b8 = '8 bars', b16 = '16 bars' }

local function draw()
  case(DW, DH, 'PATTERN', 'MIDI EXPORT')
  local x0, w0 = 16, DW - 32
  local ly, lh = 56, 114
  lcd(x0, ly, w0, lh)
  if last.bars > 0 then
    lcd_text(6, x0 + 18, ly + 12, string.format('%d BAR%s', last.bars, last.bars > 1 and 'S' or ''), 14)
    local s = string.format('%d NOTES ON %s', last.notes, last.track:upper())
    if #s > 26 then s = s:sub(1, 25) .. '.' end
    lcd_text(7, x0 + 18, ly + 54, s, 26)
  else
    lcd_text(6, x0 + 18, ly + 12, 'READY', 14)
    lcd_text(7, x0 + 18, ly + 54, 'PRESS EXPORT ON A UNIT', 26)
  end
  gfx.setfont(8)
  text(x0 + 18, ly + 84, 'LISTENING', 0x1C2416)
  text(x0 + w0 - 18, ly + 84, last.msg, 0x1C2416, 2)
  local on = math.floor(reaper.time_precise() * 1.5) % 2 == 0
  col(on and 0xC0392B or 0x1C2416, on and 1 or 0.15)
  gfx.circle(X(x0 + 112), Y(ly + 91), S(4), 1, 1)

  local y = ly + lh + 14
  gfx.setfont(4); text(x0, y + 12, 'BARS', mul(FACE, 0.45))
  local bx, bw, bg = x0 + 56, 58, 8
  for i, v in ipairs(BAR_CHOICES) do
    local sel = v == bars_pick
    if key('b' .. v, tostring(v), bx + (i - 1) * (bw + bg), y, bw, 40, sel and 0xE48A2A or 0x6F6F76, sel and 0x1E1E1E or 0xF4F1E8) then
      bars_pick = v; reaper.SetExtState(SECTION, "bars", tostring(v), true)
    end
  end

  local yk, kh, gap = y + 56, 44, 8
  local u = (w0 - gap) / 2
  if key('again', 'EXPORT AGAIN', x0, yk, u, kh, 0xE48A2A, 0x1E1E1E) then export() end
  if key('stop', 'STOP', x0 + u + gap, yk, u, kh, 0xC8452E, 0xF4F1E8) then running = false end
  gfx.setfont(4)
  text(x0, yk + kh + 14, 'Close this window and it keeps listening; run the', mul(FACE, 0.58))
  text(x0, yk + kh + 32, 'script again to bring it back. STOP ends it.', mul(FACE, 0.58))
end

local function open_window()
  gfx.ext_retina = 1
  gfx.init("GFX - export pattern MIDI", DW, DH, tonumber(reaper.GetExtState(SECTION, "dock")) or 0)
  shown = true
end

local function set_bars(v) return function() bars_pick = v; reaper.SetExtState(SECTION, "bars", tostring(v), true) end end
if K.remote_start({ again = function() export() end, stop = function() end,
  b1 = set_bars(1), b2 = set_bars(2), b4 = set_bars(4), b8 = set_bars(8), b16 = set_bars(16) }) then return end

if reaper.GetExtState(SECTION, "running") == "1" then
  reaper.SetExtState(SECTION, "show", "1", false)
  return
end
reaper.SetExtState(SECTION, "running", "1", false)

local _, _, sec, cmd = reaper.get_action_context()
reaper.SetToggleCommandState(sec, cmd, 1)
reaper.RefreshToolbar2(sec, cmd)
reaper.atexit(function()
  if shown then reaper.SetExtState(SECTION, "dock", tostring(gfx.dock(-1)), true); gfx.quit() end
  reaper.SetExtState(SECTION, "running", "0", false)
  reaper.SetToggleCommandState(sec, cmd, 0)
  reaper.RefreshToolbar2(sec, cmd)
end)

local function loop()
  if reaper.gmem_read(1) == 1 then
    reaper.gmem_write(1, 0)
    export()
  end
  K.remote_poll()
  if reaper.GetExtState(SECTION, "show") == "1" or (K.remote and not shown) then
    reaper.SetExtState(SECTION, "show", "0", false)
    if not shown then open_window() end
  end
  if shown then
    local c = gfx.getchar()
    if c < 0 then
      reaper.SetExtState(SECTION, "dock", tostring(gfx.dock(-1)), true)
      gfx.quit(); shown = false
    else
      mouse_frame()
      draw()
      gfx.update()
    end
  end
  if running then reaper.defer(loop) end
end
open_window()
loop()
