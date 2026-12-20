-- The terminal's own colors: every highlight is one of the 16 the terminal theme sets
-- or its foreground and background, so nvim looks like every
-- other program and changes with the theme. No color is written here, only which of the 16 says
-- what. Light or dark is the terminal's background: nvim reads it and loads this again on a change.
vim.cmd.highlight('clear')
vim.g.colors_name = 'terminal'
vim.o.termguicolors = false

local red, green, yellow, blue, magenta, cyan = 1, 2, 3, 4, 5, 6
local gray = 8
-- Under a selection or a popup: a light theme's bright white, a dark theme's gray
local surface = vim.o.background == 'light' and 15 or gray

local groups = {
  -- Code
  Comment = { ctermfg = gray, cterm = { italic = true } },
  String = { ctermfg = green },
  Character = { link = 'String' },
  Constant = { ctermfg = cyan },
  Number = { link = 'Constant' },
  Boolean = { link = 'Constant' },
  Float = { link = 'Constant' },
  Identifier = {},
  Function = { ctermfg = blue },
  Statement = { ctermfg = magenta },
  Operator = {},
  PreProc = { ctermfg = magenta },
  Type = { ctermfg = yellow },
  Special = { ctermfg = cyan },
  Delimiter = {},
  Title = { ctermfg = blue, cterm = { bold = true } },
  Underlined = { ctermfg = blue, cterm = { underline = true } },
  Todo = { ctermfg = yellow, cterm = { bold = true } },
  Error = { ctermfg = red },
  ['@variable'] = {},
  ['@markup.strong'] = { cterm = { bold = true } },
  ['@markup.italic'] = { cterm = { italic = true } },

  -- The editor
  Normal = {},
  NormalFloat = {},
  FloatBorder = { ctermfg = gray },
  LineNr = { ctermfg = gray },
  CursorLineNr = { cterm = { bold = true } },
  CursorLine = { ctermbg = surface },
  ColorColumn = { ctermbg = surface },
  SignColumn = {},
  NonText = { ctermfg = gray },
  Whitespace = { ctermfg = gray },
  EndOfBuffer = { ctermfg = gray },
  Folded = { ctermfg = gray },
  Directory = { ctermfg = blue },
  MatchParen = { cterm = { bold = true, underline = true } },
  Visual = { ctermbg = surface },
  -- Reversed: the match in the color, its text in the background's, readable on light and dark
  Search = { ctermfg = yellow, cterm = { reverse = true } },
  CurSearch = { ctermfg = magenta, cterm = { reverse = true } },
  IncSearch = { link = 'CurSearch' },
  QuickFixLine = { ctermbg = surface },
  Pmenu = { ctermbg = surface },
  PmenuSel = { cterm = { reverse = true } },
  PmenuSbar = { ctermbg = surface },
  PmenuThumb = { ctermbg = gray },
  StatusLine = { ctermbg = surface },
  StatusLineNC = { ctermfg = gray },
  WinSeparator = { ctermfg = gray },
  TabLine = { ctermfg = gray },
  TabLineSel = { cterm = { bold = true } },
  TabLineFill = {},
  ErrorMsg = { ctermfg = red },
  WarningMsg = { ctermfg = yellow },
  MoreMsg = { ctermfg = green },
  Question = { ctermfg = green },
  ModeMsg = { cterm = { bold = true } },
  SpellBad = { cterm = { undercurl = true } },
  SpellCap = { cterm = { undercurl = true } },
  LspReferenceText = { ctermbg = surface },
  LspReferenceRead = { ctermbg = surface },
  LspReferenceWrite = { ctermbg = surface },

  -- What changed, and what is wrong
  Added = { ctermfg = green },
  Changed = { ctermfg = yellow },
  Removed = { ctermfg = red },
  DiffAdd = { ctermfg = green },
  DiffDelete = { ctermfg = red },
  DiffChange = { ctermbg = surface },
  DiffText = { ctermfg = yellow, ctermbg = surface, cterm = { bold = true } },
  DiagnosticError = { ctermfg = red },
  DiagnosticWarn = { ctermfg = yellow },
  DiagnosticInfo = { ctermfg = blue },
  DiagnosticHint = { ctermfg = cyan },
  DiagnosticOk = { ctermfg = green },
  DiagnosticUnderlineError = { cterm = { undercurl = true } },
  DiagnosticUnderlineWarn = { cterm = { undercurl = true } },
  DiagnosticUnderlineInfo = { cterm = { underline = true } },
  DiagnosticUnderlineHint = { cterm = { underline = true } },
}
for name, spec in pairs(groups) do
  vim.api.nvim_set_hl(0, name, spec)
end
