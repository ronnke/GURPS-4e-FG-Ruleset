-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

-- One entry per line; a field's label is "<field>_label". A locked sheet hides empty fields and lines.
local LINES = {
	{ sLine = "line_stats", tFields = { "range", "rof", "shots", "rcl" } },
	{ tFields = { "notes" } },
	{ sLine = "line_skill", tFields = { "skill", "basedamage" } },
};

local _bReadOnly = false;

function onInit()
	self.onLockModeChanged(WindowManager.getWindowReadOnlyState(self));
end

function onLockModeChanged(bReadOnly)
	_bReadOnly = bReadOnly and true or false;
	for _,tLine in ipairs(LINES) do
		WindowManager.callSafeControlsSetLockMode(self, tLine.tFields, _bReadOnly);
	end
	self.updateDisplay();
end

local function hasValue(c)
	local v = c.getValue();
	return (v ~= nil) and (v ~= "") and (v ~= 0);
end

function updateDisplay()
	for _,tLine in ipairs(LINES) do
		local bLineVisible = false;
		for _,sField in ipairs(tLine.tFields) do
			local cField = self[sField];
			if cField and type(cField) ~= "function" then
				local bShow = (not _bReadOnly) or hasValue(cField);
				cField.setVisible(bShow);
				local cLabel = self[sField .. "_label"];
				if cLabel and type(cLabel) ~= "function" then
					cLabel.setVisible(bShow);
				end
				bLineVisible = bLineVisible or bShow;
			end
		end
		local cLine = tLine.sLine and self[tLine.sLine];
		if cLine and type(cLine) ~= "function" then
			cLine.setVisible(bLineVisible);
		end
	end
end
