local gpu = require("component").gpu
local now = require("computer").uptime
local fs = require("filesystem")
local D = {}
local path = "/home/balancer15/balancer.log"
function D.log(msg)
  pcall(function()
    if fs.exists(path) and fs.size(path)>131072 then
      if fs.exists(path..".old") then fs.remove(path..".old") end
      fs.rename(path,path..".old")
    end
    local f=assert(io.open(path,"a"))
    f:write(("[%8.1f] %s\n"):format(now(),tostring(msg)))
    f:close()
  end)
end

local cache,oldW,oldH={}
function D.render(s)
  local width,height=gpu.getResolution()
  if oldW~=width or oldH~=height then
    cache,oldW,oldH={},width,height
    gpu.setBackground(0x091622)
    require("term").clear()
  end
  local y=1
  local function line(color,fmt,...)
    if y>height then return end
    local text=string.format(fmt,...):gsub("[^ -~]","?"):sub(1,width)
    local key=color..text
    if cache[y]~=key then
      gpu.setForeground(color)
      gpu.set(1,y,text..string.rep(" ",width-#text))
      cache[y]=key
    end
    y=y+1
  end
  local blue,white,green,amber,red=0x62dcff,0xe1ecf4,0x68e6ad,0xffcb69,0xff827c
  local online,queued=0,0
  for _,w in ipairs(s.workers) do
    if w.ready then online=online+1 queued=queued+w.load end
  end
  line(s.master and blue or red,"GTNH OC 1.7.1 | %s | Workers %d/%d",s.masterStatus,online,#s.workers)
  line(white,"Input %d | Shared %d | Queued %d",s.source,s.shared,queued)
  line(green,"Delivered %d | Stolen %d | Steals %d",s.total,s.stolen,s.ops)
  line(white,"Items/s %.1f | Peak %.1f | Avg %.1f",s.rate,s.peak,s.total/math.max(1,now()-s.start))
  line(blue,"Worker   State     Queue  Empty    Sent   Took   Gave")
  local rows=math.max(1,height-10)
  local pages=math.max(1,math.ceil(#s.workers/rows))
  local page=math.floor((now()-s.start)/5)%pages
  for i=page*rows+1,math.min(#s.workers,(page+1)*rows) do
    local w=s.workers[i]
    local status=not w.ready and "OFFLINE" or w.block and "BLOCKED"
      or w.load==0 and "EMPTY" or "QUEUED"
    local color=(not w.ready or w.block) and red or w.load==0 and amber or green
    local idle=w.emptySince and ("%.0fs"):format(now()-w.emptySince) or "-"
    line(color,"%-8s %-8s %6s %6s %7d %6d %6d",w.id:sub(1,8),status,
      w.ready and tostring(w.load) or "-",idle,w.sent,w.stolen,w.given)
  end
  line(blue,"Cycle %.0fms | Reads %d | Moves %d",s.cycle,s.reads,s.moves)
  line(white,"ms: Poll %.0f | Fill %.0f | Send %.0f",s.readMs,s.fillMs,s.sendMs)
  line(white,"Page %d/%d | Errors %d | Ctrl+C stop",page+1,pages,s.errors)
  if s.err then line(red,"Last: %s",s.err) end
  while y<=height do line(white,"") end
  gpu.setForeground(white)
end
return D
