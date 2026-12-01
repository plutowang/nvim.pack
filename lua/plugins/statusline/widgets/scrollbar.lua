return {
  static = {
    sbar = {
      "\u{2581}", "\u{2582}", "\u{2583}", "\u{2584}",
      "\u{2585}", "\u{2586}", "\u{2587}", "\u{2588}",
    },
  },
  provider = function(self)
    local curr_line = vim.api.nvim_win_get_cursor(0)[1]
    local lines = vim.api.nvim_buf_line_count(0)
    local i = math.floor((curr_line - 1) / lines * #self.sbar) + 1
    return string.rep(self.sbar[i], 2)
  end,
  hl = function(self)
    return { fg = self:mode_color(), bg = "mantle" }
  end,
}
