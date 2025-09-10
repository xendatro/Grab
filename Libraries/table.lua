local _table = table
local table = {}
setmetatable(table, {
	__index = _table
})

function table.filter(t: {}, f: (x: any) -> boolean): {}
	local s = {}
	for i, v in t do
		if f(v) then
			table.insert(s, v)
		end
	end
	return s
end

function table.deepclone(t: {}): {}
	local s = {}
	for i, v in t do
		if type(v) == "table" then
			v = table.deepclone(v)
		end
		s[i] = v
	end
	return s
end

function table.map(t: {}, f: (x: any) -> any): {}
	local s = {}
	for i, v in t do
		s[i] = f(v)
	end
	return s
end

function table.xremove(t: {}, x: any)
	table.remove(t, table.find(t, x))
end

function table.fullclear(t: {})
	for k, v in t do
		if type(v) == "table" then
			table.fullclear(v)
		elseif typeof(v) == "Instance" then
			v:Destroy()
		elseif typeof(v) == "RBXScriptConnection" then
			v:Disconnect()
		end
	end
	table.clear(t)
end

function table.random(t: {})
	if #t == 0 then return end
	return t[math.random(1, #t)]
end

function merge(t1, t2)
	return {table.unpack(t1), table.unpack(t2)}
end


return table