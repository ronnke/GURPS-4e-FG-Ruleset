-- Fantasy Grounds replaces a leading digit in an XML node name with "_".
-- Check every path component at write time, including short-lived reply fields.
-- Numeric values, roll metadata and in-memory request keys remain valid.
function assertPromptPath(path)
	assert(not ("." .. path):match("%.%d"), "Digit-leading prompt database name in " .. path)
end
