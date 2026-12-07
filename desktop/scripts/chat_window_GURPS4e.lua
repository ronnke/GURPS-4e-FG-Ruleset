--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onDragStart(button, x, y, draginfo)
	if DefenseQueueManagerGURPS4e.onChatDragStart(draginfo) then
		return;
	end
	return super.onDragStart(button, x, y, draginfo);
end
