local M = {}

local plenary_job = require('plenary.job')
local telescope_pickers = require('telescope.pickers')
local telescope_finders = require('telescope.finders')
local telescope_conf = require('telescope.config').values
local telescope_actions = require('telescope.actions')
local telescope_actions_state = require('telescope.actions.state')

-- Plugin configuration
M.config = {
  flux_cmd = 'flux',
  session_key = 'fluxcd_kustomization_paths', -- Stores a table of file -> path mappings
}

-- File-based persistent storage
local storage_file = vim.fn.stdpath('data') .. '/fluxcd_paths.json'
local session_data = {}

-- File-specific session data management
local function get_current_file_path()
  return vim.fn.expand('%:p') -- Get absolute path of current file
end

-- Simple JSON encode/decode (avoiding external dependencies)
local function encode_json(data)
  return vim.fn.json_encode(data)
end

local function decode_json(str)
  local ok, result = pcall(vim.fn.json_decode, str)
  return ok and result or {}
end

-- Load data from persistent storage
local function load_session_data()
  local file = io.open(storage_file, 'r')
  if not file then
    session_data = {}
    return
  end
  
  local content = file:read('*a')
  file:close()
  
  if content and content ~= '' then
    session_data = decode_json(content)
  else
    session_data = {}
  end
end

-- Save data to persistent storage
local function save_session_data()
  -- Ensure directory exists
  local data_dir = vim.fn.stdpath('data')
  vim.fn.mkdir(data_dir, 'p')
  
  local file = io.open(storage_file, 'w')
  if not file then
    vim.notify('FluxCD: Failed to save kustomization paths', vim.log.levels.ERROR)
    return
  end
  
  file:write(encode_json(session_data))
  file:close()
end

local function set_file_kustomization_path(file_path, kustomization_path)
  if not session_data[M.config.session_key] then
    session_data[M.config.session_key] = {}
  end
  session_data[M.config.session_key][file_path] = kustomization_path
  save_session_data()
end

local function get_file_kustomization_path(file_path)
  local paths = session_data[M.config.session_key]
  return paths and paths[file_path] or nil
end

-- YAML parsing utilities
local function parse_yaml_front_matter()
  local lines = vim.api.nvim_buf_get_lines(0, 0, 50, false) -- Read first 50 lines
  local yaml_content = {}
  local in_document = false
  local has_yaml_separator = false
  
  -- Check if file has YAML document separators
  for _, line in ipairs(lines) do
    if line:match('^---') then
      has_yaml_separator = true
      break
    end
  end
  
  -- If no YAML separators found, treat the entire content as YAML
  if not has_yaml_separator then
    return lines
  end
  
  -- Parse with YAML separators
  for _, line in ipairs(lines) do
    if line:match('^---') then
      if in_document then
        break -- End of document
      else
        in_document = true -- Start of document
      end
    elseif in_document then
      table.insert(yaml_content, line)
    end
  end
  
  return yaml_content
end

local function extract_yaml_field(yaml_lines, field_path)
  -- Simple YAML field extraction for nested fields like "metadata.name"
  local parts = vim.split(field_path, '%.')
  local current_level = 0
  local target_level = #parts
  local found_levels = {}
  
  for _, line in ipairs(yaml_lines) do
    local trimmed = line:gsub('^%s*', '')
    if trimmed ~= '' and not trimmed:match('^#') then
      local indent = #line - #trimmed
      local level = math.floor(indent / 2) + 1
      
      -- Extract key-value pair
      local key, value = trimmed:match('^([^:]+):%s*(.*)')
      if key then
        key = key:gsub('^%s*', ''):gsub('%s*$', '') -- trim whitespace
        
        -- Update found levels
        for i = level, target_level do
          found_levels[i] = nil
        end
        found_levels[level] = key
        
        -- Check if we found the target field
        local path_match = true
        for i = 1, target_level do
          if found_levels[i] ~= parts[i] then
            path_match = false
            break
          end
        end
        
        if path_match and level == target_level then
          return value:gsub('^%s*', ''):gsub('%s*$', '') -- trim whitespace
        end
      end
    end
  end
  
  return nil
end

-- FluxCD API version check
function M.is_fluxcd_kustomization()
  local yaml_lines = parse_yaml_front_matter()
  local api_version = extract_yaml_field(yaml_lines, 'apiVersion')
  local kind = extract_yaml_field(yaml_lines, 'kind')
  
  -- Check if it's a FluxCD Kustomization (supports v1, v1beta1, v1beta2, etc.)
  local is_fluxcd_api = api_version and api_version:match('^kustomize%.toolkit%.fluxcd%.io/v')
  local is_kustomization_kind = kind == 'Kustomization'
  
  return is_fluxcd_api and is_kustomization_kind
end

-- Extract metadata.name from current buffer
function M.get_kustomization_name()
  local yaml_lines = parse_yaml_front_matter()
  return extract_yaml_field(yaml_lines, 'metadata.name')
end

-- Directory completion for kustomization path
function M.select_kustomization_path(callback)
  local cwd = vim.fn.getcwd()
  local current_file = get_current_file_path()
  
  -- Find all directories recursively
  local find_dirs_job = plenary_job:new({
    command = 'find',
    args = { cwd, '-type', 'd', '-not', '-path', '*/.*' },
    on_exit = function(job, return_val)
      vim.schedule(function()
        if return_val ~= 0 then
          vim.notify('Error finding directories', vim.log.levels.ERROR)
          return
        end
        
        local dirs = job:result()
        -- Remove the current working directory prefix
        for i, dir in ipairs(dirs) do
          dirs[i] = dir:gsub('^' .. vim.pesc(cwd) .. '/?', '')
          if dirs[i] == '' then
            dirs[i] = '.'
          end
        end
        
        -- Show telescope picker
        telescope_pickers.new({}, {
          prompt_title = 'Select Kustomization Path for ' .. vim.fn.fnamemodify(current_file, ':t'),
          finder = telescope_finders.new_table({
            results = dirs,
          }),
          sorter = telescope_conf.generic_sorter({}),
          attach_mappings = function(prompt_bufnr, map)
            telescope_actions.select_default:replace(function()
              local selection = telescope_actions_state.get_selected_entry()
              telescope_actions.close(prompt_bufnr)
              
              if selection then
                local selected_path = selection[1]
                set_file_kustomization_path(current_file, selected_path)
                vim.notify('Kustomization path set to: ' .. selected_path .. ' for file: ' .. vim.fn.fnamemodify(current_file, ':t'), vim.log.levels.INFO)
                
                -- Execute callback if provided (e.g., continue with dry-run)
                if callback then
                  callback(selected_path)
                end
              end
            end)
            return true
          end,
        }):find()
      end)
    end,
  })
  
  find_dirs_job:start()
end

-- Buffer management for dry-run results
local function get_or_create_dry_run_buffer(kustomization_name)
  local buf_name = 'FluxCD Dry Run: ' .. kustomization_name
  
  -- Check if buffer already exists
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) then
      local existing_name = vim.api.nvim_buf_get_name(buf)
      if existing_name:match(vim.pesc(buf_name) .. '$') then
        return buf
      end
    end
  end
  
  -- Create new buffer if it doesn't exist
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_option(buf, 'buftype', 'nofile')
  vim.api.nvim_buf_set_option(buf, 'bufhidden', 'wipe')
  vim.api.nvim_buf_set_option(buf, 'filetype', 'yaml')
  vim.api.nvim_buf_set_name(buf, buf_name)
  
  return buf
end

-- Internal function to execute the flux command
local function execute_flux_dry_run(kustomization_name, kustomization_path)
  -- Execute flux build command
  local cmd_args = {
    'build',
    'kustomization',
    kustomization_name,
    '--kustomization-file', vim.fn.expand('%'),
    '--path', kustomization_path,
    '--dry-run'
  }
  
  vim.notify('Running: ' .. M.config.flux_cmd .. ' ' .. table.concat(cmd_args, ' '), vim.log.levels.INFO)
  
  local job = plenary_job:new({
    command = M.config.flux_cmd,
    args = cmd_args,
    on_exit = function(job, return_val)
      vim.schedule(function()
        if return_val == 0 then
          local result = job:result()
          
          -- Get or create buffer for the output
          local buf = get_or_create_dry_run_buffer(kustomization_name)
          vim.api.nvim_buf_set_lines(buf, 0, -1, false, result)
          
          -- Check if buffer is already visible in a window
          local win = nil
          for _, w in ipairs(vim.api.nvim_list_wins()) do
            if vim.api.nvim_win_get_buf(w) == buf then
              win = w
              break
            end
          end
          
          -- If not visible, open in a split that avoids neo-tree
          if not win then
            -- Find the main editor window (not neo-tree or other special windows)
            local main_win = nil
            for _, w in ipairs(vim.api.nvim_list_wins()) do
              local buf_name = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w))
              local filetype = vim.api.nvim_buf_get_option(vim.api.nvim_win_get_buf(w), 'filetype')
              
              -- Skip neo-tree, terminals, and other special windows
              if not buf_name:match('neo%-tree') and 
                 filetype ~= 'neo-tree' and 
                 filetype ~= 'terminal' and
                 vim.api.nvim_win_get_config(w).relative == '' then -- Skip floating windows
                main_win = w
                break
              end
            end
            
            if main_win then
              -- Focus the main editor window first
              vim.api.nvim_set_current_win(main_win)
              -- Then create split from that window
              vim.cmd('rightbelow vsplit')
              vim.api.nvim_win_set_buf(0, buf)
            else
              -- Fallback: use new tab if we can't find a good window
              vim.cmd('tabnew')
              vim.api.nvim_win_set_buf(0, buf)
            end
          else
            -- If already visible, focus the existing window
            vim.api.nvim_set_current_win(win)
            -- Also switch to the tab containing this window if it's in another tab
            local tab = vim.api.nvim_win_get_tabpage(win)
            if tab ~= vim.api.nvim_get_current_tabpage() then
              vim.api.nvim_set_current_tabpage(tab)
            end
          end
          
          vim.notify('FluxCD dry-run completed successfully', vim.log.levels.INFO)
        else
          local stderr = job:stderr_result()
          vim.notify('FluxCD dry-run failed: ' .. table.concat(stderr, '\n'), vim.log.levels.ERROR)
        end
      end)
    end,
  })
  
  job:start()
end

-- Execute FluxCD dry-run
function M.dry_run()
  -- Check if current file is a FluxCD kustomization
  if not M.is_fluxcd_kustomization() then
    vim.notify('Current file is not a FluxCD Kustomization manifest', vim.log.levels.WARN)
    return
  end
  
  -- Get kustomization name
  local kustomization_name = M.get_kustomization_name()
  if not kustomization_name then
    vim.notify('Could not extract metadata.name from manifest', vim.log.levels.ERROR)
    return
  end
  
  -- Get kustomization path from session (file-specific)
  local current_file = get_current_file_path()
  local kustomization_path = get_file_kustomization_path(current_file)
  
  if not kustomization_path then
    -- Path not set - show picker and continue with dry-run after selection
    vim.notify('Kustomization path not set. Please select a path to continue with dry-run.', vim.log.levels.INFO)
    M.select_kustomization_path(function(selected_path)
      -- Continue with dry-run after path is selected
      execute_flux_dry_run(kustomization_name, selected_path)
    end)
  else
    -- Path already set - proceed directly with dry-run
    execute_flux_dry_run(kustomization_name, kustomization_path)
  end
end

-- Show current status
function M.show_status()
  local current_file = get_current_file_path()
  local kustomization_path = get_file_kustomization_path(current_file)
  local kustomization_name = M.get_kustomization_name()
  local is_fluxcd = M.is_fluxcd_kustomization()
  
  -- Debug information
  local yaml_lines = parse_yaml_front_matter()
  local api_version = extract_yaml_field(yaml_lines, 'apiVersion')
  local kind = extract_yaml_field(yaml_lines, 'kind')
  
  local status_lines = {
    'FluxCD Plugin Status:',
    '===================',
    '',
    'Current file: ' .. vim.fn.fnamemodify(current_file, ':t'),
    'Current file is FluxCD Kustomization: ' .. (is_fluxcd and 'Yes' or 'No'),
    'Kustomization name: ' .. (kustomization_name or 'Not found'),
    'Kustomization path (for this file): ' .. (kustomization_path or 'Not set'),
    '',
    'Storage Information:',
    '  Storage file: ' .. storage_file,
    '  File exists: ' .. (vim.fn.filereadable(storage_file) == 1 and 'Yes' or 'No'),
    '  Total stored paths: ' .. (session_data[M.config.session_key] and vim.tbl_count(session_data[M.config.session_key]) or 0),
    '',
    'Debug Information:',
    '  Detected apiVersion: ' .. (api_version or 'Not found'),
    '  Detected kind: ' .. (kind or 'Not found'),
    '  YAML lines parsed: ' .. #yaml_lines,
    '',
    'Commands:',
    '  :FluxcdDryRun  - Run dry-run for current kustomization',
    '  :FluxcdSetPath - Set kustomization path with directory picker',
    '  :FluxcdStatus  - Show this status',
  }
  
  -- Create status buffer
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, status_lines)
  vim.api.nvim_buf_set_option(buf, 'buftype', 'nofile')
  vim.api.nvim_buf_set_option(buf, 'bufhidden', 'wipe')
  vim.api.nvim_buf_set_option(buf, 'modifiable', false)
  vim.api.nvim_buf_set_name(buf, 'FluxCD Status')
  
  -- Open in a new split
  vim.cmd('split')
  vim.api.nvim_win_set_buf(0, buf)
end

-- Setup function
function M.setup(opts)
  -- Merge user config
  if opts then
    M.config = vim.tbl_deep_extend('force', M.config, opts)
  end
  
  -- Load session data on startup
  load_session_data()
  
  -- Create user commands
  vim.api.nvim_create_user_command('FluxcdDryRun', M.dry_run, {
    desc = 'Run FluxCD dry-run for current kustomization'
  })
  
  vim.api.nvim_create_user_command('FluxcdSetPath', M.select_kustomization_path, {
    desc = 'Set kustomization path with directory picker'
  })
  
  vim.api.nvim_create_user_command('FluxcdStatus', M.show_status, {
    desc = 'Show FluxCD plugin status'
  })
  
  -- Auto-detect FluxCD files and show helpful message
  vim.api.nvim_create_autocmd({'BufReadPost', 'BufNewFile'}, {
    pattern = '*.yaml,*.yml',
    callback = function()
      vim.defer_fn(function()
        if M.is_fluxcd_kustomization() then
          local kustomization_name = M.get_kustomization_name()
          local kustomization_path = get_file_kustomization_path(vim.fn.expand('%:p'))
          
          local message = 'FluxCD Kustomization detected'
          if kustomization_name then
            message = message .. ': ' .. kustomization_name
          end
          if not kustomization_path then
            message = message .. ' (kustomization path not set - use :FluxcdSetPath)'
          end
          
          vim.notify(message, vim.log.levels.INFO)
        end
      end, 100) -- Small delay to let the buffer fully load
    end,
    group = vim.api.nvim_create_augroup('FluxcdDetection', { clear = true }),
  })
  
  -- Check for flux CLI availability
  vim.defer_fn(function()
    local job = plenary_job:new({
      command = 'which',
      args = { M.config.flux_cmd },
      on_exit = function(_, return_val)
        if return_val ~= 0 then
          vim.notify('FluxCD CLI not found. Please install flux CLI.', vim.log.levels.WARN)
        end
      end,
    })
    job:start()
  end, 1000)
end

return M
