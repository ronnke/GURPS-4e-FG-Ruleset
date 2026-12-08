--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _nIndex = 0;
local _tPart = nil;

function setPart(nIndex, tPart)
	_nIndex = nIndex;
	_tPart = tPart;
end

function getIndex()
	return _nIndex;
end

function refresh(bGated, bSelected)
	local bHeader = (_tPart.sKind == EffectBuilderManagerGURPS4e.PART_CONDITIONAL);
	indent.setVisible(bGated and not bHeader);
	description.setFont(bHeader and "reference-b" or "reference-r");
	description.setValue(EffectBuilderManagerGURPS4e.describePart(_tPart));
	setFrame(bSelected and "rowshade" or nil);
end

function selectRow()
	windowlist.window.selectPart(_nIndex);
end
