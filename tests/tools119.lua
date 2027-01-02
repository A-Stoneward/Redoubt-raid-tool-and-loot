-- texlua tests/raid20.lua tools119
return function(a,names)
    local env,output=a.env,a.Print
    assert(loadfile('RedoubtRaidTool/Core.lua','t',env))('RRT',a)
    a.Print=output
    local help=a.Help:lower()
    -- Run real startup. A missing first module in an ipairs initializer would
    -- silently prevent both remaining tools from receiving events.
    env.SlashCmdList={};env.RedoubtRaidDB=a.db
    a.eventFrame:OnEvent('ADDON_LOADED','RRT')
    local ready,inv=a.Readiness,a.Invites
    assert(a.db and ready.frame and ready.registered and inv.frame)
    a.SyncRaid(false)
    assert(a.Loot.frame and a.Loot.ReceiptMessage and a.HistoryFingerprint.Audit)
    assert(not a.Standby and not a.Reports and not a.TradeWindow)
    assert(loadfile('tests/ui96.lua'))()(a,nil,true)
    local t,cmd=a.ToolsUI,env.SlashCmdList.REDOUBTRAID
    assert(cmd('tools') and t.page:IsVisible())
    assert(t.tab=='ready' and t.panels.ready:IsVisible() and not t.panels.invite:IsVisible())
    assert(not t.ShowStats and not t.ShowAudit)
    local ledger=a.Data().ledger
    local count=#ledger
    for _,id in ipairs({'standby','trade','stats','audit'}) do
        assert(not t.tabs[id] and not t.panels[id] and not a.OfficerTools.commands[id])
        assert(not help:find('/rr '..id,1,true))
        assert(not cmd(id))
    end
    assert(not cmd('standby award 5 Test'))
    assert(cmd('ready') and ready.nonce)
    ready.frame:OnEvent('CHAT_MSG_ADDON',ready.prefix,
        'A;'..ready.nonce..';1.1.18;25;0;6;ready;2;3','RAID',names[2])
    assert(t.output:GetText():find('repair 25%',1,true),t.output:GetText())
    t.tabs.invite.scripts.OnClick()
    assert(t.tab=='invite' and not t.panels.ready:IsVisible() and t.panels.invite:IsVisible())
    assert(cmd('inv keyword join') and cmd('invite on'))
    assert(t.keywordEdit:GetText()=='join' and inv.Config().enabled)
    inv.frame:OnEvent('CHAT_MSG_WHISPER','join',names[22])
    assert(#inv.queue==1 and inv.queue[1]==names[22],t.output:GetText())
    t.tabs.ready.scripts.OnClick()
    assert(t.panels.ready:IsVisible() and not t.panels.invite:IsVisible())
    a.OfficerTools.ProfileChanged()
    assert(not ready.nonce and not next(ready.results) and not next(inv.queue))
    assert(#a.Data().ledger==count and not a.OfficerTools.Profile().standby)
    print('PASS: retired officer tools, startup, readiness replies, whisper invites and profile reset')
end
