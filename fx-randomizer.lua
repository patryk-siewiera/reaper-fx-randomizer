--[[
REAPER FX Randomizer — simple built-in UI (no external libs)

Features:
- Choose an FX on the selected track and randomize its parameters.
- Automatic FX list refresh when clicking the dropdown.
- Offline/online reset (briefly set all FX offline then back online), with randomization performed after they're back online.
- Editable comma-separated partial/exact ignore lists.
- Toggles to enable/disable partial and exact ignore lists.
- Console logging toggle.
- Randomize ONLY mode: Invert logic to only randomize parameters from an exact-match list.
- Dark Mode for the UI.
]] local VERSION = "1.0" -- Version updated

-- ===================================================================
-- ====================== USER CONFIGURATION =========================
-- ===================================================================
-- All default settings are here for easy editing.

-- Set the default UI theme. (true = dark, false = light)
local DEFAULT_DARK_MODE = true

-- Default parameter names for the "Randomize ONLY" mode (exact match).
local default_only = table.concat({"Threshold", "Dry"}, ", ")

-- Default parameter names to IGNORE (partial match).
local default_partial = table.concat({"Mix", "Volume", "Output", "Preset", "Delta", "Section", "Dry"}, ", ")

-- Default parameter names to IGNORE (exact match).
local default_exact = table.concat({"Wet", "Bypass", "Input Gain", "Delta Solo"}, ", ")

-- ===================================================================
-- ===================== END OF CONFIGURATION ========================
-- ===================================================================

-- simple math locals
local floor = math.floor
local min, max = math.min, math.max
local unpack = table.unpack or unpack

-- small helpers
local function trim(s)
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end
local function split_commas(s)
    s = s or ""
    local t = {}
    for part in s:gmatch("[^,]+") do
        part = trim(part)
        if part ~= "" then
            t[#t + 1] = part
        end
    end
    return t
end
local function table_contains_ci(t, s)
    for _, v in ipairs(t) do
        if v:lower() == s:lower() then
            return true
        end
    end
    return false
end
local function any_partial_match_ci(t, s)
    local ls = s:lower()
    for _, v in ipairs(t) do
        if v ~= "" and ls:find(v:lower(), 1, true) then
            return true
        end
    end
    return false
end

-- UI state
local ui = {
    w = 560,
    h = 480,
    font = {
        name = "Calibri",
        size = 18
    },
    track_guid = nil,
    fx_names = {},
    fx_index = 1, -- 1-based
    do_reset = false,
    log_console = false,
    use_partial = true,
    use_exact = true,
    partial_text = default_partial,
    exact_text = default_exact,
    keyboard_focus = nil,
    dark_mode = DEFAULT_DARK_MODE,
    randomize_only_mode = false,
    only_text = default_only,
    dropdown_open = false,
    dropdown_info = {}
}

-- Color palette management
local colors = {}
local function set_colors(is_dark)
    if is_dark then
        colors.bg = {0.15, 0.15, 0.17}
        colors.text = {0.9, 0.9, 0.9}
        colors.text_dim = {0.5, 0.5, 0.5}
        colors.border = {0.6, 0.6, 0.6}
        colors.button_bg = {0.3, 0.3, 0.35};
        colors.button_hover = {0.4, 0.4, 0.45}
        colors.input_bg = {0.1, 0.1, 0.1};
        colors.input_focus = {0.25, 0.25, 0.25}
        colors.check_box = {0.1, 0.1, 0.1}
        colors.combo_bg = {0.1, 0.1, 0.1};
        colors.combo_list_bg = {0.12, 0.12, 0.14};
        colors.combo_hover = {0.3, 0.4, 0.55}
    else -- light mode
        colors.bg = {0.97, 0.97, 0.97}
        colors.text = {0, 0, 0};
        colors.text_dim = {0.6, 0.6, 0.6};
        colors.border = {0, 0, 0}
        colors.button_bg = {0.75, 0.75, 0.75};
        colors.button_hover = {0.85, 0.92, 1}
        colors.input_bg = {0.95, 0.95, 0.95};
        colors.input_focus = {1, 1, 1}
        colors.check_box = {0.9, 0.9, 0.9}
        colors.combo_bg = {0.95, 0.95, 0.95};
        colors.combo_list_bg = {1, 1, 1};
        colors.combo_hover = {0.85, 0.92, 1}
    end
end

-- mouse state (per-frame)
local prev_mouse_down = false
local mouse_down_now = false
local mouse_clicked_now = false
local function mouse_clicked()
    return mouse_clicked_now
end

-- =========================
-- GFX helpers (widgets)
-- =========================
local function setfont()
    gfx.setfont(1, ui.font.name, ui.font.size)
end
local function rect(x, y, w, h)
    gfx.x, gfx.y = x, y;
    gfx.lineto(x + w, y);
    gfx.lineto(x + w, y + h);
    gfx.lineto(x, y + h);
    gfx.lineto(x, y)
end
local function fillrect(x, y, w, h)
    gfx.rect(x, y, w, h, 1)
end
local function draw_label(x, y, text)
    setfont();
    gfx.x, gfx.y = x, y;
    gfx.drawstr(text)
end
local function mouse_in(x, y, w, h)
    local mx, my = gfx.mouse_x, gfx.mouse_y;
    return mx >= x and my >= y and mx <= x + w and my <= y + h
end

local function button(x, y, w, h, label)
    local hovered = mouse_in(x, y, w, h);
    gfx.set(unpack(hovered and colors.button_hover or colors.button_bg));
    fillrect(x, y, w, h)
    gfx.set(unpack(colors.border));
    rect(x, y, w, h);
    gfx.set(unpack(colors.text));
    draw_label(x + 10, y + h / 2 - ui.font.size / 2, label)
    if hovered and mouse_clicked() then
        return true
    end
    return false
end

local function checkbox(x, y, checked, label, is_dimmed)
    local box = {
        x = x,
        y = y,
        w = 18,
        h = 18
    };
    gfx.set(unpack(colors.check_box));
    fillrect(box.x, box.y, box.w, box.h)
    gfx.set(unpack(colors.border));
    rect(box.x, box.y, box.w, box.h)
    if checked then
        gfx.set(unpack(colors.text));
        gfx.line(box.x + 3, box.y + 9, box.x + 8, box.y + 14);
        gfx.line(box.x + 8, box.y + 14, box.x + 15, box.y + 5)
    end
    gfx.set(unpack(is_dimmed and colors.text_dim or colors.text));
    draw_label(x + 26, y - 2, label)
    if mouse_in(box.x, box.y, box.w, box.h) and mouse_clicked() then
        return true
    end
    return false
end

local function input_box(id, x, y, w, h, text, is_dimmed)
    local focused = (ui.keyboard_focus == id);
    gfx.set(unpack(focused and colors.input_focus or colors.input_bg))
    fillrect(x, y, w, h);
    gfx.set(unpack(colors.border));
    rect(x, y, w, h);
    gfx.set(unpack(is_dimmed and colors.text_dim or colors.text))
    gfx.x, gfx.y = x + 6, y + 4;
    setfont();
    gfx.drawstr(text)
    if is_dimmed then
        if ui.keyboard_focus == id then
            ui.keyboard_focus = nil
        end
        return text
    end
    if mouse_in(x, y, w, h) and mouse_clicked() then
        ui.keyboard_focus = id
    elseif mouse_clicked() and not mouse_in(x, y, w, h) then
        if ui.keyboard_focus == id then
            ui.keyboard_focus = nil
        end
    end
    if focused then
        local ch = gfx.getchar();
        while ch ~= 0 do
            if ch == 27 then
                ui.keyboard_focus = nil;
                break
            elseif ch == 8 then
                text = text:sub(1, max(0, #text - 1))
            elseif ch == 13 then
                text = text .. ", "
            elseif ch >= 32 and ch <= 126 then
                text = text .. string.char(ch)
            end
            ch = gfx.getchar()
        end
    end
    return text
end

local function combo(x, y, w, item_list, idx)
    local h = 24
    if not item_list or #item_list == 0 then
        return 1
    end
    idx = max(1, min(idx or 1, #item_list))
    local label = item_list[idx] or "<none>"
    gfx.set(unpack(colors.combo_bg));
    fillrect(x, y, w, h)
    gfx.set(unpack(colors.border));
    rect(x, y, w, h)
    gfx.set(unpack(colors.text));
    draw_label(x + 8, y + 3, label)
    if mouse_in(x, y, w, h) and mouse_clicked() then
        ui.dropdown_open = not ui.dropdown_open
        if ui.dropdown_open then
            ui.dropdown_info = {
                x = x,
                y = y + h,
                w = w,
                list = item_list
            }
        end
    end
    return idx
end

local function draw_dropdown()
    local info = ui.dropdown_info
    local item_h, list_h = 22, min(10, #info.list) * 22
    gfx.set(unpack(colors.combo_list_bg));
    fillrect(info.x, info.y, info.w, list_h)
    gfx.set(unpack(colors.border));
    rect(info.x, info.y, info.w, list_h)

    for i = 1, #info.list do
        local iy = info.y + (i - 1) * item_h
        if mouse_in(info.x, iy, info.w, item_h) then
            gfx.set(unpack(colors.combo_hover));
            fillrect(info.x, iy, info.w, item_h)
            if mouse_clicked() then
                ui.fx_index = i;
                ui.dropdown_open = false
            end
        end
        gfx.set(unpack(colors.text));
        draw_label(info.x + 6, iy + 3, info.list[i])
        if i >= 10 then
            break
        end
    end

    -- Close if clicked outside
    local combo_header_y = info.y - 24
    if mouse_clicked() and not mouse_in(info.x, combo_header_y, info.w, list_h + 24) then
        ui.dropdown_open = false
    end
end

-- =========================
-- REAPER helpers & FX list
-- =========================
local function get_selected_track()
    return reaper.GetSelectedTrack(0, 0)
end
local function get_track_guid(track)
    if not track then
        return nil
    end
    local _, guid = reaper.GetSetMediaTrackInfo_String(track, "GUID", "", false);
    return guid
end
local function get_track_name(track)
    if not track then
        return "<no track>"
    end
    local ok, name = reaper.GetSetMediaTrackInfo_String(track, "P_NAME", "", false);
    if not ok or name == "" then
        local idx = reaper.GetMediaTrackInfo_Value(track, "IP_TRACKNUMBER");
        name = string.format("Track %d", floor(idx + 0.5))
    end
    return name
end

local function refresh_fx_list()
    local track = get_selected_track();
    ui.fx_names = {}
    if not track then
        return
    end
    local cnt = reaper.TrackFX_GetCount(track)
    for i = 0, cnt - 1 do
        local _, fxname = reaper.TrackFX_GetFXName(track, i, "");
        ui.fx_names[#ui.fx_names + 1] = string.format("%02d — %s", i + 1, fxname)
    end
    if #ui.fx_names == 0 then
        ui.fx_index = 1
    else
        ui.fx_index = min(ui.fx_index, #ui.fx_names)
    end
end

-- perform the randomization work (assumes FX are online)
local function perform_randomize(track, fx)
    local ok, fx_name = reaper.TrackFX_GetFXName(track, fx, "")
    if not ok then
        reaper.ShowMessageBox("FX not found.", "Error", 0);
        return
    end
    local partial, exact, only = split_commas(ui.partial_text), split_commas(ui.exact_text), split_commas(ui.only_text)
    local function silent_skip(name)
        return (name or ""):lower():find("^midi")
    end
    reaper.Undo_BeginBlock()
    local num_params = reaper.TrackFX_GetNumParams(track, fx)
    local eligible, ignored_logged, not_in_list = {}, {}, {}
    for i = 0, num_params - 1 do
        local okp, pname = reaper.TrackFX_GetParamName(track, fx, i, "")
        if okp and pname and not silent_skip(pname) then
            if ui.randomize_only_mode then
                if table_contains_ci(only, pname) then
                    eligible[#eligible + 1] = {
                        idx = i,
                        name = pname
                    }
                else
                    not_in_list[#not_in_list + 1] = pname
                end
            else
                if (ui.use_exact and table_contains_ci(exact, pname)) or
                    (ui.use_partial and any_partial_match_ci(partial, pname)) then
                    ignored_logged[#ignored_logged + 1] = pname
                else
                    eligible[#eligible + 1] = {
                        idx = i,
                        name = pname
                    }
                end
            end
        end
    end
    if ui.log_console then
        reaper.ClearConsole();
        local mode_msg = ui.randomize_only_mode and "from 'Only' list" or ""
        reaper.ShowConsoleMsg(string.format("Randomizing %d params in: %s %s\n\n", #eligible, fx_name, mode_msg))
    end
    for _, p in ipairs(eligible) do
        local v = math.random();
        reaper.TrackFX_SetParam(track, fx, p.idx, v)
        if ui.log_console then
            reaper.ShowConsoleMsg(string.format("✓ %s = %.2f\n", p.name, v))
        end
    end
    if ui.log_console then
        local ignored, title = ui.randomize_only_mode and not_in_list or ignored_logged
        if #ignored > 0 then
            title = ui.randomize_only_mode and "\nNot in 'Only' list:\n" or "\nIgnored parameters:\n"
            reaper.ShowConsoleMsg(title)
            for _, name in ipairs(ignored) do
                reaper.ShowConsoleMsg("- " .. name .. "\n")
            end
        end
    end
    reaper.TrackList_AdjustWindows(false);
    reaper.UpdateArrange();
    reaper.Undo_EndBlock("Randomize FX params (UI)", -1)
end

-- top-level called when user clicks Randomize Now
local function randomize_params()
    local track = get_selected_track()
    if not track then
        reaper.ShowMessageBox("No track selected.", "Error", 0);
        return
    end
    local fx_count = reaper.TrackFX_GetCount(track)
    if fx_count == 0 then
        reaper.ShowMessageBox("No FX on selected track.", "Info", 0);
        return
    end
    if #ui.fx_names == 0 then
        refresh_fx_list()
    end
    if #ui.fx_names == 0 then
        reaper.ShowMessageBox("No FX found on the selected track.", "Info", 0);
        return
    end
    ui.fx_index = max(1, min(ui.fx_index, #ui.fx_names));
    local fx = (ui.fx_index - 1)
    if ui.do_reset then
        for f = 0, fx_count - 1 do
            reaper.TrackFX_SetOffline(track, f, true)
        end
        reaper.defer(function()
            for f = 0, fx_count - 1 do
                reaper.TrackFX_SetOffline(track, f, false)
            end
            reaper.TrackList_AdjustWindows(false);
            reaper.UpdateArrange();
            perform_randomize(track, fx)
        end)
    else
        perform_randomize(track, fx)
    end
end

-- =========================
-- Main UI loop
-- =========================
local function init()
    gfx.init("fx-randomizer  v" .. VERSION, ui.w, ui.h, 0);
    setfont();
    math.randomseed(os.time())
    refresh_fx_list();
    local tr = get_selected_track();
    ui.track_guid = get_track_guid(tr)
    if ui.log_console then
        reaper.ShowConsoleMsg("FX Randomizer UI v" .. VERSION .. " started\n")
    end
    prev_mouse_down = (gfx.mouse_cap % 2 == 1)
end

local function update_track_watch()
    local tr = get_selected_track();
    local guid = get_track_guid(tr)
    if guid ~= ui.track_guid then
        ui.track_guid = guid;
        refresh_fx_list()
    end
end

local function loop()
    mouse_down_now = (gfx.mouse_cap % 2 == 1)
    mouse_clicked_now = (not prev_mouse_down) and mouse_down_now
    set_colors(ui.dark_mode) -- Set colors each frame
    update_track_watch()
    gfx.set(unpack(colors.bg));
    gfx.rect(0, 0, gfx.w, gfx.h, 1)
    gfx.set(unpack(colors.text))
    if checkbox(gfx.w - 140, 14, ui.dark_mode, "Dark Mode") then
        ui.dark_mode = not ui.dark_mode
    end
    draw_label(16, 14, "Selected track: " .. get_track_name(get_selected_track()))
    draw_label(16, 48, "FX to randomize:")

    local combo_x, combo_y, combo_w, combo_h = 160, 44, 360, 24
    if mouse_in(combo_x, combo_y, combo_w, combo_h) and mouse_clicked() then
        refresh_fx_list()
    end

    local fx_list = (#ui.fx_names > 0) and ui.fx_names or {"<none>"}
    local max_idx = (#ui.fx_names > 0) and #ui.fx_names or 1
    ui.fx_index = combo(combo_x, combo_y, combo_w, fx_list, max(1, min(ui.fx_index or 1, max_idx)))

    local y = 90
    if checkbox(16, y, ui.do_reset, "Offline/Online reset before randomize") then
        ui.do_reset = not ui.do_reset
    end
    y = y + 32
    if checkbox(16, y, ui.log_console, "Log details to Console") then
        ui.log_console = not ui.log_console
    end
    y = y + 44
    if checkbox(16, y, ui.randomize_only_mode, "Randomize ONLY these (exact match, comma-separated):") then
        ui.randomize_only_mode = not ui.randomize_only_mode
    end
    ui.only_text = input_box("only", 16, y + 24, gfx.w - 32, 28, ui.only_text, false)
    local ignore_mode_dimmed = ui.randomize_only_mode
    y = y + 62
    if checkbox(16, y, ui.use_partial, "Partial-match ignore (comma-separated):", ignore_mode_dimmed) then
        if not ignore_mode_dimmed then
            ui.use_partial = not ui.use_partial
        end
    end
    ui.partial_text = input_box("partial", 16, y + 24, gfx.w - 32, 28, ui.partial_text, ignore_mode_dimmed)
    y = y + 62
    if checkbox(16, y, ui.use_exact, "Exact-match ignore (comma-separated):", ignore_mode_dimmed) then
        if not ignore_mode_dimmed then
            ui.use_exact = not ui.use_exact
        end
    end
    ui.exact_text = input_box("exact", 16, y + 24, gfx.w - 32, 28, ui.exact_text, ignore_mode_dimmed)

    if button(gfx.w - 200, gfx.h - 50, 180, 32, "Randomize Now") then
        randomize_params()
    end

    if ui.dropdown_open then
        draw_dropdown()
    end

    prev_mouse_down = mouse_down_now
    local ch = gfx.getchar()
    if ch == 27 or ch == -1 then
        return
    end
    reaper.defer(loop)
end

-- start
init()
loop()