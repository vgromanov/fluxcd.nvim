# Publishing Setup Guide

## Steps to Publish fluxcd.nvim to GitHub

### 1. Initialize Git Repository

```bash
cd fluxcd.nvim
git init
git add .
git commit -m "Initial commit: FluxCD Neovim plugin"
```

### 2. Create GitHub Repository

1. Go to GitHub and create a new repository named `fluxcd.nvim`
2. Don't initialize with README (we already have one)
3. Copy the repository URL

### 3. Push to GitHub

```bash
git branch -M main
git remote add origin https://github.com/YUOR-USERNAME/fluxcd.nvim.git
git push -u origin main
```

### 4. Update Installation Instructions

Replace `YUOR-USERNAME` in the following files with your actual GitHub username:
- `README.md` (multiple locations)
- `examples/lazy.lua`
- `examples/packer.lua`

### 5. Create a Release (Optional)

1. Go to GitHub repository → Releases → Create a new release
2. Tag version: `v1.0.0`
3. Release title: `FluxCD Neovim Plugin v1.0.0`
4. Describe the features and changes

### 6. Test Installation

Test the plugin with lazy.nvim:

```lua
{
  'YUOR-USERNAME/fluxcd.nvim',
  dependencies = {
    'nvim-lua/plenary.nvim',
    'nvim-telescope/telescope.nvim',
  },
  ft = 'yaml',
  config = function()
    require('fluxcd').setup()
  end,
}
```

## Plugin Features Checklist

- ✅ FluxCD Kustomization detection
- ✅ Dry-run execution with flux CLI  
- ✅ File-specific path management
- ✅ Persistent storage across sessions
- ✅ Telescope directory picker integration
- ✅ Smart window management (neo-tree friendly)
- ✅ Auto-detection and notifications
- ✅ Help documentation
- ✅ Example configurations
- ✅ MIT License
- ✅ Comprehensive README

## Ready to Publish! 🚀
