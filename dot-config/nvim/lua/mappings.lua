require "nvchad.mappings"

-- add yours here

local map = vim.keymap.set

map("n", ";", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>")

-- vim-tmux-navigator: override nvchad's <C-hjkl> (plain <C-w>hjkl) so moving
-- past the last split hops into the adjacent tmux pane instead of no-op.
map("n", "<C-h>", "<cmd>TmuxNavigateLeft<cr>", { desc = "window left (tmux-aware)" })
map("n", "<C-j>", "<cmd>TmuxNavigateDown<cr>", { desc = "window down (tmux-aware)" })
map("n", "<C-k>", "<cmd>TmuxNavigateUp<cr>", { desc = "window up (tmux-aware)" })
map("n", "<C-l>", "<cmd>TmuxNavigateRight<cr>", { desc = "window right (tmux-aware)" })

-- map({ "n", "i", "v" }, "<C-s>", "<cmd> w <cr>")
