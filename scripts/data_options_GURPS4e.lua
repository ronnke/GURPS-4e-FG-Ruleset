--
-- Please see the license.html file included with this distribution for
-- attribution and copyright information.
--

function onInit()
	OptionsGURPS4e.registerOptions();
end

function registerOptions()
	OptionsManager.registerStandardOption("SHRR");

	OptionsManager.registerOptionData({
		sKey = "SHPC", sGroupRes = "option_header_combat",
		tCustom = { labelsres = "option_val_detailed|option_val_status", values = "detailed|status", baselabelres = "option_val_off", baseval = "off", default = "detailed" },
	});

	OptionsManager.registerOptionData({
		sKey = "SHNPC", sGroupRes = "option_header_combat",
		tCustom = { labelsres = "option_val_detailed|option_val_status", values = "detailed|status", baselabelres = "option_val_off", baseval = "off", default = "status" },
	});

	OptionsManager.registerOptionData({
		sKey = "AUTORANGE", sGroupRes = "option_header_combat", bLocal = true,
		tCustom = { labelsres = "option_val_on", values = "on", baselabelres = "option_val_off", baseval = "off", default = "off" },
	});

	OptionsManager.registerOptionData({
		sKey = "AUTOSHOCK", sGroupRes = "option_header_combat",
		tCustom = { labelsres = "option_val_on", values = "on", baselabelres = "option_val_off", baseval = "off", default = "on" },
	});

	OptionsManager.registerOptionData({
		sKey = "AUTOINJROLL", sGroupRes = "option_header_combat",
		tCustom = { labelsres = "option_val_all|option_val_pcs_only|option_val_npcs_only", values = "all|pc|npc", baselabelres = "option_val_off", baseval = "off", default = "all" },
	});

	for _,sKey in ipairs({ "INJROLLKD", "INJROLLCONSC", "INJROLLDEATH", "INJROLLSTUN" }) do
		OptionsManager.registerOptionData({ sKey = sKey, sGroupRes = "option_header_client", bLocal = true, tCustom = { default = "on" } });
	end

	OptionsManager.registerOptionData({
		sKey = "CONSCROLL", sGroupRes = "option_header_houserule",
		tCustom = { labelsres = "option_val_consc_after", values = "after", baselabelres = "option_val_consc_before", baseval = "before", default = "before" },
	});

	OptionsManager.registerOptionData({
		sKey = "KDGRADED", sGroupRes = "option_header_houserule",
		tCustom = { labelsres = "option_val_on", values = "on", baselabelres = "option_val_off", baseval = "off", default = "off" },
	});

	OptionsManager.registerOptionData({
		sKey = "TARGETSM", sGroupRes = "option_header_houserule",
		tCustom = { labelsres = "option_val_targetsm_standard|option_val_targetsm_relative", values = "standard|relative", baselabelres = "option_val_off", baseval = "off", default = "off" },
	});

	OptionsManager.registerOptionData({
		sKey = "RNDINIT", sGroupRes = "option_header_houserule",
		tCustom = { labelsraw = "+d4|+d6|+d4 x 0.25|+d6 x 0.25", values = "d4|d6|d4x|d6x", baselabelres = "option_val_off", baseval = "", default = "" },
	});

	OptionsManager.registerOptionData({
		sKey = "INIT", sGroupRes = "option_header_houserule",
		tCustom = { labelsres = "option_val_on|option_val_group", values = "on|group", baselabelres = "option_val_off", baseval = "off", default = "group" },
	});
end
