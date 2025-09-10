local extender = require(script.Parent.Parent.Modules.extender)

type Signal = {
	Fire: (self: Signal, ...any) -> nil
} & RBXScriptSignal

local Signal = {}

function Signal.new(): Signal
	local bindable = Instance.new("BindableEvent")
	local self = extender.table({}, bindable.Event, bindable)
	table.freeze(self)
	return self
end

table.freeze(Signal)
return Signal