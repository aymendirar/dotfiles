local M = {}

function M.group(prs)
  local by_head, children, parents = {}, {}, {}
  for _, pr in ipairs(prs) do
    if not pr.isCrossRepository then
      if by_head[pr.headRefName] == nil then
        by_head[pr.headRefName] = pr
      else
        by_head[pr.headRefName] = false
      end
    end
  end
  for _, pr in ipairs(prs) do
    local parent = by_head[pr.baseRefName]
    if parent and parent.number ~= pr.number then
      parents[pr.number] = parent.number
      children[parent.number] = children[parent.number] or {}
      table.insert(children[parent.number], pr)
    end
  end

  local entries, seen = {}, {}
  local function add(pr, depth)
    if seen[pr.number] then
      return
    end
    seen[pr.number] = true
    entries[#entries + 1] = { pr = pr, depth = depth }
    for _, child in ipairs(children[pr.number] or {}) do
      add(child, depth + 1)
    end
  end
  for _, pr in ipairs(prs) do
    if not parents[pr.number] then
      add(pr, 0)
    end
  end
  for _, pr in ipairs(prs) do
    add(pr, 0)
  end
  return entries
end

function M.current(pr, default_branch, list, done)
  local prs, seen = { pr }, { [pr.number] = true }
  local function add(candidate)
    if seen[candidate.number] then
      return false
    end
    seen[candidate.number] = true
    prs[#prs + 1] = candidate
    return true
  end

  local pending = { pr }
  local function descendants()
    local current = table.remove(pending, 1)
    if not current then
      done(prs)
      return
    end
    if current.isCrossRepository then
      descendants()
      return
    end
    list("--base", current.headRefName, function(children)
      for _, child in ipairs(children) do
        if child.baseRefName == current.headRefName and add(child) then
          pending[#pending + 1] = child
        end
      end
      descendants()
    end)
  end

  local function ancestors(current)
    if current.baseRefName == default_branch then
      descendants()
      return
    end
    list("--head", current.baseRefName, function(candidates)
      local parents = vim.tbl_filter(function(parent)
        return not parent.isCrossRepository and parent.headRefName == current.baseRefName
      end, candidates)
      if #parents == 1 and add(parents[1]) then
        ancestors(parents[1])
      else
        descendants()
      end
    end)
  end

  ancestors(pr)
end

return M
