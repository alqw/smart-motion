-- A single writer per rig prevents BoneDrive layers and cleanup fighting.
local Run=game:GetService('RunService')
local Sampling=require(script.Parent.MotionSampling)
local Layers={};local rigs={}
local function sample(keys,t)
    if t<=keys[1].time then return keys[1].cframe end
    for i=2,#keys do local b=keys[i];if t<=b.time then
        local a=keys[i-1];return a.cframe:Lerp(b.cframe,math.clamp((t-a.time)/math.max(1e-8,b.time-a.time),0,1))
    end end
    return keys[#keys].cframe
end
function Layers.Add(player,data,duration,onFinished)
    local adornee=player.Rig.Adornee;local state=rigs[adornee]
    if not state then state={entries={},bones={},original={}};rigs[adornee]=state end
    local entry={player=player,data=data,time=0,duration=duration,age=0,removed=false}
    for name in data do
        if not player.Settings.JointMask or player.Settings.JointMask[name]==true then
            local bone=adornee:FindFirstChild(name,true)
            if bone and bone:IsA('Bone')then
                if not state.bones[name]then state.bones[name]=bone;state.original[name]=bone.Transform end
            end
        end
    end
    local function remove(fade)
        if fade and fade>0 and not entry.fading and not entry.removed then entry.fading=fade;entry.fadeElapsed=0;return end
        if entry.removed then return end;entry.removed=true;state.entries[entry]=nil
        for name,bone in state.bones do
            local used=false
            for other in state.entries do if other.data[name]and(not other.player.Settings.JointMask or other.player.Settings.JointMask[name])then used=true;break end end
            if not used then if bone.Parent then bone.Transform=state.original[name]end;state.bones[name]=nil;state.original[name]=nil end
        end
        if not next(state.entries)then if state.connection then state.connection:Disconnect()end;rigs[adornee]=nil end
    end
    state.entries[entry]=true
    entry.finish=function()remove(0);onFinished()end
    if not state.connection then state.connection=(Run:IsEdit()and Run.Heartbeat or Run.PreSimulation):Connect(function(dt)
        local ended={}
        for layer in state.entries do
            local owner=layer.player;layer.age+=dt
            if layer.fading then layer.fadeElapsed+=dt;if layer.fadeElapsed>=layer.fading then table.insert(ended,layer)end
            elseif not owner.IsPlaying or not adornee:IsDescendantOf(game)then table.insert(ended,layer)
            else
                layer.time+=dt*(owner._speed or 1);owner._boneElapsed=layer.time
                if layer.duration>0 and layer.time>=layer.duration then
                    if owner.Settings.Looped or owner.Track.Looped then layer.time%=layer.duration
                    else layer.time=layer.duration;table.insert(ended,layer)end
                end
            end
        end
        for name,bone in state.bones do if bone.Parent then
            local values={}
            for layer in state.entries do
                local owner=layer.player;local keys=layer.data[name]
                if keys and #keys>0 and(not owner.Settings.JointMask or owner.Settings.JointMask[name])then
                    local fade=owner.Settings.FadeIn or .1
                    local scale=owner.Rig.Model and owner.Rig.Model:GetScale()or 1
                    table.insert(values,{pose=Sampling.Scale(sample(keys,layer.time),scale),priority=(owner.Settings.Priority or owner.Track.Priority).Name,weight=math.clamp(owner.Settings.LayerWeight or 1,0,1)*(fade>0 and math.min(1,layer.age/fade)or 1)*(layer.fading and math.max(0,1-layer.fadeElapsed/layer.fading)or 1)})
                end
            end
            bone.Transform=Sampling.Compose(state.original[name],values)
        end end
        for _,layer in ended do layer.finish()end
    end)end
    return remove
end
return Layers
