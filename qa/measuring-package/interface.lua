-- What a measuring package of the mod tells the scene beside its status (qa/measuring_package.py).
-- It only reads: a war goes the same with it and without it.
local bases=require('field.bases')
local ordered=require('field.ordered')
local targets=require('campaign.wave_targets')

remote.add_interface('factorio-enemy-director-qa',{
  -- For each base with a living nest: the targets its next wave could take, those of them that stand
  -- open (no turret it knows fires at them, nor on the way there), and how many of the open ones it
  -- was told by another base.
  bases=function()
    local s,rows=storage.fed_combat,{}
    for _,id in ipairs(ordered.keys(s and s.bases or {})) do
      local base=s.bases[id]
      if bases.home(s,base,{position=base.anchor,surface=game.surfaces.nauvis}) then
        local row={id=id,targets=0,open=0,told=0}
        for _,target in ipairs(targets.candidates(s,id,game.tick)) do
          row.targets=row.targets+1
          if target.seen_turrets==0 and not target.last then
            row.open=row.open+1
            if target.card.hops>0 then row.told=row.told+1 end
          end
        end
        rows[#rows+1]=row
      end
    end
    return rows
  end,
  -- The rows of the trace (trace.lua), oldest first; none in a package without it.
  trace=function() return storage.fed_trace or {} end
})
