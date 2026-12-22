local M = {}

local uv = vim.uv or vim.loop

--- Return the path to the portable profile marker file.
---@return string
function M.marker_path()
	return vim.fn.stdpath("config") .. "/.portable"
end

--- Return the active profile name: "portable" or "desktop".
--- Precedence:
---   1. Explicit NVIM_PROFILE env var ("portable" or "desktop")
---   2. Presence of <stdpath("config")>/.portable marker file
---   3. Default: "desktop"
---@return "portable"|"desktop"
function M.current()
	local env = vim.env.NVIM_PROFILE
	if type(env) == "string" and env ~= "" then
		local normalized = env:lower()
		if normalized == "portable" then
			return "portable"
		elseif normalized == "desktop" then
			return "desktop"
		end
	end

	if uv.fs_stat(M.marker_path()) ~= nil then
		return "portable"
	end

	return "desktop"
end

--- Return true when the active profile is "portable".
---@return boolean
function M.is_portable()
	return M.current() == "portable"
end

--- Return true when the active profile is "desktop".
---@return boolean
function M.is_desktop()
	return M.current() == "desktop"
end

return M
