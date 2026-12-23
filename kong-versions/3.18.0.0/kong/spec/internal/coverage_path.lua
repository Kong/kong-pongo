-- This software is copyright Kong Inc. and its licensors.
-- Use of this software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

local _M = {}


local function source_root_start(path, root)
  if path:sub(1, #root) == root then
    return 1
  end

  local start = path:find("/" .. root, 1, true)
  if start then
    return start + 1
  end
end


function _M.normalize(path)
  path = path:gsub("\\", "/"):gsub("^@", ""):gsub("^%./", "")

  -- Check plugins-ee first because its source path contains a nested kong/
  -- directory. Removing this prefix merges EE plugins into the core tree.
  local start = source_root_start(path, "plugins-ee/")
             or source_root_start(path, "kong/")
  if start then
    path = path:sub(start)
    -- The venv links omit the plugin's repository directory.
    local plugin = path:match("^plugins%-ee/kong/plugins/([^/]+)/")
    if plugin then
      return "plugins-ee/" .. plugin .. "/" .. path:sub(12)
    end

    return path
  end

  return path
end


function _M.is_tracked_source(path, original_path)
  original_path = (original_path or path):gsub("\\", "/")
  if original_path:find("spec/fixtures/", 1, true)
     or original_path:find("spec-ee/fixtures/", 1, true)
  then
    return false
  end

  return path:sub(1, 5) == "kong/"
      or path:sub(1, 11) == "plugins-ee/"
end


return _M
