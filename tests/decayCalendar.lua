-- texlua tests/decayCalendar.lua
local now,offset
function GetServerTime()return now end
local function wall()
    local t=os.date('!*t',now+offset)
    return {year=t.year,month=t.month,monthDay=t.day,hour=t.hour,minute=t.min}
end
function GetGameTime()local t=wall();return t.hour,t.minute end
local a={Compat={}}
assert(loadfile('RedoubtRaidTool/DecayReminder.lua'))('RRT',a)
local res=0
for _,h in ipairs({-11,-8,-1,0,1,2,5.5,9,10,12,13,14})do
 offset=h*3600
 for week=-180,180,1 do
   local reset=1798603200+3600+week*604800
   for _,s in ipairs({-604801,-1,0,1,3599,86400,604799}) do
      now=reset+s-offset
      for _,legacy in ipairs({true,false}) do
         if not legacy or h<12 then
             C_DateAndTime=not legacy and {GetCurrentCalendarTime=wall} or nil
             local boundary,z=a.DecayReminder.Week()
             assert(boundary==reset+math.floor(s/604800)*604800 and z==offset)
             res=res+1
         end
      end
   end
 end
end
print('Validated',res,'time zone and date cases')
-- A failing calendar falls back to realm hours. No clock means no weekly decision.
C_DateAndTime={GetCurrentCalendarTime=function()error('not ready') end}
offset=3600
assert(a.DecayReminder.Week())
GetGameTime=nil
assert(not a.DecayReminder.Week())
