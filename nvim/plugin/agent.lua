-- Pointing an agent at code. <leader>a types where the selected lines are (the cursor's line in
-- Normal mode) into an agent in herdr, as path:from-to from the agent's directory, and moves there
-- to say what to do with them. The agent reads the lines itself: a reference is one line of the
-- prompt where the code would be many.
-- Which agent: the first time, you pick one of those running, and it stays the one until you pick
-- again with <leader>A or it is gone. Outside herdr the reference goes to the clipboard.

local function herdr(...)
  local r = vim.system({ 'herdr', ... }, { text = true }):wait()
  if r.code ~= 0 then
    error(('herdr %s: %s'):format(table.concat({ ... }, ' '), vim.trim(r.stderr)), 0)
  end
  return r.stdout
end

local function reference(dir, from, to)
  local file = vim.api.nvim_buf_get_name(0)
  local path = vim.fs.relpath(dir, file) or file
  return from == to and ('%s:%d'):format(path, from) or ('%s:%d-%d'):format(path, from, to)
end

-- The agent picked, by its pane
local default

local function pick(agents, done)
  -- Those working where this file is come first
  local file = vim.api.nvim_buf_get_name(0)
  table.sort(agents, function(a, b)
    local ina, inb = vim.fs.relpath(a.cwd, file) ~= nil, vim.fs.relpath(b.cwd, file) ~= nil
    if ina ~= inb then
      return ina
    end
    return a.pane_id < b.pane_id
  end)
  vim.ui.select(agents, {
    prompt = 'Send to which agent',
    format_item = function(a)
      local title = a.terminal_title_stripped or ''
      return ('%-7s %-8s %s  %s'):format(a.agent, a.agent_status or '', vim.fn.fnamemodify(a.cwd, ':~'), title)
    end,
  }, done)
end

local function send(from, to, again)
  if vim.api.nvim_buf_get_name(0) == '' then
    return vim.notify('This buffer is no file', vim.log.levels.WARN)
  end
  if not vim.env.HERDR_PANE_ID then
    local ref = reference(vim.fn.getcwd(), from, to)
    vim.fn.setreg('+', ref)
    return vim.notify('Not in herdr: copied ' .. ref)
  end
  local agents = vim.json.decode(herdr('agent', 'list')).result.agents
  if #agents == 0 then
    return vim.notify('No agent is running in herdr', vim.log.levels.WARN)
  end
  local function go(agent)
    if not agent then
      return
    end
    default = agent.pane_id
    herdr('pane', 'send-text', agent.pane_id, reference(agent.cwd, from, to) .. ' ')
    herdr('agent', 'focus', agent.pane_id)
  end
  if not again then
    for _, a in ipairs(agents) do
      if a.pane_id == default then
        return go(a)
      end
    end
  end
  pick(agents, go)
end

local function lines(again)
  return function()
    local from, to = vim.fn.line('v'), vim.fn.line('.')
    if vim.fn.mode():match('^[vV\22]') then
      vim.cmd.normal({ vim.keycode('<Esc>'), bang = true })
    else
      from = to
    end
    send(math.min(from, to), math.max(from, to), again)
  end
end

vim.keymap.set({ 'n', 'x' }, '<leader>a', lines(false), { desc = 'Point the agent at these lines' })
vim.keymap.set({ 'n', 'x' }, '<leader>A', lines(true), { desc = 'Pick the agent, and point it at these lines' })
