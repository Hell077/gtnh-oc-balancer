-- Run from repo root with lua tests/run.lua. No Minecraft required.
local realDofile,output=dofile,print
local clock,devices,hook,screen
local function list()
  local keys={}
  for id in pairs(devices) do keys[#keys+1]=id end
  table.sort(keys)
  local i=0
  return function() i=i+1 return keys[i] end
end
package.loaded.component={list=list,proxy=function(id) return devices[id] end,
  gpu={getResolution=function() return 80,25 end,setBackground=function() end,
  setForeground=function() end,set=function(_,y,text) screen[y]=text end}}
package.loaded.term={clear=function() end}
package.loaded.filesystem={exists=function() return false end}
package.loaded.computer={uptime=function() return clock end}
package.loaded.event={pull=function()
  clock=clock+1
  return hook and hook(clock) or "interrupted"
end}
function dofile(path)
  local mod=realDofile((path:gsub("^/home/","")))
  if path:find("dashboard") then mod.log=function() end end
  return mod
end
local function run(title,input,loads,expected,opt)
  opt=opt or {}
  clock,devices,screen,hook=0,{},{},nil
  local src,shared,workers={input},{0},{}
  local calls=0
  local function proxy(bus,master)
    local inventories=master and {[1]=src,[4]=shared} or {[3]=shared,[4]=bus}
    local function stack(side,i)
      local name=opt.circuit and "gregtech:gt.integrated_circuit" or "minecraft:log"
      return {name=name,label=name,damage=0,size=inventories[side][i] or 0}
    end
    return {
      getInventoryName=function(side)
        if master then return ({[1]="tile.IronChest",[4]="tile.enderchest"})[side] end
        return ({[3]="tile.enderchest",[4]="gt.blockmachines"})[side]
      end,
      getInventorySize=function() return 4 end,
      getStackInSlot=stack,
      getAllStacks=function(side)
        return {getAll=function()
          local raw={}
          for i=1,4 do
            local v=stack(side,i)
            if not opt.sparse or v.size>0 then raw[i-(opt.base or 0)]=v end
          end
          return raw
        end}
      end,
      transferItem=function(a,b,n,i,j)
        calls=calls+1
        local from,to=inventories[a],inventories[b]
        j=j or 1
        local k=math.min(from[i] or 0,n,opt.partial or 64)
        if opt.block==to then k=0 end
        from[i],to[j]=(from[i] or 0)-k,(to[j] or 0)+k
        return k
      end
    }
  end
  devices.master=proxy(nil,true)
  if opt.duplicate then devices.extra=proxy(nil,true) end
  for i,v in ipairs(loads) do
    workers[i]={v}
    devices["w"..i]=proxy(workers[i])
  end
  if opt.blockFirst then opt.block=workers[1] end
  if opt.hot then
    local saved=devices.w4
    devices.w4=nil
    hook=function(t)
      if t==1 then devices.w4=saved src[1]=64 return "component_added" end
      return "interrupted"
    end
  end
  local stopped
  print=function(msg) stopped=msg end
  realDofile("balancer15/main.lua")
  print=output
  assert(stopped and stopped:match("^Stopped") and screen[1],title)
  local result={}
  for i,v in ipairs(workers) do result[i]=v[1] end
  assert(table.concat(result,",")==expected,title.." got "..table.concat(result,","))
  assert(shared[1]==0 and src[1]==(opt.left or 0),title.." pending")
  if opt.moves then assert(calls==opt.moves) end
  output("PASS "..title.." -> "..expected.." ("..calls.." moves)")
end
run("startup",5,{0,0,0,0},"2,1,1,1")
run("zero based",64,{0,0,0,0},"16,16,16,16",{base=1})
run("sparse",64,{0,4,8,12},"22,22,22,22",{sparse=true})
run("one pass",0,{0,0,0,64},"16,16,16,16",{moves=4})
run("uneven",0,{100,20,40,0},"40,40,40,40")
run("circuit",0,{0,0,0,64},"0,0,0,64",{circuit=true,moves=0})
run("partial",8,{0,0,0,0},"2,2,2,2",{partial=4})
run("blocked",4,{0,0,0,0},"0,2,1,1",{blockFirst=true})
run("full",64,{256,256,256,256},"256,256,256,256",{left=64})
run("duplicate master",64,{0,0},"0,0",{duplicate=true,left=64})
run("hot plug",0,{0,0,0,0},"16,16,16,16",{hot=true})
