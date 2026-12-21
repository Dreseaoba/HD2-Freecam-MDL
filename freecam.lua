-- HD2-Addon: mods/iaslab/freecam
-- MDL3 ship camera. Keep the view in world space while the game animates its parent.
local mod={name="Freecam",version="1.2.2",author="Freecam",
    description="MDL3 free camera / F10 / IJKL / [ ] / arrows / wheel / F6 save / F7 load / P confirm"}
local S=stingray or _G
local A,W,U,C=S.Application,S.World,S.Unit,S.Camera
local V,M,Q=S.Vector3,S.Matrix4x4,S.Quaternion
local K,B=S.Keyboard or Keyboard,S.Mouse or Mouse
local active,menu,keys,wheel,lastError,bindingsAPI
local toggleDown=false
local refresh=0

-- Append only state changes and errors, never key or mouse data.
local function log(text)
    local line="[Freecam] "..tostring(text)
    local dir=os and os.getenv and os.getenv("APPDATA")
    if dir and io and io.open then
        local f,why=io.open(dir.."\\Arrowhead\\Helldivers2\\ias_freecam.log","a")
        if f then
            local ok,err=f:write(line,"\n")
            local closed,problem=f:close()
            if ok and closed then return end
            why=err or problem
        end
        line=line.." warning: "..tostring(why)
    end
    if print then print(line) end
end

local bindings={
    {"toggle","开启 / 退出","f10"},{"forward","前进","i"},{"back","后退","k"},
    {"left","左移","j"},{"right","右移","l"},{"rise","上升","open bracket"},{"fall","下降","close bracket"},
    {"yawL","向左转","left"},{"yawR","向右转","right"},
    {"pitchU","向上看","up"},{"pitchD","向下看","down"},
    {"save","保存镜头","f6"},{"load","读取镜头","f7"},
    {"guide","显示 / 隐藏键位","backslash"}
}
-- Use the old toggle choice only when the native binding menu is unavailable.
local toggleKeys={"f10","f9","f8","f7","f6","f5","f11","home","end","insert","delete"}
local actions={}
local resetID="ias_freecam.restore_defaults"
local resetMenu,resetFailed
local profile=0
local profilePath=os and os.getenv and os.getenv("APPDATA")
if profilePath then profilePath=profilePath.."\\Arrowhead\\Helldivers2\\ias_freecam_profile.txt" end

-- Older hosts may expose only read access to native bindings.
local function loadProfile()
    if not (profilePath and io and io.open) then return end
    local file=io.open(profilePath,"r")
    if not file then return end
    local n=tonumber(file:read("*l"))
    file:close()
    if n and n>=0 and n<1000000 and n==math.floor(n) then profile=n
    else log("warning: invalid Freecam profile number") end
end

-- Persist the new group before replacing any live bindings.
local function newProfile()
    local file=assert(io.open(assert(profilePath),"w"))
    local ok,err=file:write(tostring(profile+1),"\n")
    local closed,why=file:close()
    assert(ok and closed,err or why)
    profile=profile+1
    actions={}
    log("switching to binding profile "..profile)
end
local symbols={
    ["open bracket"]="[",["close bracket"]="]",["left bracket"]="[",["right bracket"]="]",
    ["left parenthesis"]="(",["right parenthesis"]=")",minus="-",equals="=",comma=",",
    period=".",slash="/",backslash="\\",semicolon=";",apostrophe="'",grave="`",
    left="左方向键",right="右方向键",up="上方向键",down="下方向键",
    ["back slash"]="\\"
}

-- MDL3 API 3 exposes is_down but may omit binding(). Read only our own saved rows.
local savedKeys={}
local function refreshLabels()
    if not next(actions) then savedKeys={}; return end
    if bindingsAPI and type(bindingsAPI.binding)=="function" then return end
    local root=os and os.getenv and os.getenv("LOCALAPPDATA")
    if not (root and io and io.open) then return end
    local f,why=io.open(root.."\\MDL\\Helldivers2\\MDL.cfg","r")
    if not f then
        if not mod.labelWarning then log("warning: key labels "..tostring(why)); mod.labelWarning=true end
        return
    end
    local data,err=f:read("*a")
    f:close()
    if not data then log("warning: key labels "..tostring(err)); return end
    if not data:match("bindings%s*=%s*{") or not data:match("}%s*$") then return end
    local result={}
    for id,body in data:gmatch('%["(iaslab%.freecam%.[%w_.]+)"%]%s*=%s*(%b{})') do
        local button=body:match('button%s*=%s*"([^"]+)"')
        local device=body:match('device%s*=%s*"([^"]+)"')
        if button then
            result[id]=(device and device~="keyboard") and (device.." "..button) or button
        end
    end
    savedKeys=result
end

-- Share the displayed binding between the native menu and the camera overlay.
local function keyLabel(api,id,b)
    local button=savedKeys[id] or b.fallback or b[3]
    if id and api and type(api.binding)=="function" then
        local ok,mapping=pcall(api.binding,id)
        if ok and type(mapping)=="table" then
            button=mapping.button or button
        elseif ok and type(mapping)=="string" and mapping~="" then
            button=mapping
        elseif not ok and not b.warned then
            b.warned=true
            log("warning: binding label "..id.." "..tostring(mapping))
        end
    end
    local key=tostring(button):lower():gsub("^cursor ","")
    return symbols[key] or key:upper()
end

-- MDL v3 requests labels lazily, including during registration.
local function actionLabel(api,id,b)
    local function label()
        return b[2].."  "..keyLabel(api,actions[b[1]] and id,b)
    end
    if (tonumber(api.version) or 0)>=3 then
        return label
    end
    return b[2].."  "..keyLabel(api,id,b)
end

-- Version 3 expects category and label functions, older hosts take strings.
local function caption(api,text)
    if (tonumber(api.version) or 0)>=3 then
        return function() return text end
    end
    return text
end

-- Use a self-clearing option, supported by MDL's in-game settings page.
local function registerReset()
    local m=rawget(_G,"ModOptionsMenu") or ModOptionsMenu
    if not (m and m.register_option and m.get and m.set) then return end
    local ok,why=m.register_option(resetID,{mod="Freecam",type="toggle",
        label="恢复默认键位 / Reset keys",default=false,value=false,
        description="仅重置 Freecam 的 14 项按键。若菜单仍显示旧键位，请重启游戏。"})
    if not ok then
        resetFailed=true
        log("warning: reset registration "..tostring(why))
        return
    end
    resetMenu=m
    log("reset ready, set_binding="..type(bindingsAPI and bindingsAPI.set_binding))
end

-- MDL's clear action removes the override. An absent mapping uses our hardware default.
local function isDefault(api,id,b)
    local v,why=api.binding(id)
    if v==nil or v==false then
        assert(not why,tostring(why))
        return true
    end
    if type(v)=="table" then
        if v.device and v.device~="keyboard" then return false end
        return v.button==b[3] and (not v.mode or v.mode=="hold")
    end
    return v==b[3]
end

-- Keep existing row IDs so MDL can display and edit the same bindings after a reset.
local function writeDefaults(api)
    local methods={}
    for name,fn in pairs(api) do
        if type(fn)=="function" then methods[#methods+1]=tostring(name) end
    end
    table.sort(methods)
    log("binding API: "..table.concat(methods,","))
    assert(type(api.binding)=="function","no binding readback")
    for _,b in ipairs(bindings) do
        local id=actions[b[1]]
        if id and not isDefault(api,id,b) then
            local ok,why
            if type(api.clear_binding)=="function" then
                ok,why=api.clear_binding(id)
            elseif type(api.reset_binding)=="function" then
                ok,why=api.reset_binding(id)
            elseif type(api.set_binding)=="function" then
                ok,why=api.set_binding(id,{device="keyboard",button=b[3]})
            else
                error("no per-action reset API for "..id)
            end
            assert(ok~=false and not (ok==nil and why),id.." "..tostring(why))
            assert(isDefault(api,id,b),"reset readback failed for "..id)
            log("reset verified "..id)
        end
    end
end

-- Write only registered Freecam actions. Never reset the host's global bindings.
local function resetKeys()
    if bindingsAPI and next(actions) then
        local ok,why=pcall(writeDefaults,bindingsAPI)
        if not ok then
            log("warning: "..tostring(why))
            newProfile()
            log("warning: hardware defaults active, binding menu requires restart")
        end
    end
    if menu then assert(menu.set("ias_freecam.toggle",1)~=false,"toggle reset refused") end
    refresh=0
    toggleDown=false
    if next(actions) then log("reset readback complete") end
end

-- Match the ModBindingsMenu registration used by Battlefield feedback.
local function register()
    local api=rawget(_G,"ModBindingsMenu") or ModBindingsMenu
    if api and api.register_binding and api.is_down then
        local count=0
        for _,b in ipairs(bindings) do
            local id="iaslab.freecam."..(profile>0 and "p"..profile.."." or "")..b[1]:lower()
            local ok,result,err=pcall(api.register_binding,id,actionLabel(api,id,b),nil,
                {category=caption(api,"Freecam"),default=b[3]})
            if ok and result==true then
                actions[b[1]]=id
                count=count+1
            else log("warning: binding "..id.." "..tostring(err or result)) end
        end
        bindingsAPI=api
        log("native bindings accepted="..count.."/"..#bindings.." API="..tostring(api.version))
        if actions.toggle then return end
    end
    if menu then return end
    local m=rawget(_G,"ModOptionsMenu") or ModOptionsMenu
    if not (m and m.register_option and m.get) then return end
    local labels={}
    for i,name in ipairs(toggleKeys) do labels[i]=name:upper() end
    local ok,err=m.register_option("ias_freecam.toggle",
        {mod="Freecam",type="choice",choices=labels,label="开启 / 退出",value=1,default=1})
    if ok then menu=m else log("warning: toggle registration "..tostring(err)) end
end

-- Keep hardware defaults for hosts without a working binding backend.
local function readKeys()
    if not menu and not bindingsAPI then register() end
    local map,used={},{}
    for _,b in ipairs(bindings) do
        local name=b[3]
        if menu and b[1]=="toggle" then
            name=toggleKeys[tonumber(menu.get("ias_freecam.toggle"))] or name
        end
        local id=K.button_index(name)
        if not id and (name=="left" or name=="right" or name=="up" or name=="down") then
            id=K.button_index("cursor "..name)
        end
        -- Preserve legacy toggle choices even when they occupy a preset shortcut.
        if menu and used[id] and (b[1]=="save" or b[1]=="load") then
            name="f8"
            id=K.button_index(name)
        end
        b.fallback=name
        assert(id and not used[id],"unavailable or duplicate key "..name)
        map[b[1]],used[id]=id,true
    end
    keys=map
end

-- An explicit MDL binding owns its action, including a deliberately cleared key.
local function bound(action)
    local id=actions[action]
    if not id then return nil end
    local api=bindingsAPI
    local ok,value=pcall(api.is_down,id)
    if not ok then
        log("warning: "..id.." "..tostring(value))
        actions[action]=nil
        return nil
    end
    if value==nil then return nil end
    if value==true or (type(value)=="number" and value>0.5) then return true end
    if type(api.binding_info)=="function" then
        local okInfo,info=pcall(api.binding_info,id)
        if okInfo and type(info)=="table" and info.backend=="extended" then return false end
        if not okInfo then log("warning: binding_info "..tostring(info)); api=nil end
    end
    if api and type(api.binding)=="function" then
        local okMap,mapping=pcall(api.binding,id)
        if okMap and mapping~=nil and mapping~=false then return false end
        if not okMap then log("warning: binding "..tostring(mapping)) end
    end
    return nil
end

-- Cache only numbers across frames. Stingray vectors are temporary.
local function xyz(v)
    local t={V.x(v),V.y(v),V.z(v)}
    for i=1,3 do assert(math.abs(t[i])<1e7,"invalid coordinate") end
    return t
end

-- Compare a published axis or translation against the candidate camera.
local function dist(a,b)
    return (a[1]-b[1])^2+(a[2]-b[2])^2+(a[3]-b[3])^2
end

-- Resolve coincident ship cameras by their rendered basis, as in probe 0.1.1.
local function acquire()
    local w=assert(A.main_world(),"no world")
    local view=assert(W.debug_camera_pose(w),"no rendered view")
    local p,f,up=xyz(M.translation(view)),xyz(M.forward(view)),xyz(M.up(view))
    local units=W.units(w)
    assert(type(units)=="table" and #units<=32768,"invalid unit list")
    local matches,exact={},{}
    for _,u in ipairs(units) do
        if U.alive(u) and U.num_cameras(u)==1 then
            local c=U.camera(u,1)
            if c and dist(xyz(C.world_position(c)),p)<=1e-6 then
                local pose=C.world_pose(c)
                local err=dist(xyz(M.forward(pose)),f)+dist(xyz(M.up(pose)),up)
                if err<1e-4 then
                    matches[#matches+1]=u
                    if err==0 and dist(xyz(M.translation(pose)),p)==0 then exact[#exact+1]=u end
                end
            end
        end
    end
    local u=assert((#exact==1 and exact[1]) or (#matches==1 and matches[1]),"no unique camera")
    local c=U.camera(u,1)
    local lens=C.vertical_fov(c)
    assert(lens>0 and lens<math.pi,"invalid lens")
    return {w=w,u=u,c=c,pos=p,yaw=math.atan2(f[1],f[2]),pitch=math.asin(math.max(-1,math.min(1,f[3]))),
        lens=lens,original=lens,origin=xyz(C.local_position(c,u)),rot={Q.to_elements(C.local_rotation(c,u))},
        previous=assert(rawget(_G,"render"),"missing render"),hooks={},frames=0,proxyReads=0}
end

-- Validate the owner before using any component on a later frame.
local function current(s)
    assert(A.main_world()==s.w and U.alive(s.u) and U.num_cameras(s.u)==1,"scene changed")
    local c=U.camera(s.u,1)
    assert(c and c==s.c,"camera changed")
    return c
end

-- pcall may sit between the IAS panel and the device method.
local function fromIAS()
    for level=3,6 do
        local frame=debug.getinfo(level,"S")
        if not frame then break end
        local path=(frame.source or ""):lower():gsub("\\","/")
        if path:find("armor_system",1,true) or path:find("integrated_armor",1,true)
            or path:find("%f[%a]ias%f[%A]") then return true end
        if frame.what~="C" then return false end
    end
    return false
end

-- Add P only to IAS left-button reads. Physical mouse input always wins.
local function addClick(s,method)
    local original,key=B[method],K[method]
    if type(original)~="function" or type(key)~="function" then return end
    local function wrapped(id,...)
        if active~=s or id~=s.left or not fromIAS() then return original(id,...) end
        s.proxyReads=s.proxyReads+1
        local physical=original(id,...)
        if physical==true or (type(physical)=="number" and physical>0) then return physical end
        if s.picker or s.blockClick then return physical end
        local v=key(s.clickKey)
        if v==true or (type(v)=="number" and v>0.5) then
            return v
        end
        return physical
    end
    B[method]=wrapped
    s.hooks[#s.hooks+1]={B,method,original,wrapped}
end

-- Leave keyboard, mouse axes and the event queue untouched.
local function capture(s)
    s.clickKey=assert(K.button_index("p"),"missing P key")
    assert(debug and debug.getinfo,"Lua caller information unavailable")
    s.left=assert(B.button_index("left"),"missing left button")
    for _,method in ipairs({"button","pressed","released"}) do addClick(s,method) end
end

-- Restore independently so a rejected camera write cannot strand input filters.
local function attempt(label,fn,...)
    local ok,result=pcall(fn,...)
    if not ok or result==false then log("warning: "..label.." "..tostring(result)) end
end

local presetPath=profilePath and profilePath:gsub("profile%.txt$","presets.txt")
local lastSlot=1

-- Only accept complete numeric records. A partial final write leaves the old slot intact.
local function decode(line)
    local values={}
    local payload=line:match("^(.-) ok$")
    if not payload then return end
    for token in payload:gmatch("%S+") do
        local n=tonumber(token)
        if not n or not (math.abs(n)<1e7) then return end
        values[#values+1]=n
    end
    local i=values[1]
    if #values~=7 or i<1 or i>10 or i%1~=0
        or math.abs(values[6])>math.pi/2 or values[7]<=0 or values[7]>=math.pi then return end
    return i,values
end

-- The newest complete record for each slot wins, including after a restart.
local function readSlots()
    local slots={}
    local file=assert(io.open(assert(presetPath),"a+"))
    local offset,why=file:seek("set",0)
    if not offset then file:close(); error(why) end
    local invalid=0
    for line in file:lines() do
        if line~="" then
            local i,data=decode(line)
            if i then slots[i]=data else invalid=invalid+1 end
        end
    end
    assert(file:close())
    if invalid>0 then log("warning: ignored invalid presets="..invalid) end
    return slots
end

-- Append without truncating any other view or persisting engine objects.
local function saveSlot(s)
    local row=string.format("%d %.17g %.17g %.17g %.17g %.17g %.17g ok",
        lastSlot,s.pos[1],s.pos[2],s.pos[3],s.yaw,s.pitch,s.lens)
    assert(decode(row),"invalid view")
    local file=assert(io.open(presetPath,"a"))
    local ok,err=file:write("\n",row,"\n")
    local closed,why=file:close()
    assert(ok and closed,err or why)
end

-- Release the overlay and consume the entire confirmation gesture, including release.
local function closePicker(s)
    local p=s.picker
    if not p then return end
    s.picker=nil
    s.blockClick=true
    if p.canvas then attempt("destroy picker",p.canvas.destroy,p.canvas) end
end

-- MDL3 uses a 1080-high reference screen. Keep the outfit visible in the center.
local function drawPicker(p)
    local g=p.canvas
    local x=g:screen().w-418
    local yellow="#FFE252"
    g:begin()
    g:rect(x,218,378,644,{12,16,20,235})
    g:rect(x,218,378,4,yellow)
    g:text(p.save and "保存镜头" or "读取镜头",x+22,238,{size=30,color=yellow})
    g:text("Freecam",x+354,246,{align="right",size=20})
    for i=1,10 do
        local y=298+(i-1)*46
        local row=p.slots[i]
        local selected=i==lastSlot
        if selected then g:rect(x+12,y,354,42,yellow) end
        local color=selected and "#111619" or (row and "#FFFFFF" or "#AAB0B6")
        g:text(string.format("%02d     %s",i,row and "已保存" or "空"),x+24,y+7,{size=22,color=color})
        if row then
            g:text(string.format("FOV %.1f°",math.deg(row[7])),x+350,y+7,{size=21,color=color,align="right"})
        end
    end
    g:text(p.message or "上下方向键选择      P 确认",x+22,770,{size=21,color=yellow})
    g:text("再按菜单快捷键取消",x+22,810,{size=19})
    g:finish()
end

-- Detect a single press even when MDL reports held state for a rebound key.
local function shortcut(s,name)
    local down=bound(name)
    if down==nil then return keys[name] and K.pressed(keys[name]) end
    local pressed=down and not s[name]
    s[name]=down
    return pressed
end

-- Both overlays use the loader's reference coordinates and native font service.
local function canvas(layer)
    local mdl=rawget(_G,"MDL3")
    local gui=(mdl and mdl.gui) or (MDL and MDL.gui)
    assert(gui and gui.canvas,"MDL3.gui unavailable")
    return gui.canvas({layer=layer})
end

-- Keep the visibility flag separate from the shortcut's held state.
local function clearGuide(s)
    if s.panel then
        attempt("destroy guide",s.panel.destroy,s.panel)
        s.panel=nil
    end
end

-- Refresh long-lived panels after a rebind, without querying labels every frame.
local function updateGuide(s,dt)
    if shortcut(s,"guide") then s.hidden=not s.hidden end
    if s.hidden then clearGuide(s); return end
    if s.panel and s.nextDraw>dt then s.nextDraw=s.nextDraw-dt; return end
    s.nextDraw=1
    refreshLabels()
    s.panel=s.panel or canvas(90)
    local g=s.panel
    local yellow="#FFE252"
    g:begin()
    g:rect(40,218,340,644,{12,16,20,225})
    g:rect(40,218,340,4,yellow)
    g:text("自由镜头",62,238,{size=30,color=yellow})
    g:text("已开启",358,246,{size=20,color=yellow,align="right"})
    -- Reserve the right column for user-defined keys.
    local function row(i,label,key)
        local y=296+(i-1)*34
        g:text(label,62,y,{size=20})
        g:text(key,358,y,{size=#key>14 and 16 or 20,color=yellow,align="right"})
    end
    for i,b in ipairs(bindings) do
        row(i,b[2],keyLabel(bindingsAPI,actions[b[1]],b))
    end
    row(#bindings+1,"缩放","鼠标滚轮")
    row(#bindings+2,"模拟点击（仅适配IAS）","P")
    g:finish()
end

-- A missing GUI service must never interrupt camera control.
local function guideFrame(s,dt)
    if s.guideFailed then return end
    local ok,err=pcall(updateGuide,s,dt)
    if not ok then
        s.guideFailed=true
        clearGuide(s)
        log("warning: guide "..tostring(err))
    end
end

-- Route input exclusively to the picker until it closes.
local function presets(s)
    local save,load=shortcut(s,"save"),shortcut(s,"load")
    local p=s.picker
    if save or load then
        if p then closePicker(s); return true end
        assert(s.clickKey,"P unavailable")
        p={save=save,slots=readSlots(),canvas=canvas(95),wait=0}
        s.picker=p
        drawPicker(p)
        return true
    end
    if not p then
        if s.blockClick then
            local v=K.button(s.clickKey)
            if v~=true and (tonumber(v) or 0)==0 and not K.released(s.clickKey) then s.blockClick=nil end
        end
        return false
    end
    if p.canvas:status().font==false then
        p.wait=p.wait+1
        if p.wait>60 then error("MDL3 GUI font unavailable") end
        return true
    end
    local up,down=K.pressed(keys.pitchU),K.pressed(keys.pitchD)
    if up or down then
        lastSlot=(lastSlot-1+(up and -1 or 1))%10+1
        p.confirm,p.message=nil,nil
    elseif K.pressed(s.clickKey) then
        local row=p.slots[lastSlot]
        if p.save and row and not p.confirm then
            p.confirm,p.message=true,"再按 P 覆盖当前槽位"
        elseif not p.save and not row then
            p.message="槽位为空，请重新选择"
        else
            if p.save then
                local ok,why=pcall(saveSlot,s)
                if not ok then
                    log("error: preset write "..tostring(why))
                    p.message="保存失败，请检查日志"
                    drawPicker(p)
                    return true
                end
            else
                s.pos={row[2],row[3],row[4]}
                s.yaw,s.pitch,s.lens=row[5],row[6],row[7]
            end
            log((p.save and "saved " or "loaded ")..lastSlot)
            closePicker(s)
            return true
        end
    else return true end
    drawPicker(p)
    return true
end

-- Uninstall only callbacks still owned by this session.
local function stop(reason)
    local s=active
    if not s then return end
    active=nil
    clearGuide(s)
    closePicker(s)
    if rawget(_G,"render")==s.wrapper then rawset(_G,"render",s.previous) end
    for _,h in ipairs(s.hooks) do
        if h[1][h[2]]==h[4] then h[1][h[2]]=h[3] end
    end
    log(string.format("exit %s frames=%d IAS left reads=%d",reason,s.frames,s.proxyReads))
    if not s.written then return end
    local valid,c=pcall(current,s)
    if not valid then log("warning: "..tostring(c)); return end
    attempt("restore position",C.set_local_position,c,s.u,V(unpack(s.origin)))
    attempt("restore rotation",C.set_local_rotation,c,s.u,Q.from_elements(unpack(s.rot)))
    attempt("restore lens",C.set_vertical_fov,c,s.original)
    attempt("restore update",W.update_unit,s.w,s.u)
end

-- Convert the fixed world-space view through the animated camera parent.
local function render(s)
    local c=current(s)
    local sy,cy=math.sin(s.yaw),math.cos(s.yaw)
    local sp,cp=math.sin(s.pitch),math.cos(s.pitch)
    local rotation=Q.look(V(sy*cp,cy*cp,sp),V(-sy*sp,-cy*sp,cp))
    local world=M.from_quaternion_position(rotation,V(unpack(s.pos)))
    local pose=M.multiply(M.multiply(world,M.inverse(C.world_pose(c))),C.local_pose(c))
    local p=xyz(M.translation(pose))
    s.written=true
    assert(C.set_local_position(c,s.u,V(unpack(p)))~=false,"position refused")
    assert(C.set_local_rotation(c,s.u,M.rotation(pose))~=false,"rotation refused")
    assert(C.set_vertical_fov(c,s.lens)~=false,"lens refused")
    assert(W.update_unit(s.w,s.u)~=false,"scene update refused")
    s.frames=s.frames+1
    if s.frames==1 then log("first render OK") end
end

-- Chain the existing renderer without changing its arguments or results.
local function start()
    local s=acquire()
    active=s
    s.wrapper=function(...)
        if active==s then
            local ok,err=pcall(render,s)
            if not ok then stop("render error "..tostring(err)) end
        end
        return s.previous(...)
    end
    rawset(_G,"render",s.wrapper)
    attempt("IAS click proxy",capture,s)
    guideFrame(s,0)
    log("entered IAS hooks="..#s.hooks)
end

-- Treat keyboard pressure as a digital input.
local function held(action)
    local down=bound(action)
    if down~=nil then return down and 1 or 0 end
    local v=K.button(keys[action])
    return (v==true or (type(v)=="number" and v>0.5)) and 1 or 0
end

-- Translate along the camera basis and world vertical, independent of mouse motion.
local function move(s,dt)
    local turn=dt*1.15
    s.yaw=s.yaw+turn*(held("yawR")-held("yawL"))
    s.pitch=math.max(-1.55,math.min(1.55,s.pitch+turn*(held("pitchU")-held("pitchD"))))
    local x,y,z=held("right")-held("left"),held("forward")-held("back"),held("rise")-held("fall")
    local d=dt*1.15/math.max(1,math.sqrt(x*x+y*y+z*z))
    local sy,cy,cp=math.sin(s.yaw),math.cos(s.yaw),math.cos(s.pitch)
    s.pos[1]=s.pos[1]+d*(x*cy+y*sy*cp)
    s.pos[2]=s.pos[2]+d*(-x*sy+y*cy*cp)
    s.pos[3]=s.pos[3]+d*(z+y*math.sin(s.pitch))
    if wheel then
        local v=B.axis(wheel)
        local n=v and V.y(v) or 0
        if n~=0 then
            s.lens=math.max(0.14,math.min(2.1,s.lens*(n>0 and 0.9 or 1/0.9)))
        end
    end
end

-- Refresh settings while idle only. A layout change cannot trap an active view.
local function update(dt)
    if not keys then
        loadProfile()
        local guide=bindings[#bindings]
        for _,name in ipairs({"backslash","back slash","\\"}) do
            if K.button_index(name) then guide[3]=name; break end
        end
        keys={}
        for _,b in ipairs(bindings) do keys[b[1]]=K.button_index(b[3]) end
        wheel=B.axis_index("wheel")
        log(mod.version.." ready wheel="..tostring(wheel))
    end
    if not active then
        refresh=refresh-dt
        if refresh<=0 then
            refresh=1
            local ok,err=pcall(readKeys)
            if ok then refreshLabels() end
            if not ok and err~=lastError then log("warning: "..tostring(err)); lastError=err end
            if ok then lastError=nil end
        end
    end
    if not resetMenu and not resetFailed and (bindingsAPI or menu) then registerReset() end
    if resetMenu and not resetFailed and resetMenu.get(resetID)==true then
        -- Disarm before changing bindings so a failed setter cannot loop every frame.
        resetFailed=true
        assert(resetMenu.set(resetID,false)~=false,"cannot clear reset option")
        resetFailed=false
        if active then stop("reset") end
        resetKeys()
        return
    end
    local down=bound("toggle")
    local pressed=(down==true and not toggleDown) or (down==nil and K.pressed(keys.toggle))
    toggleDown=down==true
    if pressed or (active and K.pressed(K.button_index("f10"))) then
        if active then stop("toggle") else start() end
    elseif active then
        current(active)
        guideFrame(active,dt)
        local ok,busy=pcall(presets,active)
        if not ok then
            log("error: presets "..tostring(busy))
            closePicker(active)
        elseif not busy then move(active,math.min(dt,0.05)) end
    end
end

-- Contain errors at the addon boundary and relinquish the view immediately.
function mod.on_update(ctx,dt)
    local ok,err=pcall(update,dt)
    if not ok then
        stop("update error")
        if err~=lastError then log("error: "..tostring(err)); lastError=err end
    end
end

-- MDL may disable the addon without terminating the game.
function mod.on_disable() stop("disable") end
mod.on_shutdown=mod.on_disable
return mod
