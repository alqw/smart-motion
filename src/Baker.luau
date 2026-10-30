-- Reusable, non-destructive preparation for native, root-motion and bone clips.
local Baker={Version=2}
local function marker(name)return name:sub(1,3)=='SM;'end
function Baker.Frames(sequence)
    local out={};for _,frame in sequence:GetKeyframes()do if not marker(frame.Name)then table.insert(out,frame)end end
    table.sort(out,function(a,b)return a.Time<b.Time end);return out
end
function Baker.Root(sequence)
    local frame=Baker.Frames(sequence)[1];if not frame then return end
    local roots={}
    local function visit(parent,weighted)
        for _,pose in parent:GetChildren()do if pose:IsA('Pose')then
            -- A mask must not turn a shoulder/waist into the trajectory root.
            local weight=pose:GetAttribute('CWBaseWeight')
            local active=(weight==nil and pose.Weight or weight)>0
            if active and not weighted then table.insert(roots,pose.Name)end
            visit(pose,weighted or active)
        end end
    end
    visit(frame,false);return #roots==1 and roots[1]or nil
end
function Baker.Pose(frame,name)
    local found
    for _,pose in frame:GetDescendants()do if pose:IsA('Pose')and pose.Name==name then
        assert(not found,'Ambiguous motion root '..name);found=pose
    end end
    return found
end
function Baker.Prepare(sequence,rootName,rootMotion)
    local copy=sequence:Clone();local ok,result=xpcall(function()
        for _,frame in copy:GetKeyframes()do if marker(frame.Name)then frame:Destroy()end end
        local frames=Baker.Frames(copy)
        assert(#frames>0,'No animation frames')
        local first=rootName and Baker.Pose(frames[1],rootName)
        assert(not rootMotion or first and first.Weight>0,'Choose an enabled motion root')
        local baseline=first and first.CFrame
        local data={version=1,root_bone=rootName or '',markers={},bones={},duration=frames[#frames].Time,joint_mask={}}
        for _,frame in frames do
            local root=rootName and Baker.Pose(frame,rootName)
            if baseline and root then
                if rootMotion then
                    local delta=baseline:Inverse()*root.CFrame
                    table.insert(data.markers,{time=frame.Time,offset={delta:GetComponents()}})
                    root.CFrame=baseline
                    local axis,angle=delta.Rotation:ToAxisAngle()
                    local key=Instance.new('Keyframe');key.Time=frame.Time
                    key.Name=string.format('SM;%.6f,%.6f,%.6f,%.7f,%.7f,%.7f,%.6f',delta.X,delta.Y,delta.Z,axis.X,axis.Y,axis.Z,math.deg(angle));key.Parent=copy
                else
                    -- In-place locomotion retains vertical body support/bob and rotation.
                    root.CFrame=CFrame.new(baseline.X,root.CFrame.Y,baseline.Z)*root.CFrame.Rotation
                end
            end
            for _,pose in frame:GetDescendants()do if pose:IsA('Pose')and pose.Weight>0 then
                local samples=data.bones[pose.Name]or {};data.bones[pose.Name]=samples;data.joint_mask[pose.Name]=true
                table.insert(samples,{time=frame.Time,cframe={pose.CFrame:GetComponents()}})
            end end
        end
        return data
    end,debug.traceback)
    if not ok then copy:Destroy();error(result)end
    return copy,result
end
return Baker
