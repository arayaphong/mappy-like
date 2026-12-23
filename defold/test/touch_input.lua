
-- Appended only to the test GUI script by tools/defold/build.sh.
local original_message, original_input = on_message, on_input
function on_message(self, message_id, message)
	if message_id == hash("test_input") then
		return original_input(self, hash(message.action_id), message.action)
	end
	return original_message(self, message_id, message)
end
