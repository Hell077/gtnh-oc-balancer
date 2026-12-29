local component = require("component")
local now = require("computer").uptime
local H = {}

function H.scan(s)
  local workers, masters, seen = {}, {}, {}
  for id in component.list("transposer", true) do
    local p = component.proxy(id)
    local function name(side)
      if p then
        local ok, n = pcall(p.getInventoryName, side)
        if ok then return n end
      end
    end
    local west = name(4)
    if west == "tile.enderchest" and name(1) == "tile.IronChest" then
      masters[#masters+1] = p
    elseif west == "gt.blockmachines" and name(3) == "tile.enderchest" then
      local w = s.history[id] or {id=id, sent=0, stolen=0, given=0, last=0, load=0}
      if not w.connected then
        w.ready, w.sampled, w.emptySince = false, 0, nil
        s.log("Connected "..id)
      end
      w.connected, w.p = true, p
      seen[id], s.history[id] = true, w
      workers[#workers+1] = w
    end
  end
  for id,w in pairs(s.history) do
    if w.connected and not seen[id] then
      w.connected, w.ready = false, false
      s.log("Disconnected "..id)
    end
  end
  table.sort(workers, function(a,b) return a.id < b.id end)
  s.workers = workers
  s.master = #masters == 1 and masters[1] or nil
  s.masterStatus = s.master and "ONLINE" or (#masters == 0 and "MISSING" or "MULTIPLE")
end

function H.same(a,b)
  return a and b and a.name and a.name == b.name
    and a.damage == b.damage and a.label == b.label
end

function H.slot(s,p,side,i)
  s.reads = s.reads+1
  local v,err = p.getStackInSlot(side,i)
  if err then error(err) end
  return v
end

local function valid(v)
  return type(v) == "table" and (v.size or 0) > 0
end

function H.read(s,p,side,slots)
  s.reads = s.reads+1
  local raw = p.getAllStacks(side).getAll()
  local inv = {total=0}
  for _,v in pairs(raw) do
    if valid(v) then inv.total = inv.total+v.size end
  end
  if not slots or inv.total == 0 then return inv end
  s.reads = s.reads+1
  local n = assert(p.getInventorySize(side))
  -- Use packed arrays only when the slot base is unambiguous.
  local offset
  if raw[0] ~= nil and raw[n] == nil then offset = 1 end
  if raw[0] == nil and raw[n] ~= nil then offset = 0 end
  if offset then
    for i=1,n do
      if raw[i-offset] == nil then offset=nil break end
    end
  end
  inv.total = 0
  for i=1,n do
    local v
    if offset then v=raw[i-offset] else v=H.slot(s,p,side,i) end
    if valid(v) then
      inv[#inv+1]={slot=i,size=v.size,name=v.name,label=v.label,damage=v.damage}
      inv.total=inv.total+v.size
    end
  end
  return inv
end

function H.move(s,p,a,b,n,from,to)
  s.moves=s.moves+1
  local moved,err
  if to then moved,err=p.transferItem(a,b,n,from,to)
  else moved,err=p.transferItem(a,b,n,from) end
  assert(type(moved)=="number" and moved>=0 and moved<=n,err or "Invalid transfer result")
  return moved
end

function H.poll(s,w)
  local ok,inv=pcall(H.read,s,w.p,4,false)
  w.sampled,w.block,w.ready=now(),false,ok
  if not ok then
    w.emptySince=nil
    s.error(inv)
    return
  end
  w.load=inv.total
  w.emptySince=w.load==0 and (w.emptySince or now()) or nil
end
return H
