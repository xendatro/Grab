local extender = {}

function extender.table(t: {}, ...: Instance)
	local instances = table.pack(...)
	local function findTarget(index: string)
		for _, instance in instances do
			local success, v = pcall(function() return instance[index] end)
			if success then
				return instance
			end
		end
	end
	local mt = {
		__index = function(_, index: string)
			local targetInstance = findTarget(index)
			if targetInstance == nil then
				return nil
			elseif type(targetInstance[index]) == "function" then
				return function(t, ...)
					return targetInstance[index](targetInstance, ...)
				end
			else
				return targetInstance[index]
			end
		end,
		__newindex = function(_, index: string, value: any)
			local targetInstance = findTarget(index)
			if targetInstance == nil then
				rawset(t, index, value)
			else
				targetInstance[index] = value
			end
		end,
	}
	return setmetatable(t, mt)
end


return extender