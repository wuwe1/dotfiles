-- The baseline every project shares: nvim's own features, oil and gitsigns. A project adds the rest itself:
-- its language servers in its devShell (a server here starts wherever its program is on PATH), and
-- anything else in a .nvim.lua at its root (exrc; :trust it once).

vim.g.mapleader = ' '

local o = vim.opt
o.clipboard = 'unnamedplus'
o.number = true
o.scrolloff = 8
o.signcolumn = 'yes'
-- How long the cursor rests before CursorHold, which shows the current line's diagnostics
o.updatetime = 250
o.tabstop = 2
o.softtabstop = 2
o.shiftwidth = 2
o.expandtab = true
o.wrap = false
o.splitright = true
o.splitbelow = true
o.undofile = true
o.ignorecase = true
o.smartcase = true
o.foldmethod = 'expr'
o.foldexpr = 'v:lua.vim.treesitter.foldexpr()'
o.foldlevel = 99
o.title = true -- the terminal tab shows the file
o.titlestring = '%f'
o.exrc = true

-- The terminal's colors (colors/terminal.lua): the 16 the Ghostty theme sets, as every program uses
vim.cmd.colorscheme('terminal')
-- A popup draws on the editor's own background, so a border sets it apart
o.winborder = 'rounded'

-- Highlighting wherever a parser exists: nvim's own, nvim.nix's, or one a project brings
vim.api.nvim_create_autocmd('FileType', {
  callback = function(ev)
    pcall(vim.treesitter.start, ev.buf)
  end,
})

-- Finding: :find matches the repo's files fuzzily, :buffer the open ones, and both list matches as
-- you type; :grep is git grep into the quickfix list
function _G.Files(arg)
  local files = vim.fn.systemlist({ 'git', 'ls-files', '--cached', '--others', '--exclude-standard' })
  if vim.v.shell_error ~= 0 then
    files = vim.fn.glob('**/*', false, true)
  end
  return arg == '' and files or vim.fn.matchfuzzy(files, arg)
end
o.findfunc = 'v:lua.Files'
o.wildoptions:append('fuzzy')
o.wildmode = 'noselect:lastused,full'
vim.api.nvim_create_autocmd('CmdlineChanged', {
  pattern = ':',
  callback = function()
    local line = vim.fn.getcmdline()
    if line:match('^fin[d]? ') or line:match('^b[uffer]* ') then
      vim.fn.wildtrigger()
    end
  end,
})
o.grepprg = 'git grep -n --column'
o.grepformat = '%f:%l:%c:%m'
vim.api.nvim_create_autocmd('QuickFixCmdPost', { pattern = 'grep', command = 'cwindow' })

-- Language servers: completion from whichever attaches, diagnostics under their line
-- The current line's diagnostics under it; the others are marked in the sign column
vim.diagnostic.config({ virtual_lines = { current_line = true } })
o.completeopt = 'menuone,noselect,popup'
o.complete:append('o')
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(ev)
    -- With two servers (pyright and ruff), only the one that completes
    local client = vim.lsp.get_client_by_id(ev.data.client_id)
    if client and client:supports_method('textDocument/completion') then
      vim.lsp.completion.enable(true, client.id, ev.buf)
      vim.bo[ev.buf].autocomplete = true
    end
  end,
})
-- The servers to start, each once its program is on PATH, as a project's devShell puts it;
-- nvim-lspconfig says how to run each
local servers = {
  lua_ls = 'lua-language-server',
  pyright = 'pyright-langserver',
  ruff = 'ruff',
  rust_analyzer = 'rust-analyzer',
  sourcekit = 'sourcekit-lsp',
  ts_ls = 'typescript-language-server',
}
for name, program in pairs(servers) do
  if vim.fn.executable(program) == 1 then
    vim.lsp.enable(name)
  end
end

-- oil: directories as buffers, newest first, hiding what git ignores
local ignored = {}
local function load_ignored(dir)
  if ignored[dir] then
    return
  end
  ignored[dir] = {}
  local paths = vim.tbl_map(function(e)
    return dir .. e
  end, vim.fn.readdir(dir))
  if #paths == 0 then
    return
  end
  for _, path in ipairs(vim.fn.systemlist('git check-ignore --stdin', table.concat(paths, '\n'))) do
    ignored[dir][vim.fn.fnamemodify(path, ':t')] = true
  end
end
require('oil').setup({
  default_file_explorer = true,
  keymaps = {
    ['gR'] = {
      callback = function()
        local oil = require('oil')
        local entry, dir = oil.get_cursor_entry(), oil.get_current_dir()
        if entry and dir then
          vim.system({ 'open', '-R', dir .. entry.name }, { detach = true })
        end
      end,
      desc = 'Reveal in Finder',
    },
    ['<C-l>'] = {
      callback = function()
        ignored = {}
        require('oil.actions').refresh.callback()
      end,
      desc = 'Refresh, rereading .gitignore',
    },
  },
  columns = { { 'mtime', highlight = 'Comment', format = '%Y-%m-%d %H:%M' } },
  view_options = {
    show_hidden = true,
    sort = { { 'mtime', 'desc' }, { 'name', 'asc' } },
    is_hidden_file = function(name, bufnr)
      if name:match('^%.') then
        return true
      end
      local dir = require('oil').get_current_dir(bufnr)
      if not dir then
        return false
      end
      load_ignored(dir)
      return ignored[dir][name] == true
    end,
  },
})

-- gitsigns: what the working tree changed, beside each line. Reviewing what an agent wrote, a
-- change staged is one accepted: <leader>hl lists the rest, ]q and [q go through them
require('gitsigns').setup({
  on_attach = function(buf)
    local gs = require('gitsigns')
    local function map(lhs, rhs, desc, mode)
      vim.keymap.set(mode or 'n', lhs, rhs, { buffer = buf, desc = desc })
    end
    map('<leader>hl', function()
      gs.setqflist('all')
    end, 'List the changes not yet accepted')
    map('<leader>hs', gs.stage_hunk, 'Accept the change (stage it)')
    map('<leader>hs', function()
      gs.stage_hunk({ vim.fn.line('.'), vim.fn.line('v') })
    end, 'Accept these lines (stage them)', 'x')
    map(']h', function()
      gs.nav_hunk('next')
    end, 'Next change')
    map('[h', function()
      gs.nav_hunk('prev')
    end, 'Previous change')
    map('<leader>hp', gs.preview_hunk_inline, 'Show what the change replaced')
    map('<leader>hr', gs.reset_hunk, 'Undo the change')
    map('<leader>hb', gs.blame_line, 'Who wrote this line')
  end,
})

-- Keys (and <leader>a, plugin/agent.lua: point the agent at these lines)
local map = vim.keymap.set
map('n', '-', '<cmd>Oil<cr>', { desc = 'Open parent directory' })
map('n', '<leader>ff', ':find ', { desc = 'Find a file' })
map('n', ';', ':buffer ', { desc = 'Find a buffer' })
map('n', '<leader>fl', ':grep ', { desc = 'Grep the repo' })
map('n', '<Esc>', '<cmd>nohlsearch<cr>')
map('n', '<leader>q', function()
  for _, win in ipairs(vim.fn.getwininfo()) do
    if win.quickfix == 1 then
      return vim.cmd.cclose()
    end
  end
  vim.cmd.copen()
end, { desc = 'Toggle quickfix' })
map('n', '<leader>w', '<cmd>set wrap!<cr>', { desc = 'Toggle wrap' })
map('n', '<leader><leader>', 'zz', { desc = 'Center viewport' })
vim.cmd.packadd('nvim.undotree')
vim.cmd.packadd('nvim.difftool') -- :DiffTool a b
map('n', '<leader>u', '<cmd>Undotree<cr>', { desc = 'Undo tree' })
map('n', '<C-j>', '<C-]>', { desc = 'Go to definition' })
map('n', '<C-k>', '<C-t>', { desc = 'Back' })
map('n', '<C-d>', '<C-d>zz')
map('n', '<C-u>', '<C-u>zz')
map('n', 'n', 'nzzzv')
map('n', 'N', 'Nzzzv')
map('n', 'J', 'mzJ`z')
