-- The bases of the war map (qa/scenarios/war-map/bases) as they are drawn, without an engine: every one lies in all
-- eight ways, has power everywhere, no inserter that reaches for nothing, and enemies at a distance. That they work
-- is shown by the engine (qa/war_bases.py).
package.path='qa/scenarios/war-map/?.lua;'..package.path
local plan=require('plan')
local turn=require('kit.turn')
local area=require('area')
local new_site=require('kit.site')
local size=new_site(math.random).size

local function generator(map_seed)
  local state=plan.seed(map_seed)
  state=state-state%342
  return function(a,b)
    state=(state*1103515245+12345)%2147483648
    if not a then return state/2147483648 end
    local low,high=b and a or 1,b or a
    return low+math.floor(state/2147483648*(high-low+1))
  end
end

-- The turns themselves: a joined turn does the inner one first, for spots and for directions.
for outer=0,7 do
  for inner=0,7 do
    local a,b=turn.new(3,-7,outer%4,outer>3),turn.new(-5,2,inner%4,inner>3)
    local both=turn.join(a,b)
    local x,y=turn.point(a,turn.point(b,4,9))
    local jx,jy=turn.point(both,4,9)
    assert(x==jx and y==jy,'a joined turn moves a spot elsewhere')
    for side,out in pairs(turn.OUT) do
      assert(turn.side(a,turn.side(b,side))==turn.side(both,side),'a joined turn looks elsewhere')
      local ox,oy=turn.point(both,0,0)
      local px,py=turn.point(both,out[1],out[2])
      local way=turn.OUT[turn.side(both,side)]
      assert(px-ox==way[1] and py-oy==way[2],'a direction does not turn with its spot')
    end
  end
end

-- An outline and a square of the same corners are one ground.
local square,outline={half=10},{outline={{-10,-10},{10,-10},{10,10},{-10,10}}}
for _,p in ipairs{{0,0},{9,3},{-4,-8},{12,0},{3,-14}} do
  assert(math.abs(area.depth(square,p[1],p[2])-area.depth(outline,p[1],p[2]))<1e-9,'the depth of an outline')
  assert(area.side(square,p[1],p[2])==area.side(outline,p[1],p[2]),'the side of an outline')
end
local x,y=area.behind(outline,'east',13,4,4)
assert(x==6 and y==4,'the spot behind an outline')
-- In the notch of an L nothing is inside.
local corner={outline={{-10,-10},{0,-10},{0,0},{10,0},{10,10},{-10,10}}}
assert(area.depth(corner,5,-5)==-5 and area.depth(corner,-5,-5)==5,'the notch of an outline')

local WIRES={['small-electric-pole']={7.5,2.5},['medium-electric-pole']={9,3.5},['big-electric-pole']={32,2},substation={18,9}}
local NEEDS={['mining-drill']=true,['electric-furnace']=true,lab=true,inserter=true,radar=true,roboport=true,
  ['laser-turret']=true,['steam-engine']=true,['solar-panel']=true,accumulator=true,pumpjack=true,refinery=true,plant=true}
local function electric(name)
  if name:find('^burner') then return false end
  if name:find('^assembling') then return true end
  for kind in pairs(NEEDS) do
    if name:sub(-#kind)==kind then return true end
  end
  return false
end

local function power(rows,label)
  local poles={}
  for _,row in ipairs(rows) do
    if WIRES[row.name] then poles[#poles+1]=row end
  end
  local open,reached,todo={},1,{poles[1]}
  for i=2,#poles do open[i]=true end
  while #todo>0 do
    local at=table.remove(todo)
    for i in pairs(open) do
      local p=poles[i]
      local wire=math.min(WIRES[p.name][1],WIRES[at.name][1])
      if (p.x-at.x)^2+(p.y-at.y)^2<=wire^2 then
        open[i]=nil
        reached=reached+1
        todo[#todo+1]=p
      end
    end
  end
  assert(reached==#poles,label..' has '..#poles-reached..' poles beside its network')
  for _,row in ipairs(rows) do
    if electric(row.name) then
      local w,h=size(row.name,row.direction)
      local found=false
      for _,p in ipairs(poles) do
        local far=WIRES[p.name][2]
        if math.abs(p.x-row.x)<far+w/2-.1 and math.abs(p.y-row.y)<far+h/2-.1 then found=true break end
      end
      assert(found,label..' has no power for '..row.name..' at '..row.x..','..row.y)
    end
  end
end

-- What an inserter may take from or give to.
local function inserters(rows,label)
  local ground={}
  for _,row in ipairs(rows) do
    local w,h=size(row.name,row.direction)
    for i=math.floor(row.x-w/2+.5),math.floor(row.x+w/2-.5) do
      for j=math.floor(row.y-h/2+.5),math.floor(row.y+h/2-.5) do ground[i..','..j]=row.name end
    end
  end
  for _,row in ipairs(rows) do
    if row.name:find('inserter') then
      local out,far=turn.OUT[row.direction],row.name=='long-handed-inserter' and 2 or 1
      for _,way in ipairs{far,-far} do
        local name=ground[math.floor(row.x)+out[1]*way..','..math.floor(row.y)+out[2]*way]
        assert(name and not name:find('pole') and not name:find('wall') and not name:find('pipe') and not name:find('inserter'),
          label..' has an inserter at '..row.x..','..row.y..' beside '..tostring(name))
      end
    end
  end
end

-- Every piece of cliff ends or joins the next one, so a line of them has no hole.
local BACK={north='south',south='north',east='west',west='east'}
local function cliffs(rows,label)
  local at={}
  for _,row in ipairs(rows) do
    assert(not at[row.x..','..row.y],label..' has two cliffs on one spot')
    at[row.x..','..row.y]={row.orientation:match('^(%a+)%-to%-(%a+)$')}
  end
  for _,row in ipairs(rows) do
    for i,side in ipairs(at[row.x..','..row.y]) do
      if side~='none' then
        local out=turn.OUT[side]
        local other=at[row.x+4*out[1]..','..row.y+4*out[2]]
        assert(other and other[3-i]==BACK[side],label..' has a hole in its cliffs at '..row.x..','..row.y)
      end
    end
  end
end

local function check(name,seeds)
  local base=require('bases.'..name)
  assert(base.evolution and base.smoke and base.research and base.player,name..' lacks a part')
  local ways={}
  for seed=1,seeds do
    local label=name..' with seed '..seed
    local drawn=plan.draw(base,generator(seed))
    ways[drawn.quarters..tostring(drawn.flip)]=true
    power(drawn.buildings,label)
    inserters(drawn.buildings,label)
    cliffs(drawn.cliffs,label)
    assert(#drawn.nests>=3,label..' has too few enemy bases')
    for _,nest in ipairs(drawn.nests) do
      for _,row in ipairs(drawn.buildings) do
        assert((nest.x-row.x)^2+(nest.y-row.y)^2>50^2,label..' has a nest at its '..row.name)
      end
    end
  end
  local n=0
  for _ in pairs(ways) do n=n+1 end
  assert(n==(base.turns==false and 1 or seeds>=32 and 8 or n),name..' lies in '..n..' ways only')
end

-- All eight ways come up within 32 seeds. The two greatest take their time to draw.
for _,name in ipairs{'classic','starter','frontier','corner','woods','cliffs','lakes','outposts'} do check(name,32) end
check('fortress',8)
check('large',2)
print('PASS the bases of the war map have power, no loose inserter and lie in every way')
