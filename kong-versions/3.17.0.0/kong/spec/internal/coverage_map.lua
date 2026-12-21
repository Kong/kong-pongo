-- This software is copyright Kong Inc. and its licensors.
-- Use of this software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

local cjson = require "cjson"
local pl_dir = require "pl.dir"
local pl_path = require "pl.path"
local stats = require "luacov.stats"
local coverage_metrics = require "spec.internal.coverage_metrics"
local coverage_path = require "spec.internal.coverage_path"


local function compress_lines(sorted_lines)
  local parts = {}
  local index = 1
  local count = #sorted_lines

  while index <= count do
    local first = sorted_lines[index]
    local last = first

    while index < count and sorted_lines[index + 1] == last + 1 do
      index = index + 1
      last = sorted_lines[index]
    end

    if first == last then
      parts[#parts + 1] = tostring(first)
    else
      parts[#parts + 1] = first .. "-" .. last
    end

    index = index + 1
  end

  return table.concat(parts, ",")
end


local function build_hit_segments(sorted_lines, hits_by_line)
  local segments = {}
  local current_segment
  local previous_line

  for _, line in ipairs(sorted_lines) do
    if not previous_line or line ~= previous_line + 1 then
      current_segment = {
        start = line,
        hits = {},
      }

      segments[#segments + 1] = current_segment
    end

    current_segment.hits[#current_segment.hits + 1] = hits_by_line[line]
    previous_line = line
  end

  return segments
end


local function add_line_hits(target, file, line, hits)
  local file_hits = target[file]
  if not file_hits then
    file_hits = {}
    target[file] = file_hits
  end

  file_hits[line] = (file_hits[line] or 0) + hits
end


local function extract_kong_line_hits(data, source_paths)
  local result = {}

  for filename, line_hits in pairs(data or {}) do
    if type(filename) == "string" and type(line_hits) == "table" then
      local normalized_path = coverage_path.normalize(filename)

      if coverage_path.is_tracked_source(normalized_path, filename) then
        if source_paths then
          source_paths[normalized_path] = filename
        end

        for line, hits in pairs(line_hits) do
          if type(line) == "number" and type(hits) == "number" then
            add_line_hits(result, normalized_path, line, hits)
          end
        end
      end
    end
  end

  return result
end


local function merge_positive_delta(target, current, baseline)
  local merged = false

  for file, current_counts in pairs(current) do
    local baseline_counts = baseline[file] or {}

    for line, current_count in pairs(current_counts) do
      local previous_count = baseline_counts[line] or 0
      local new_hits = current_count - previous_count

      if new_hits > 0 then
        add_line_hits(target, file, line, new_hits)
        merged = true
      end
    end
  end

  return merged
end


local function build_coverage_fields(coverage_hits)
  local sources = {}
  local lines = {}
  local line_hits = {}

  for file, hits_by_line in pairs(coverage_hits) do
    local sorted_lines = {}

    for line in pairs(hits_by_line) do
      sorted_lines[#sorted_lines + 1] = line
    end

    table.sort(sorted_lines)

    sources[#sources + 1] = file
    lines[file] = compress_lines(sorted_lines)
    line_hits[file] = build_hit_segments(sorted_lines, hits_by_line)
  end

  table.sort(sources)

  return sources, lines, line_hits
end


local function find_worker_stats_files(stats_directory, stats_prefix)
  local paths = {}

  for _, path in ipairs(pl_dir.getfiles(stats_directory)) do
    local filename = pl_path.basename(path)

    if filename:sub(1, #stats_prefix) == stats_prefix then
      paths[#paths + 1] = path
    end
  end

  return paths
end


local function load_worker_line_hits(stats_directory, stats_prefix, source_paths)
  local result = {}
  local paths = find_worker_stats_files(stats_directory, stats_prefix)

  for _, path in ipairs(paths) do
    local file_hits = extract_kong_line_hits(stats.load(path), source_paths)

    for source, line_hits in pairs(file_hits) do
      for line, hits in pairs(line_hits) do
        add_line_hits(result, source, line, hits)
      end
    end
  end

  return result
end


local function build_stats_delta(current, baseline)
  local delta = {}

  for source, current_hits in pairs(current or {}) do
    local baseline_hits = (baseline and baseline[source]) or {}
    local source_delta = {
      max = current_hits.max or 0,
      max_hits = 0,
    }
    local has_new_hits = false

    for line, hits in pairs(current_hits) do
      if type(line) == "number" then
        local new_hits = hits - (baseline_hits[line] or 0)

        if new_hits > 0 then
          source_delta[line] = new_hits
          source_delta.max_hits = math.max(source_delta.max_hits, new_hits)
          has_new_hits = true
        end
      end
    end

    if has_new_hits then
      delta[source] = source_delta
    end
  end

  return delta
end


local function merge_stats(runner, target, source)
  for filename, file_stats in pairs(source) do
    if target[filename] then
      runner.update_stats(target[filename], file_stats)
    else
      target[filename] = file_stats
    end
  end
end


local function encode_coverage_record(record)
  local encoded_sources = "[]"
  if #record.sources > 0 then
    encoded_sources = cjson.encode(record.sources)
  end

  local touched_coverage = record.touched_coverage
  local encoded_files = "{}"
  if next(touched_coverage.files) then
    encoded_files = cjson.encode(touched_coverage.files)
  end
  local encoded_unclassified_files = "[]"
  if #touched_coverage.unclassified_files > 0 then
    encoded_unclassified_files = cjson.encode(
      touched_coverage.unclassified_files
    )
  end

  local encoded = table.concat({
    "{\"test\":",
    cjson.encode(record.test),
    ",\"test_group\":",
    cjson.encode(record.test_group),
    ",\"suite\":",
    cjson.encode(record.suite),
    ",\"duration_ms\":",
    cjson.encode(record.duration_ms),
    ",\"status\":",
    cjson.encode(record.status),
    ",\"in_process_only\":",
    cjson.encode(record.in_process_only),
    ",\"sources\":",
    encoded_sources,
    ",\"lines\":",
    cjson.encode(record.lines),
    ",\"line_hits\":",
    cjson.encode(record.line_hits),
    ",\"touched_coverage\":{\"classification_complete\":",
    cjson.encode(touched_coverage.classification_complete),
    ",\"covered_lines\":",
    cjson.encode(touched_coverage.covered_lines),
    ",\"executable_lines\":",
    cjson.encode(touched_coverage.executable_lines),
    ",\"files\":",
    encoded_files,
    ",\"unclassified_files\":",
    encoded_unclassified_files,
    "}",
    "}",
  }):gsub("\\/", "/")
  return encoded
end


local function register(busted, out_path)
  local ok, runner = pcall(require, "luacov.runner")
  if not ok or not runner then
    io.stderr:write("ERROR: [coverage] failed to load luacov.runner, ",
                    "skip coverage map collection.\n")
    return
  end

  if not runner.initialized then
    require("jit").off()
    runner.init()
  end

  local statsfile = (runner.configuration and runner.configuration.statsfile)
                    or "luacov.stats.out"
  local suite = os.getenv("KONG_COVERAGE_SUITE")
  if not suite or suite == "" then
    suite = "local"
  end
  local test_group = os.getenv("KONG_COVERAGE_GROUP")
  if not test_group or test_group == "" then
    test_group = "local"
  end
  local stats_directory = pl_path.dirname(out_path)
  local stats_prefix = pl_path.basename(out_path) .. ".luacov."

  if stats_directory == "" then
    stats_directory = "."
  end

  local has_cluacov, cluacov_version = pcall(require, "cluacov.version")
  local coverage_backend = has_cluacov and "cluacov" or "luacov"
  local coverage_skip_init = os.getenv("KONG_COVERAGE_SKIP_INIT")
                          or os.getenv("KONG_TEST_COVERAGE_SKIP_INIT")
                          or "false"

  local initial_worker_stats = {}
  local initial_worker_paths = find_worker_stats_files(
    stats_directory,
    stats_prefix
  )
  for _, path in ipairs(initial_worker_paths) do
    initial_worker_stats[path] = stats.load(path) or {}
  end

  busted.subscribe({ 'exit' }, function()
    local saved, err = pcall(function()
      runner.save_stats()

      local combined_stats = stats.load(statsfile) or {}
      local worker_paths = find_worker_stats_files(
        stats_directory,
        stats_prefix
      )
      for _, path in ipairs(worker_paths) do
        local worker_delta = build_stats_delta(
          stats.load(path),
          initial_worker_stats[path]
        )
        merge_stats(runner, combined_stats, worker_delta)
      end

      stats.save(statsfile, combined_stats)
    end)

    if not saved then
      io.stderr:write("ERROR: [coverage] failed to merge worker stats: ",
                      tostring(err), "\n")
    end

    return nil, true
  end)

  local current_file
  local failed = false
  local tests_run = 0
  local worker_baseline = {}

  local gettime = require("socket").gettime
  local spec_started_at = 0

  busted.subscribe({ 'file', 'start' }, function(file)
    current_file = file and file.name
    failed = false
    tests_run = 0

    io.stdout:write(
      "[coverage] spec-start test=", tostring(current_file or "unknown"),
      " suite=", suite,
      " backend=", coverage_backend,
      " backend_version=", has_cluacov and tostring(cluacov_version) or "n/a",
      " mode=line",
      " skip_init=", coverage_skip_init,
      " map=", out_path,
      " stats=", statsfile,
      "\n"
    )
    io.stdout:flush()

    local saved, err = pcall(runner.save_stats)
    if not saved then
      io.stderr:write("ERROR: [coverage] failed to save LuaCov stats: ",
                      tostring(err), "\n")
    end

    worker_baseline = load_worker_line_hits(stats_directory, stats_prefix)
    spec_started_at = gettime()
    return nil, true
  end)

  local function mark_failed()
    failed = true
    return nil, true
  end

  busted.subscribe({ 'failure' }, mark_failed)
  busted.subscribe({ 'error' }, mark_failed)
  busted.subscribe({ 'failure', 'it' }, mark_failed)
  busted.subscribe({ 'error', 'it' }, mark_failed)

  busted.subscribe({ 'test', 'start' }, function()
    tests_run = tests_run + 1
    return nil, true
  end)

  busted.subscribe({ 'file', 'end' }, function(file)
    local name = (file and file.name) or current_file
    if not name then
      return nil, true
    end

    local spec_ended_at = gettime()
    local duration_ms = math.max(
      0,
      math.floor((spec_ended_at - spec_started_at) * 1000 + 0.5)
    )

    -- A filter can select no tests from a loaded spec file.
    if tests_run == 0 and not failed then
      return nil, true
    end

    local source_paths = {}
    local coverage_hits = extract_kong_line_hits(runner.data, source_paths)
    local worker_hits = load_worker_line_hits(
      stats_directory, stats_prefix, source_paths
    )
    local has_worker_hits = merge_positive_delta(
      coverage_hits,
      worker_hits,
      worker_baseline
    )
    local sources, lines, line_hits = build_coverage_fields(coverage_hits)
    local classification_started_at = gettime()
    local touched_coverage, classification_errors = coverage_metrics.build(
      coverage_hits, source_paths
    )
    local classification_ms = math.max(
      0,
      math.floor((gettime() - classification_started_at) * 1000 + 0.5)
    )

    if not touched_coverage.classification_complete then
      local reported = 0
      for _, source in ipairs(touched_coverage.unclassified_files) do
        if reported >= 10 then
          break
        end
        io.stderr:write(
          "[coverage] failed to classify source=", source,
          " error=", tostring(classification_errors[source]),
          "\n"
        )
        reported = reported + 1
      end

      local remaining = #touched_coverage.unclassified_files - reported
      if remaining > 0 then
        io.stderr:write(
          "[coverage] omitted ", tostring(remaining),
          " additional source classification error(s)\n"
        )
      end
    end

    io.stdout:write(
      "[coverage] spec-summary test=", tostring(name),
      " test_group=", test_group,
      " suite=", suite,
      " touched_files=", tostring(#sources),
      " covered_lines=", tostring(touched_coverage.covered_lines),
      " executable_lines=", tostring(touched_coverage.executable_lines),
      " classification_complete=",
      tostring(touched_coverage.classification_complete),
      " classification_ms=", tostring(classification_ms),
      "\n"
    )
    io.stdout:flush()

    local record = {
      test = name,
      test_group = test_group,
      suite = suite,
      duration_ms = duration_ms,
      status = failed and "failed" or "ok",
      in_process_only = not has_worker_hits,
      sources = sources,
      lines = lines,
      line_hits = line_hits,
      touched_coverage = touched_coverage,
    }

    local file_handle = io.open(out_path, "a")
    if file_handle then
      file_handle:write(encode_coverage_record(record), "\n")
      file_handle:close()
    else
      io.stderr:write("ERROR: [coverage] failed to write coverage map to ",
        out_path,
        ".\n")
    end
    return nil, true
  end)
end


return {
  register = register,
}
