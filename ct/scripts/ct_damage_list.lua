--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

local _sSelected;
local _tHits = {};
local _tPaths = {};
local _nCurrent = 1;
local _bFiltering = false;
local _sActorPath;

function revealDamage()
	window.windowlist.scrollToWindow(window, self);
end

function onFilter(w)
	return not _sSelected or (_tPaths[w] or DB.getPath(w.getDatabaseNode())) == _sSelected;
end

local function rebuildHits()
	_tHits = getWindows();
	_tPaths = {};
	_nCurrent = 1;
	for _,w in ipairs(_tHits) do
		_tPaths[w] = DB.getPath(w.getDatabaseNode());
	end
	table.sort(_tHits, function(a, b) return _tPaths[a] < _tPaths[b]; end);
	for i,w in ipairs(_tHits) do
		if _tPaths[w] == _sSelected then
			_nCurrent = i;
			break;
		end
	end
end

function selectHit(nStep)
	if _bFiltering then
		return;
	end
	if nStep == 0 then
		rebuildHits();
	end
	if #_tHits == 0 then
		_sSelected = nil;
		return;
	end

	_nCurrent = 1 + (_nCurrent - 1 + nStep) % #_tHits;
	local w = _tHits[_nCurrent];
	local sPath = _tPaths[w];
	if _sSelected ~= sPath then
		_sSelected = sPath;
		_bFiltering = true;
		applyFilter();
		_bFiltering = false;
		w.updateInjury();
	end
	w.updatePosition(_nCurrent, #_tHits);
	if nStep ~= 0 then
		self.revealDamage();
	end
end

function onListChanged()
	self.selectHit(0);
end

function onActorChanged()
	for _,w in ipairs(getWindows(true)) do
		w.updateInjury();
	end
end

local function watchActor(fn)
	for _,sKey in ipairs({ "hps", "fps", "controlpoints" }) do
		fn(_sActorPath .. "." .. sKey, "onUpdate", self.onActorChanged);
	end
	fn(_sActorPath .. ".effects", "onChildUpdate", self.onActorChanged);
	fn(_sActorPath .. ".effects", "onChildDeleted", self.onActorChanged);
end

function resolveHit(node, tEntry)
	if not Session.IsHost or not InjuryManager.getDamageTarget(node) or DB.getPath(node) ~= _sSelected then
		return;
	end
	if tEntry then
		InjuryManager.applyDamageEntry(node, tEntry);
	else
		DB.deleteNode(node);
	end
	if #_tHits > 0 then
		self.revealDamage();
	end
end

function onInit()
	_sActorPath = DB.getPath(window.getDatabaseNode());
	watchActor(DB.addHandler);
	self.onListChanged();
end

function onClose()
	if _sActorPath then
		watchActor(DB.removeHandler);
	end
end
