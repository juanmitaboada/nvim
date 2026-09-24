-- ~/.config/nvim/lua/commands/complexity.lua
--
-- Per-function complexity grade (A..F) in the sign column, colour-coded.
--
-- Backends (one per filetype):
--   python  -> complexipy (cognitive complexity: penalises nesting, which is
--              what makes a function hard to read)
--   c / cpp -> lizard     (cyclomatic complexity)
--
-- Design:
--   - Async (vim.system); the editor never blocks.
--   - Analyses the BUFFER contents (sent on stdin), not the file on disk.
--   - Both tools are driven through their Python API with a tiny inline
--     script, because complexipy's CLI output carries no line numbers.
--     The interpreter is the one living next to the tool's executable
--     (project venv, Mason or pipx), so no path is hard-coded.
--   - Signs are plain extmarks in their own namespace, NOT diagnostics:
--     they do not pollute ]d / [d, the echo line or the quickfix list.
--   - Lowest sign priority: gitsigns and diagnostics win the single
--     sign slot on the same line (signcolumn = "yes").
--   - Runs on FileType (buffer opened) and BufWritePost. Between saves
--     the extmarks follow the text as it moves.
--   - :ComplexityToggle turns the whole feature on/off for the session.
--
-- This module is loaded explicitly from init.lua with
-- `require("commands.complexity")`. Lazy.nvim does not scan this directory.

local proj = require("lib.python_project")

-- Exit code the inline scripts use for "source does not parse": keep the
-- previous signs instead of wiping them while the code is mid-edit.
local PARSE_ERROR = 2

-- Lower than gitsigns (6) and vim.diagnostic (10): a complexity grade is
-- the least urgent thing to show on a line.
local SIGN_PRIORITY = 5

-- Lowest grade that gets a sign. "A" says nothing actionable, so it is
-- hidden; "B" stays as the early warning before a function drifts to C.
-- Single-letter grades compare correctly as strings ("A" < "B" < ... "F").
local MIN_GRADE = "B"

-- Upper bound (inclusive) -> grade. Cognitive cut-offs centre C on 15,
-- the default threshold of complexipy and SonarSource.
local COGNITIVE_GRADES = {
    { 5, "A" }, { 10, "B" }, { 15, "C" }, { 25, "D" }, { math.huge, "F" },
}

-- Same cut-offs radon uses for cyclomatic complexity.
local CYCLOMATIC_GRADES = {
    { 5, "A" }, { 10, "B" }, { 20, "C" }, { 30, "D" }, { 40, "E" }, { math.huge, "F" },
}

-- Inline scripts: read source on stdin, print JSON [[line, score], ...].
-- Long-bracket level 2 because the Python code itself contains "]]".
local COMPLEXIPY_SCRIPT = [==[
import json, sys
from complexipy import code_complexity
try:
    result = code_complexity(sys.stdin.read())
except ValueError:
    sys.exit(2)
print(json.dumps([[f.line_start, f.complexity] for f in result.functions]))
]==]

-- lizard picks the language from the file extension, so argv[1] carries a
-- synthetic name matching the buffer's filetype.
local LIZARD_SCRIPT = [==[
import json, sys
from lizard import analyze_file
result = analyze_file.analyze_source_code(sys.argv[1], sys.stdin.read())
print(json.dumps([[f.start_line, f.cyclomatic_complexity] for f in result.function_list]))
]==]

---@class ComplexityBackend
---@field tool string       executable / pipx package name
---@field script string     inline Python script
---@field source_name string synthetic file name passed as argv[1]
---@field grades table      list of { upper_bound, grade }

---@type table<string, ComplexityBackend>
local BACKENDS = {
    python = { tool = "complexipy", script = COMPLEXIPY_SCRIPT, source_name = "buffer.py", grades = COGNITIVE_GRADES },
    c      = { tool = "lizard", script = LIZARD_SCRIPT, source_name = "buffer.c", grades = CYCLOMATIC_GRADES },
    cpp    = { tool = "lizard", script = LIZARD_SCRIPT, source_name = "buffer.cpp", grades = CYCLOMATIC_GRADES },
}

local ns = vim.api.nvim_create_namespace("complexity")
local enabled = true
local notified = {} ---@type table<string, boolean> one notice per key per session
local generation = {} ---@type table<integer, integer> drops stale job results

-- ============================================================
-- Highlights. Re-applied on ColorScheme because :colorscheme runs
-- :hi clear, which wipes groups defined before it (init.lua sets the
-- colorscheme after requiring this module). `default` lets a theme or
-- the user override them.
-- ============================================================
local function define_highlights()
    local links = {
        A = "DiagnosticOk", B = "DiagnosticOk",
        C = "DiagnosticWarn", D = "DiagnosticWarn",
        E = "DiagnosticError", F = "DiagnosticError",
    }
    for grade, target in pairs(links) do
        vim.api.nvim_set_hl(0, "Complexity" .. grade, { link = target, default = true })
    end
end

---@param key string
---@param msg string
---@param level integer
local function notify_once(key, msg, level)
    if notified[key] then
        return
    end
    notified[key] = true
    vim.notify(msg, level)
end

---@param score number
---@param grades table
---@return string
local function grade_for(score, grades)
    for _, entry in ipairs(grades) do
        if score <= entry[1] then
            return entry[2]
        end
    end
    return grades[#grades][2]
end

-- ============================================================
-- Find the Python interpreter that can import `tool`: resolve the tool's
-- executable, follow symlinks (pipx exposes ~/.local/bin/<tool> as a
-- symlink into its venv) and take the `python` sitting next to it.
-- Must run with the target buffer current: find_project_bin() walks up
-- from the current buffer's directory.
-- ============================================================
---@param tool string
---@return string|nil
local function resolve_python(tool)
    -- venv (env/.venv/venv) -> Mason -> bare name resolved through $PATH
    local exe = vim.fn.exepath(proj.find_project_bin(tool))
    if exe == "" then
        -- A GUI-launched nvim may not have pipx's bin dir on $PATH.
        local pipx_bin = vim.env.PIPX_BIN_DIR or (vim.uv.os_homedir() .. "/.local/bin")
        exe = vim.fn.exepath(pipx_bin .. "/" .. tool)
    end
    if exe == "" then
        return nil
    end
    local real = vim.uv.fs_realpath(exe)
    if not real then
        return nil
    end
    local python = vim.fs.dirname(real) .. "/python"
    if vim.fn.executable(python) ~= 1 then
        return nil
    end
    return python
end

---@param bufnr integer
---@return string
local function buffer_text(bufnr)
    return table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n") .. "\n"
end

---@param bufnr integer
local function clear(bufnr)
    if vim.api.nvim_buf_is_valid(bufnr) then
        vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
    end
end

---@param bufnr integer
---@param backend ComplexityBackend
---@param entries table list of { line, score }
local function place_signs(bufnr, backend, entries)
    vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
    local line_count = vim.api.nvim_buf_line_count(bufnr)
    for _, entry in ipairs(entries) do
        local line, score = tonumber(entry[1]), tonumber(entry[2])
        if line and score and line >= 1 and line <= line_count then
            local grade = grade_for(score, backend.grades)
            if grade >= MIN_GRADE then
                vim.api.nvim_buf_set_extmark(bufnr, ns, line - 1, 0, {
                    sign_text = grade,
                    sign_hl_group = "Complexity" .. grade,
                    priority = SIGN_PRIORITY,
                })
            end
        end
    end
end

-- ============================================================
-- Handle a finished analysis. Results are discarded when they are stale:
-- a newer run was started, the feature was toggled off, or the buffer
-- text changed since the snapshot was taken (line numbers would be off;
-- the next save re-runs it). The text itself is compared, not
-- changedtick: loading a file bumps the tick after FileType fires without
-- changing a byte, which would discard every on-open result.
-- ============================================================
---@param bufnr integer
---@param gen integer
---@param source string
---@param backend ComplexityBackend
---@param res vim.SystemCompleted
local function on_result(bufnr, gen, source, backend, res)
    if not enabled or not vim.api.nvim_buf_is_valid(bufnr) or generation[bufnr] ~= gen then
        return
    end
    if buffer_text(bufnr) ~= source then
        return
    end
    if res.code == PARSE_ERROR then
        return
    end
    if res.code ~= 0 then
        notify_once(
            backend.tool .. ":failed",
            ("Complexity: %s failed (exit %d)\n%s"):format(backend.tool, res.code, res.stderr or ""),
            vim.log.levels.ERROR
        )
        return
    end
    local ok, entries = pcall(vim.json.decode, res.stdout or "")
    if not ok or type(entries) ~= "table" then
        notify_once(backend.tool .. ":output", "Complexity: unexpected output from " .. backend.tool, vim.log.levels.ERROR)
        return
    end
    place_signs(bufnr, backend, entries)
end

-- ============================================================
-- Analyse one buffer asynchronously.
-- ============================================================
---@param bufnr integer
local function run(bufnr)
    if not enabled or not vim.api.nvim_buf_is_valid(bufnr) then
        return
    end
    local backend = BACKENDS[vim.bo[bufnr].filetype]
    if not backend or vim.bo[bufnr].buftype ~= "" then
        return
    end

    local python = vim.api.nvim_buf_call(bufnr, function()
        return resolve_python(backend.tool)
    end)
    if not python then
        notify_once(
            backend.tool .. ":missing",
            ("Complexity: %s not found (install with: pipx install %s)"):format(backend.tool, backend.tool),
            vim.log.levels.WARN
        )
        return
    end

    generation[bufnr] = (generation[bufnr] or 0) + 1
    local gen = generation[bufnr]
    local source = buffer_text(bufnr)

    vim.system(
        { python, "-c", backend.script, backend.source_name },
        { stdin = source, text = true },
        function(res)
            vim.schedule(function()
                on_result(bufnr, gen, source, backend, res)
            end)
        end
    )
end

-- ============================================================
-- Wiring: highlights, autocmds and the toggle command.
-- ============================================================
define_highlights()

local group = vim.api.nvim_create_augroup("Complexity", { clear = true })

vim.api.nvim_create_autocmd("ColorScheme", {
    group = group,
    callback = define_highlights,
})

-- FileType instead of BufReadPost: the filetype is guaranteed to be set,
-- and it also covers a manual :set filetype=python.
vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = vim.tbl_keys(BACKENDS),
    callback = function(ev)
        run(ev.buf)
    end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    callback = function(ev)
        run(ev.buf)
    end,
})

vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
        generation[ev.buf] = nil
    end,
})

vim.api.nvim_create_user_command("ComplexityToggle", function()
    enabled = not enabled
    for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_loaded(bufnr) then
            if enabled then
                run(bufnr)
            else
                clear(bufnr)
            end
        end
    end
    vim.notify("Complexity: " .. (enabled and "on" or "off"), vim.log.levels.INFO)
end, {
    desc = "Toggle complexity grades in the sign column",
})
