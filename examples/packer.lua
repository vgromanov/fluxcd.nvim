-- Example packer.nvim configuration for fluxcd.nvim

use {
  'vgromanov/fluxcd.nvim',
  requires = {
    'nvim-lua/plenary.nvim',
    'nvim-telescope/telescope.nvim',
  },
  ft = 'yaml',
  config = function()
    require('fluxcd').setup {
      -- Optional: customize flux command path
      -- flux_cmd = '/usr/local/bin/flux',
    }

    -- Optional: set custom keymaps
    vim.keymap.set('n', '<leader>fd', '<cmd>FluxcdDryRun<CR>', { desc = 'FluxCD dry-run' })
    vim.keymap.set('n', '<leader>fp', '<cmd>FluxcdSetPath<CR>', { desc = 'Set FluxCD path' })
    vim.keymap.set('n', '<leader>fs', '<cmd>FluxcdStatus<CR>', { desc = 'FluxCD status' })
  end,
}
