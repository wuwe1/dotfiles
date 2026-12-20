-- Dim the names .gitignore leaves out, as Finder dims hidden files. git.yazi only puts a sign at
-- the far end of the row, and no plugin styles the name, so this reads git.yazi's state, which is
-- not its API: `dirs` maps a folder to its repo, or to 99 inside an ignored folder; `repos` maps a
-- repo to each path's status, 7 for ignored. tests/yazi.rs fails when an update changes that.
-- The style is theme.toml's [git].ignored, the one git.yazi draws the sign in.
local git = require("git")
local EXCLUDED, IGNORED = 99, 7

local style = Entity.style
function Entity:style()
	local s = style(self)
	if self._file.is_hovered then
		return s
	end
	local url = self._file.url
	local repo = git.dirs and git.dirs[tostring(url.base or url.parent)]
	if repo == EXCLUDED then
		return s:patch(th.git.ignored)
	end
	local status = type(repo) == "string" and git.repos[repo] and git.repos[repo][tostring(url):sub(#repo + 2)]
	return status == IGNORED and s:patch(th.git.ignored) or s
end
