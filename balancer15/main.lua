-- GTNH OC Balancer 1.7.1. Keep all machines in a pool interchangeable.
local C = {
  limit=256, batch=64, maxMoves=64, bufferSlot=1,
  tick=0.05, scan=10, render=1,
  pollActive=0.5, pollIdle=2, pollBudget=2,
  inputActive=0.1, inputIdle=0.5,
  rebalance=true, rebalanceInterval=2, rebalanceCooldown=5, rebalanceMinDelta=4
}

local root="/home/balancer15/"
local H=dofile(root.."hardware.lua")
local D=dofile(root.."dashboard.lua")
local event=require("event")
local now=require("computer").uptime
local s={history={}, workers={}, masterStatus="MISSING", start=now(), seq=0,
  source=0, shared=0, total=0, stolen=0, ops=0, reads=0, moves=0,
  errors=0, rate=0, peak=0, cycle=0, readMs=0, fillMs=0, sendMs=0, log=D.log}
function s.error(e)
  s.errors=s.errors+1
  if s.err~=tostring(e) then
    s.err=tostring(e)
    D.log(s.err)
  end
end

local function movable(v)
  return v and v.name and (v.size or 0)>0 and v.name~="gregtech:gt.integrated_circuit"
end

-- Raise the shortest queues together until the next level or the batch limit.
local function plan(amount)
  local pool={}
  for _,w in ipairs(s.workers) do
    if w.ready and not w.block and w.load<C.limit then
      pool[#pool+1]={w=w,want=0}
    end
  end
  if #pool==0 then return pool end
  table.sort(pool,function(a,b)
    local x,y=a.w,b.w
    if x.load~=y.load then return x.load<y.load end
    if x.last~=y.last then return x.last<y.last end
    return x.id<y.id
  end)
  local level,group,extra=pool[1].w.load,1,0
  for i=2,#pool+1 do
    local nextLevel=pool[i] and pool[i].w.load or C.limit
    local cost=(nextLevel-level)*group
    if amount<cost then
      level=level+math.floor(amount/group)
      extra=amount%group
      break
    end
    amount,level=amount-cost,nextLevel
    if pool[i] then group=i end
  end
  for i=1,group do
    pool[i].want=level+(i<=extra and 1 or 0)-pool[i].w.load
  end
  return pool
end

local function verify(p,side,v,slot,n)
  local check=H.slot(s,p,side,slot)
  assert(H.same(check,v) and check.size==n,
    "Shared slot changed. Check Ender Chest owner, colors and other automation")
end

-- All deliveries use the actual count returned by the transposer.
local function send(w,v,slot,amount,redistributing)
  verify(w.p,3,v,slot,s.sharedStack)
  local k=H.move(s,w.p,3,4,amount,slot)
  if k<amount then w.block=true end
  if k>0 then
    s.seq=s.seq+1
    w.last,w.sent,w.load,w.emptySince=s.seq,w.sent+k,w.load+k,nil
    s.sharedStack,s.shared=s.sharedStack-k,s.shared-k
    if redistributing then
      w.stolen,s.stolen,s.ops=w.stolen+k,s.stolen+k,s.ops+1
    else
      s.total=s.total+k
    end
  end
  return k
end

local function dispatch(v,slot,n,pool)
  s.sharedStack=n
  while s.sharedStack>0 and s.moves<C.maxMoves do
    pool=pool or plan(math.min(C.batch,s.sharedStack))
    if #pool==0 then return end
    local attempted=false
    for _,r in ipairs(pool) do
      if s.moves>=C.maxMoves then return end
      if r.want>0 then
        attempted=true
        send(r.w,v,slot,r.want,false)
      end
    end
    if not attempted then return end
    pool=nil
  end
end

-- Only stage a new stack when the dedicated channel was drained.
local function stage(p,side,dest,v,n)
  local k=H.move(s,p,side,dest,n,v.slot,C.bufferSlot)
  if k>0 then
    s.shared,s.sharedStack=k,k
    verify(s.master,4,v,C.bufferSlot,k)
  end
  return k
end

local function targets()
  local pool,total={},0
  for _,w in ipairs(s.workers) do
    if w.ready and not w.block then
      pool[#pool+1]=w
      total=total+w.load
    end
  end
  if #pool<2 then return end
  table.sort(pool,function(a,b)
    if a.load==b.load then return a.id<b.id end
    return a.load>b.load
  end)
  if pool[1].load-pool[#pool].load<C.rebalanceMinDelta then return end
  local donors,receivers={},{}
  for i,w in ipairs(pool) do
    local goal=math.min(C.limit,math.floor(total/#pool)+(i<=total%#pool and 1 or 0))
    if w.load>goal then donors[#donors+1]={w=w,goal=goal}
    elseif w.load<goal then receivers[#receivers+1]={w=w,left=goal-w.load} end
  end
  return donors,receivers
end

local function rebalance()
  local donors,receivers=targets()
  if not donors then return end
  for _,d in ipairs(donors) do
    local w=d.w
    local inv=H.read(s,w.p,4,true)
    w.load=inv.total
    table.sort(inv,function(a,b) return a.size>b.size end)
    for _,v in ipairs(inv) do
      if s.moves>=C.maxMoves-1 then return end
      if w.load<=d.goal then break end
      local need=0
      for _,r in ipairs(receivers) do
        if not r.w.block then need=need+r.left end
      end
      if need==0 then return end
      if movable(v) then
        local check=H.slot(s,w.p,4,v.slot)
        if movable(check) and H.same(check,v) then
          local n=stage(w.p,4,3,v,math.min(need,w.load-d.goal,check.size,C.batch))
          if n>0 then
            w.load,w.given=w.load-n,w.given+n
            for _,r in ipairs(receivers) do
              if s.shared==0 or s.moves>=C.maxMoves then break end
              if r.left>0 and not r.w.block then
                r.left=r.left-send(r.w,v,C.bufferSlot,math.min(s.shared,r.left),true)
              end
            end
            D.log(("Rebalance %s %d/%d"):format(w.id:sub(1,8),n-s.shared,n))
            if s.shared>0 then return end
          end
        end
      end
    end
  end
end

local cursor,nextInput,nextBalance=1,0,0
local function poll()
  local budget=C.pollBudget
  for i=1,#s.workers do
    if budget==0 then break end
    if cursor>#s.workers then cursor=1 end
    local w=s.workers[cursor]
    cursor=cursor+1
    local interval=w.load>0 and C.pollActive or C.pollIdle
    if now()-w.sampled>=interval then
      H.poll(s,w)
      budget=budget-1
    end
  end
end

local function process(src,shared)
  for _,v in ipairs(shared) do
    dispatch(v,v.slot,v.size)
    if s.sharedStack>0 then return end
  end
  if src.total==0 and shared.total==0 and C.rebalance and now()>=nextBalance then
    rebalance()
    nextBalance=now()+(s.moves>0 and C.rebalanceCooldown or C.rebalanceInterval)
    return
  end
  for _,v in ipairs(src) do
    while v.size>0 and s.moves<C.maxMoves-1 do
      local pool=plan(math.min(C.batch,v.size))
      local need=0
      for _,r in ipairs(pool) do need=need+r.want end
      if need==0 then return end
      local t=now()
      local k=stage(s.master,1,4,v,need)
      s.fillMs=s.fillMs+(now()-t)*1000
      if k==0 then break end
      s.source,v.size=s.source-k,v.size-k
      dispatch(v,C.bufferSlot,k,k==need and pool or nil)
      if s.shared>0 then return end
    end
  end
end

local function cycle()
  s.reads,s.moves,s.fillMs,s.sendMs=0,0,0,0
  local t=now()
  poll()
  s.readMs=(now()-t)*1000
  if not s.master then s.source,s.shared=0,0 return end
  if now()<nextInput then return end
  local src=H.read(s,s.master,1,true)
  local shared=H.read(s,s.master,4,true)
  s.source,s.shared=src.total,shared.total
  s.readMs=(now()-t)*1000
  nextInput=now()+(s.source+s.shared>0 and C.inputActive or C.inputIdle)
  t=now()
  process(src,shared)
  s.sendMs=math.max(0,(now()-t)*1000-s.fillMs)
end

local function run()
  local scan,draw,rate,last=0,0,now(),0
  D.log("Start 1.7.1")
  while true do
    if now()>=scan then
      H.scan(s)
      -- Prime every new worker before assigning the first batch.
      for _,w in ipairs(s.workers) do
        if not w.ready then H.poll(s,w) end
      end
      scan,nextInput=now()+C.scan,0
    end
    local t=now()
    cycle()
    s.cycle=(now()-t)*1000
    if now()-rate>=2 then
      s.rate=(s.total-last)/(now()-rate)
      s.peak=math.max(s.peak,s.rate)
      rate,last=now(),s.total
    end
    if now()>=draw then D.render(s) draw=now()+C.render end
    local e=event.pull(C.tick)
    if e=="interrupted" then return end
    if e=="component_added" or e=="component_removed" then scan=0 end
  end
end
local ok,err=pcall(run)
if not ok then s.error(err) print(err) end
D.log("Stop 1.7.1")
print("Stopped. Delivered "..s.total..", redistributed "..s.stolen)
