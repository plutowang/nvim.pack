-- Canonical NGE palette (from agent.files/opencode/themes/eva01.json dark section)
-- and terminal 0..15 palettes. Single source for catppuccin + verify-config.
local M = {}

M.nge = {
  base = '#1a0a2e',
  mantle = '#160d26',
  crust = '#120a1c',
  surface0 = '#2d1b4e',
  surface1 = '#3d2863',
  surface2 = '#4a3470',
  overlay0 = '#65547e',
  overlay1 = '#8b7fa0',
  overlay2 = '#b8afc8',
  subtext0 = '#b8afc8',
  subtext1 = '#e8e3f0',
  text = '#f5f2fa',
  lavender = '#a463db',
  mauve = '#b87fee',
  pink = '#ff92c2',
  flamingo = '#ffc3dd',
  rosewater = '#f18b8b',
  green = '#39ff14',
  teal = '#58f2a5',
  sky = '#6cdde6',
  sapphire = '#a4d2ec',
  blue = '#a4d2ec',
  red = '#e52c2c',
  maroon = '#8e1b1b',
  peach = '#f0903a',
  yellow = '#ffd54f',
}

M.terminal = {
  latte = {
    [0] = '#5c5f77', [1] = '#d20f39', [2] = '#40a02b', [3] = '#df8e1d',
    [4] = '#1e66f5', [5] = '#8839ef', [6] = '#179299', [7] = '#7c7f93',
    [8] = '#6c6f85', [9] = '#d20f39', [10] = '#40a02b', [11] = '#fe640b',
    [12] = '#1e66f5', [13] = '#8839ef', [14] = '#179299', [15] = '#4c4f69',
  },
  nge = {
    [0] = '#4a3470', [1] = '#e52c2c', [2] = '#39ff14', [3] = '#ffd54f',
    [4] = '#a4d2ec', [5] = '#a463db', [6] = '#6cdde6', [7] = '#e8e3f0',
    [8] = '#65547e', [9] = '#f18b8b', [10] = '#5cff5c', [11] = '#f7c293',
    [12] = '#cde6f5', [13] = '#b87fee', [14] = '#58f2a5', [15] = '#f5f2fa',
  },
}

return M
