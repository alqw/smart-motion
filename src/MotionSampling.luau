-- Portable, deterministic sidecar sampling shared by runtime and Studio preview.
local Sampling={}
Sampling.Ranks={Core=0,Idle=1,Movement=2,Action=3,Action2=4,Action3=5,Action4=6}
local function finite(n)return type(n)=='number'and n==n and math.abs(n)<math.huge end
local function frame(raw)
    assert(type(raw)=='table'and #raw==12,'Motion transform needs 12 components')
    for _,n in raw do assert(finite(n),'Non-finite motion transform')end
    local cf=CFrame.new(table.unpack(raw))
    assert(math.abs(cf.RightVector.Magnitude-1)<.002 and math.abs(cf.UpVector.Magnitude-1)<.002 and math.abs(cf.LookVector.Magnitude-1)<.002 and math.abs(cf.RightVector:Dot(cf.UpVector))<.002 and cf.RightVector:Cross(cf.UpVector):Dot(-cf.LookVector)>.998,'Motion transforms must be rigid')
    return cf
end
function Sampling.Validate(data,route)
    assert(type(data)=='table'and data.version==1,'Unsupported MotionData version')
    assert(finite(data.duration)and data.duration>0,'MotionData needs a positive duration')
    assert(type(data.markers)=='table'and type(data.bones)=='table'and type(data.joint_mask)=='table','Incomplete MotionData')
    local function keys(values,field)
        assert(type(values)=='table'and #values>0,'Empty motion samples')
        local previous=-1
        for _,key in values do
            assert(type(key)=='table'and finite(key.time)and key.time>=0 and key.time<=data.duration+1e-5 and key.time>previous,'Motion samples must have unique increasing times within duration')
            previous=key.time;frame(key[field])
        end
    end
    if #data.markers>0 then keys(data.markers,'offset')end
    for name,values in data.bones do assert(type(name)=='string'and name~='','Invalid motion joint name');keys(values,'cframe')end
    for name,value in data.joint_mask do assert(type(name)=='string'and type(value)=='boolean','Invalid motion joint mask')end
    if data.root_basis then frame(data.root_basis)end
    if route=='ROOT_MOTION'or route=='BOTH'then assert(#data.markers>0,'RootMotion needs trajectory markers')end
    if route=='BONE_DRIVE'or route=='BOTH'then
        local enabled=false;for name in data.bones do if data.joint_mask[name]then enabled=true end end
        assert(enabled,'BoneDrive needs enabled pose samples')
    end
    return data
end
function Sampling.Scale(cf,scale)return CFrame.new(cf.Position*(scale or 1))*cf.Rotation end
function Sampling.At(keys,t,field,scale)
    field=field or'cframe'
    local cf
    if t<=keys[1].time then cf=CFrame.new(table.unpack(keys[1][field]))
    else
        for i=2,#keys do local b=keys[i];if t<=b.time then
            local a=keys[i-1];cf=CFrame.new(table.unpack(a[field])):Lerp(CFrame.new(table.unpack(b[field])),math.clamp((t-a.time)/(b.time-a.time),0,1));break
        end end
        cf=cf or CFrame.new(table.unpack(keys[#keys][field]))
    end
    return Sampling.Scale(cf,scale)
end
function Sampling.RootOffset(data,offset,scale)
    -- Markers are relative to the first authored root pose. Conjugation places
    -- that motion in the physical root frame (including R6's rolled RootJoint).
    local basis=data and data.root_basis and CFrame.new(table.unpack(data.root_basis))or CFrame.identity
    return Sampling.Scale(basis*offset*basis:Inverse(),scale)
end
function Sampling.Compose(original,values)
    local buckets={}
    for _,value in values do
        local rank=Sampling.Ranks[value.priority]or 0
        buckets[rank]=buckets[rank]or{};table.insert(buckets[rank],value)
    end
    local remaining,combined,total=1,nil,0
    for rank=6,0,-1 do
        local pose,sum=nil,0
        for _,value in buckets[rank]or{}do if value.weight>0 then
            local nextSum=sum+value.weight;pose=pose and pose:Lerp(value.pose,value.weight/nextSum)or value.pose;sum=nextSum
        end end
        local weight=math.min(sum,remaining)
        if weight>0 then combined=combined and combined:Lerp(pose,weight/(total+weight))or pose;total+=weight;remaining-=weight end
        if remaining<=0 then break end
    end
    return combined and original:Lerp(combined,math.min(total,1))or original
end
return Sampling
