local terminals = {}

local function toggle_numbered(id)
  if not terminals[id] then
    local Terminal = require("toggleterm.terminal").Terminal
    terminals[id] = Terminal:new { id = id, direction = "horizontal" }
  end
  terminals[id]:toggle()
end

return {
  "akinsho/toggleterm.nvim",
  version = "*",
  cmd = { "ToggleTerm", "TermExec" },
  keys = {
    { "<leader>t1", function() toggle_numbered(1) end, desc = "Toggle Terminal 1" },
    { "<leader>t2", function() toggle_numbered(2) end, desc = "Toggle Terminal 2" },
    { "<leader>t3", function() toggle_numbered(3) end, desc = "Toggle Terminal 3" },
    { "<leader>t4", function() toggle_numbered(4) end, desc = "Toggle Terminal 4" },
    { "<C-t>", '<cmd>exe v:count1 . "ToggleTerm"<cr>', mode = { "n", "t" }, desc = "Ocultar/Toggle Terminal" },
  },
  opts = {
    open_mapping = nil,
    direction = "horizontal",
    size = 15,
  },
}
