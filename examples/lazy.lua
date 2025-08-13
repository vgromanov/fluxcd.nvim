-- Example lazy.nvim configuration for fluxcd.nvim

return {
  {
    'vgromanov/fluxcd.nvim',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-telescope/telescope.nvim',
    },
    ft = 'yaml',
    keys = {
      { '<leader>fd', '<cmd>FluxcdDryRun<CR>', desc = 'FluxCD dry-run current kustomization' },
      { '<leader>fp', '<cmd>FluxcdSetPath<CR>', desc = 'Set FluxCD kustomization path' },
      { '<leader>fs', '<cmd>FluxcdStatus<CR>', desc = 'Show FluxCD status' },
    },
    config = function()
      require('fluxcd').setup {
        -- Optional: customize flux command path
        -- flux_cmd = '/usr/local/bin/flux',
      }
    end,
  },
}
