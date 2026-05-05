local config = require('pending.config')
local forge = require('pending.forge')
local parse = require('pending.parse')

---@class pending.ForgeLineMeta
---@field ref pending.ForgeRef
---@field cache? pending.ForgeCache
---@field col_start integer
---@field col_end integer

---@class pending.DaySummary
---@field count integer
---@field has_overdue boolean
---@field all_done boolean
---@field max_priority integer

---@class pending.LineMeta
---@field type 'task'|'header'|'blank'|'filter'|'week_header'|'day_header'
---@field id? string|integer
---@field due? string
---@field raw_due? string
---@field status? pending.TaskStatus
---@field category? string
---@field overdue? boolean
---@field show_category? boolean
---@field priority? integer
---@field recur? string
---@field forge_spans? pending.ForgeLineMeta[]
---@field date? string
---@field week_start? string

---@class pending.views
local M = {}

---@param due? string
---@return string?
local function format_due(due)
  if not due then
    return nil
  end
  local y, m, d, hh, mm = due:match('^(%d%d%d%d)-(%d%d)-(%d%d)T(%d%d):(%d%d)$')
  if not y then
    y, m, d = due:match('^(%d%d%d%d)-(%d%d)-(%d%d)$')
  end
  if not y then
    return due
  end
  local t = os.time({
    year = tonumber(y) --[[@as integer]],
    month = tonumber(m) --[[@as integer]],
    day = tonumber(d) --[[@as integer]],
  })
  local formatted = os.date(config.get().date_format, t) --[[@as string]]
  if hh then
    formatted = formatted .. ' ' .. hh .. ':' .. mm
  end
  return formatted
end

---@param task pending.Task
---@param prefix_len integer
---@return pending.ForgeLineMeta[]?
local function compute_forge_spans(task, prefix_len)
  local refs = forge.find_refs(task.description)
  if #refs == 0 then
    return nil
  end
  local cache = task._extra and task._extra._forge_cache or nil
  local spans = {}
  for _, r in ipairs(refs) do
    table.insert(spans, {
      ref = r.ref,
      cache = cache,
      col_start = prefix_len + r.start_byte,
      col_end = prefix_len + r.end_byte,
    })
  end
  return spans
end

---@type table<string, integer>
local status_rank = { wip = 0, pending = 1, blocked = 2, done = 3, cancelled = 4 }

---@param task pending.Task
---@return string
local function state_char(task)
  local icons = config.get().icons
  if task.status == 'done' then
    return icons.done
  elseif task.status == 'cancelled' then
    return icons.cancelled
  elseif task.status == 'wip' then
    return icons.wip
  elseif task.status == 'blocked' then
    return icons.blocked
  elseif task.priority > 0 then
    return icons.priority
  end
  return icons.pending
end

---@param tasks pending.Task[]
local function sort_tasks(tasks)
  table.sort(tasks, function(a, b)
    local ra = status_rank[a.status] or 1
    local rb = status_rank[b.status] or 1
    if ra ~= rb then
      return ra < rb
    end
    if a.priority ~= b.priority then
      return a.priority > b.priority
    end
    if a.order ~= b.order then
      return a.order < b.order
    end
    return tostring(a.id) < tostring(b.id)
  end)
end

---@type table<string, fun(a: pending.Task, b: pending.Task): boolean?>
local sort_key_comparators = {
  status = function(a, b)
    local ra = status_rank[a.status] or 1
    local rb = status_rank[b.status] or 1
    if ra ~= rb then
      return ra < rb
    end
    return nil
  end,
  priority = function(a, b)
    if a.priority ~= b.priority then
      return a.priority > b.priority
    end
    return nil
  end,
  due = function(a, b)
    local a_due = a.due or ''
    local b_due = b.due or ''
    if a_due ~= b_due then
      if a_due == '' then
        return false
      end
      if b_due == '' then
        return true
      end
      return a_due < b_due
    end
    return nil
  end,
  order = function(a, b)
    if a.order ~= b.order then
      return a.order < b.order
    end
    return nil
  end,
  id = function(a, b)
    if a.id ~= b.id then
      return tostring(a.id) < tostring(b.id)
    end
    return nil
  end,
  age = function(a, b)
    if a.id ~= b.id then
      return tostring(a.id) < tostring(b.id)
    end
    return nil
  end,
}

---@return fun(a: pending.Task, b: pending.Task): boolean
local function build_queue_comparator()
  local log = require('pending.log')
  local keys = config.get().view.queue.sort or { 'status', 'priority', 'due', 'order', 'id' }
  local comparators = {}
  local unknown = {}
  for _, key in ipairs(keys) do
    local cmp = sort_key_comparators[key]
    if cmp then
      table.insert(comparators, cmp)
    else
      table.insert(unknown, key)
    end
  end
  if #unknown > 0 then
    local label = #unknown == 1 and 'unknown queue sort key: ' or 'unknown queue sort keys: '
    log.warn(label .. table.concat(unknown, ', '))
  end
  return function(a, b)
    for _, cmp in ipairs(comparators) do
      local result = cmp(a, b)
      if result ~= nil then
        return result
      end
    end
    return false
  end
end

---@param tasks pending.Task[]
local function sort_tasks_priority(tasks)
  local cmp = build_queue_comparator()
  table.sort(tasks, cmp)
end

---@param tasks pending.Task[]
---@return string[] lines
---@return pending.LineMeta[] meta
function M.category_view(tasks)
  local by_cat = {}
  local cat_order = {}
  local cat_seen = {}
  local done_by_cat = {}

  for _, task in ipairs(tasks) do
    local cat = task.category or config.get().default_category
    if not cat_seen[cat] then
      cat_seen[cat] = true
      table.insert(cat_order, cat)
      by_cat[cat] = {}
      done_by_cat[cat] = {}
    end
    if task.status == 'done' or task.status == 'deleted' or task.status == 'cancelled' then
      table.insert(done_by_cat[cat], task)
    else
      table.insert(by_cat[cat], task)
    end
  end

  local cfg_order = config.get().view.category.order
  if cfg_order and #cfg_order > 0 then
    local ordered = {}
    local seen = {}
    for _, name in ipairs(cfg_order) do
      if cat_seen[name] then
        table.insert(ordered, name)
        seen[name] = true
      end
    end
    for _, name in ipairs(cat_order) do
      if not seen[name] then
        table.insert(ordered, name)
      end
    end
    cat_order = ordered
  end

  for _, cat in ipairs(cat_order) do
    sort_tasks(by_cat[cat])
    sort_tasks(done_by_cat[cat])
  end

  local lines = {}
  local meta = {}

  for i, cat in ipairs(cat_order) do
    if i > 1 then
      table.insert(lines, '')
      table.insert(meta, { type = 'blank' })
    end
    table.insert(lines, '# ' .. cat)
    table.insert(meta, { type = 'header', category = cat })

    local all = {}
    for _, t in ipairs(by_cat[cat]) do
      table.insert(all, t)
    end
    for _, t in ipairs(done_by_cat[cat]) do
      table.insert(all, t)
    end

    for _, task in ipairs(all) do
      local prefix = '/' .. task.id .. '/'
      local state = state_char(task)
      local line = prefix .. '[' .. state .. '] ' .. task.description
      local prefix_len = #prefix + #('[' .. state .. '] ')
      table.insert(lines, line)
      table.insert(meta, {
        type = 'task',
        id = task.id,
        due = format_due(task.due),
        raw_due = task.due,
        status = task.status,
        category = cat,
        priority = task.priority,
        overdue = task.status ~= 'done'
            and task.status ~= 'cancelled'
            and task.due ~= nil
            and parse.is_overdue(task.due)
          or nil,
        recur = task.recur,
        forge_spans = compute_forge_spans(task, prefix_len),
      })
    end
  end

  return lines, meta
end

---@param tasks pending.Task[]
---@return string[] lines
---@return pending.LineMeta[] meta
function M.priority_view(tasks)
  local pending = {}
  local done = {}

  for _, task in ipairs(tasks) do
    if task.status == 'done' or task.status == 'cancelled' then
      table.insert(done, task)
    else
      table.insert(pending, task)
    end
  end

  sort_tasks_priority(pending)
  sort_tasks_priority(done)

  local lines = {}
  local meta = {}

  local all = {}
  for _, t in ipairs(pending) do
    table.insert(all, t)
  end
  for _, t in ipairs(done) do
    table.insert(all, t)
  end

  for _, task in ipairs(all) do
    local prefix = '/' .. task.id .. '/'
    local state = state_char(task)
    local line = prefix .. '[' .. state .. '] ' .. task.description
    local prefix_len = #prefix + #('[' .. state .. '] ')
    table.insert(lines, line)
    table.insert(meta, {
      type = 'task',
      id = task.id,
      due = format_due(task.due),
      raw_due = task.due,
      status = task.status,
      category = task.category,
      priority = task.priority,
      overdue = task.status ~= 'done'
          and task.status ~= 'cancelled'
          and task.due ~= nil
          and parse.is_overdue(task.due)
        or nil,
      show_category = true,
      recur = task.recur,
      forge_ref = task._extra and task._extra._forge_ref or nil,
      forge_cache = task._extra and task._extra._forge_cache or nil,
      forge_spans = compute_forge_spans(task, prefix_len),
      has_notes = task.notes ~= nil and task.notes ~= '',
    })
  end

  return lines, meta
end

---@param tasks pending.Task[]
---@return table<string, pending.Task[]>
function M.index_tasks_by_date(tasks)
  local by_date = {}
  for _, t in ipairs(tasks) do
    if t.due then
      local date_key = t.due:sub(1, 10)
      by_date[date_key] = by_date[date_key] or {}
      table.insert(by_date[date_key], t)
    end
  end
  return by_date
end

---@param tasks pending.Task[]
---@return pending.DaySummary
function M.date_task_summary(tasks)
  local count = #tasks
  local has_overdue, all_done, max_pri = false, count > 0, 0
  for _, t in ipairs(tasks) do
    if t.status ~= 'done' and t.status ~= 'cancelled' then
      all_done = false
    end
    if t.status ~= 'done' and t.status ~= 'cancelled' and t.due and parse.is_overdue(t.due) then
      has_overdue = true
    end
    if t.priority > max_pri then
      max_pri = t.priority
    end
  end
  return { count = count, has_overdue = has_overdue, all_done = all_done, max_priority = max_pri }
end

---@param date_str string
---@param n integer
---@return string
local function add_days(date_str, n)
  local y, m, d = date_str:match('^(%d+)-(%d+)-(%d+)')
  local t = os.time({
    year = tonumber(y) --[[@as integer]],
    month = tonumber(m) --[[@as integer]],
    day = tonumber(d) --[[@as integer]],
  })
  return os.date('%Y-%m-%d', t + n * 86400) --[[@as string]]
end

---@param date_str string
---@param first_day integer 1=Mon … 7=Sun
---@return string
function M.week_start_of(date_str, first_day)
  local y, m, d = date_str:match('^(%d+)-(%d+)-(%d+)')
  local t = os.time({
    year = tonumber(y) --[[@as integer]],
    month = tonumber(m) --[[@as integer]],
    day = tonumber(d) --[[@as integer]],
  })
  local wday = tonumber(os.date('%w', t)) --[[@as integer]]
  local fd_sun = first_day == 7 and 0 or first_day
  local days_back = (wday - fd_sun + 7) % 7
  return os.date('%Y-%m-%d', t - days_back * 86400) --[[@as string]]
end

function M.monday_of(date_str)
  return M.week_start_of(date_str, 1)
end

---@param task pending.Task
---@param show_category boolean
---@return string line
---@return pending.LineMeta meta
local function build_task_line(task, show_category)
  local prefix = '/' .. task.id .. '/'
  local state = state_char(task)
  local line = prefix .. '[' .. state .. '] ' .. task.description
  local prefix_len = #prefix + #('[' .. state .. '] ')
  return line,
    {
      type = 'task',
      id = task.id,
      due = format_due(task.due),
      raw_due = task.due,
      status = task.status,
      category = task.category,
      priority = task.priority,
      overdue = task.status ~= 'done'
          and task.status ~= 'cancelled'
          and task.due ~= nil
          and parse.is_overdue(task.due)
        or nil,
      show_category = show_category,
      recur = task.recur,
      forge_spans = compute_forge_spans(task, prefix_len),
    }
end

---@param start_date string
---@param end_date string
---@param num_days integer
---@return string
local function format_period_title(start_date, end_date, num_days)
  local cal_cfg = config.get().view.calendar or {}
  local sy, sm, sd = start_date:match('^(%d+)-(%d+)-(%d+)')
  local start_t = os.time({
    year = tonumber(sy) --[[@as integer]],
    month = tonumber(sm) --[[@as integer]],
    day = tonumber(sd) --[[@as integer]],
  })
  if num_days >= 28 and sd == '01' then
    return os.date('%B %Y', start_t) --[[@as string]]
  end
  local ey, em, ed = end_date:match('^(%d+)-(%d+)-(%d+)')
  local end_t = os.time({
    year = tonumber(ey) --[[@as integer]],
    month = tonumber(em) --[[@as integer]],
    day = tonumber(ed) --[[@as integer]],
  })
  local title_fmt = cal_cfg.title_format
  if title_fmt then
    local s = os.date(title_fmt, start_t) --[[@as string]]
    local e = os.date(title_fmt, end_t) --[[@as string]]
    return s .. ' \xe2\x80\x93 ' .. e
  end
  local start_fmt = os.date('%b %d', start_t) --[[@as string]]
  local end_fmt
  if sm == em then
    end_fmt = os.date('%d, %Y', end_t) --[[@as string]]
  else
    end_fmt = os.date('%b %d, %Y', end_t) --[[@as string]]
  end
  return start_fmt .. ' \xe2\x80\x93 ' .. end_fmt
end

---@param tasks pending.Task[]
---@param start_date string
---@param num_days integer
---@return string[] lines
---@return pending.LineMeta[] meta
function M.agenda_view(tasks, start_date, num_days)
  local cal_cfg = config.get().view.calendar or {}
  local today = os.date('%Y-%m-%d') --[[@as string]]
  local end_date = add_days(start_date, num_days - 1)
  local by_date = M.index_tasks_by_date(tasks)
  local sep = cal_cfg.separator
  if sep == nil then
    sep = string.rep('─', 26)
  end
  local day_fmt = cal_cfg.day_format
  local lines, meta = {}, {}

  table.insert(lines, format_period_title(start_date, end_date, num_days))
  table.insert(meta, { type = 'week_header', week_start = start_date })

  if cal_cfg.show_overdue ~= false and start_date <= today and today <= end_date then
    local overdue = {}
    for _, t in ipairs(tasks) do
      if t.due and t.status ~= 'done' and t.status ~= 'cancelled' then
        if t.due:sub(1, 10) < start_date then
          table.insert(overdue, t)
        end
      end
    end
    if #overdue > 0 then
      table.insert(lines, '')
      table.insert(meta, { type = 'blank' })
      table.insert(lines, sep and sep ~= '' and ('Overdue ' .. sep) or 'Overdue')
      table.insert(meta, { type = 'day_header', date = nil })
      sort_tasks(overdue)
      for _, t in ipairs(overdue) do
        local line, m = build_task_line(t, true)
        table.insert(lines, line)
        table.insert(meta, m)
      end
    end
  end

  for offset = 0, num_days - 1 do
    local date = add_days(start_date, offset)
    local dy, dm, dd = date:match('^(%d+)-(%d+)-(%d+)')
    local dt = os.time({
      year = tonumber(dy) --[[@as integer]],
      month = tonumber(dm) --[[@as integer]],
      day = tonumber(dd) --[[@as integer]],
    })
    table.insert(lines, '')
    table.insert(meta, { type = 'blank' })

    local header_text
    if day_fmt then
      header_text = os.date(day_fmt, dt) --[[@as string]]
    else
      local weekday = os.date('%a', dt) --[[@as string]]
      local day_num = tonumber(dd) --[[@as integer]]
      header_text = weekday .. ' ' .. day_num
      if num_days > 7 then
        header_text = header_text
          .. ' '
          .. (
            os.date('%b', dt) --[[@as string]]
          )
      end
    end
    if sep and sep ~= '' then
      header_text = header_text .. ' ' .. sep
    end
    table.insert(lines, header_text)
    table.insert(meta, { type = 'day_header', date = date })

    local day_tasks = by_date[date] or {}
    sort_tasks(day_tasks)
    for _, t in ipairs(day_tasks) do
      local line, m = build_task_line(t, true)
      table.insert(lines, line)
      table.insert(meta, m)
    end
  end

  if cal_cfg.unscheduled ~= false then
    local unsched = {}
    for _, t in ipairs(tasks) do
      if not t.due and t.status ~= 'done' and t.status ~= 'cancelled' then
        table.insert(unsched, t)
      end
    end
    if #unsched > 0 then
      table.insert(lines, '')
      table.insert(meta, { type = 'blank' })
      table.insert(lines, sep and sep ~= '' and ('Unscheduled ' .. sep) or 'Unscheduled')
      table.insert(meta, { type = 'day_header', date = nil })
      sort_tasks(unsched)
      for _, t in ipairs(unsched) do
        local line, m = build_task_line(t, true)
        table.insert(lines, line)
        table.insert(meta, m)
      end
    end
  end

  return lines, meta
end

---@param tasks pending.Task[]
---@param week_start string
---@return string[] lines
---@return pending.LineMeta[] meta
function M.week_view(tasks, week_start)
  return M.agenda_view(tasks, week_start, 7)
end

M.add_days = add_days

return M
