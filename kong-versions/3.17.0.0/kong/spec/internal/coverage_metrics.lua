-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

local LineScanner = require "luacov.linescanner"
local util = require "luacov.util"


local has_cluacov = pcall(require, "cluacov.version")
local deepactivelines
local deepactivelines_error

if has_cluacov then
  local ok
  ok, deepactivelines = pcall(require, "cluacov.deepactivelines")
  if not ok then
    deepactivelines_error = deepactivelines
    deepactivelines = nil
  end
end


local classification_cache = {}


local function classify_source(path)
  local cached = classification_cache[path]
  if cached then
    return cached.classification, cached.error
  end

  if deepactivelines_error then
    local err = "failed to load cluacov.deepactivelines: "
                .. tostring(deepactivelines_error)
    classification_cache[path] = { error = err }
    return nil, err
  end

  local file, open_err = io.open(path)
  if not file then
    local err = "failed to open source: " .. tostring(open_err)
    classification_cache[path] = { error = err }
    return nil, err
  end

  local source, read_err = file:read("*a")
  if not source then
    file:close()
    local err = "failed to read source: " .. tostring(read_err)
    classification_cache[path] = { error = err }
    return nil, err
  end

  local active_lines
  if has_cluacov then
    local source_without_shebang = source:gsub("^#![^\n]*", "")
    local chunk, load_err = util.load_string(
      source_without_shebang,
      nil,
      "@file"
    )
    if not chunk then
      file:close()
      local err = "failed to compile source: " .. tostring(load_err)
      classification_cache[path] = { error = err }
      return nil, err
    end

    local active_ok
    active_ok, active_lines = pcall(deepactivelines.get, chunk)
    if not active_ok then
      file:close()
      local err = "failed to classify active lines: "
                  .. tostring(active_lines)
      classification_cache[path] = { error = err }
      return nil, err
    end
  end

  file:seek("set")

  local coverable_lines = {}
  local conditional_lines = {}
  local executable_lines = 0
  local line_number = 1
  local scanner = LineScanner:new()

  while true do
    local line = file:read("*l")
    if not line then
      break
    end

    local always_excluded, excluded_when_not_hit = scanner:consume(line)
    local active = not active_lines or active_lines[line_number]

    if active and not always_excluded then
      coverable_lines[line_number] = true
      if excluded_when_not_hit then
        conditional_lines[line_number] = true
      else
        executable_lines = executable_lines + 1
      end
    end

    line_number = line_number + 1
  end

  file:close()

  local classification = {
    coverable_lines = coverable_lines,
    conditional_lines = conditional_lines,
    executable_lines = executable_lines,
  }
  classification_cache[path] = { classification = classification }
  return classification
end


local function build(coverage_hits, source_paths)
  local result = {
    classification_complete = true,
    covered_lines = 0,
    executable_lines = 0,
    files = {},
    unclassified_files = {},
  }
  local errors = {}

  for source, hits_by_line in pairs(coverage_hits or {}) do
    local path = source_paths and source_paths[source] or source
    local classification, err = classify_source(path)
    if not classification then
      result.classification_complete = false
      result.unclassified_files[#result.unclassified_files + 1] = source
      errors[source] = err

    else
      local covered_lines = 0
      local executable_lines = classification.executable_lines

      for line, hits in pairs(hits_by_line) do
        if type(line) == "number" and hits > 0 then
          if classification.coverable_lines[line] then
            covered_lines = covered_lines + 1
          end
          if classification.conditional_lines[line] then
            executable_lines = executable_lines + 1
          end
        end
      end

      result.files[source] = {
        covered_lines = covered_lines,
        executable_lines = executable_lines,
      }
      result.covered_lines = result.covered_lines + covered_lines
      result.executable_lines = result.executable_lines + executable_lines
    end
  end

  table.sort(result.unclassified_files)
  return result, errors
end


return {
  build = build,
  classify_source = classify_source,
  reset_cache = function()
    classification_cache = {}
  end,
}
