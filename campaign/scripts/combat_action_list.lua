--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onLockModeChanged(bReadOnly)
	section_toggle.updateAddButton(bReadOnly);
	list.setReadOnly(bReadOnly);
end

function addAction()
	if WindowManager.getWindowReadOnlyState(self) then
		return;
	end
	local w = list.createWindow(nil, true);
	if w then
		w.isteps.setValue(1);
		w.name.setFocus();
	end
end
